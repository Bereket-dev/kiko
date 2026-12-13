import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workmanager/workmanager.dart';

import 'app/providers.dart';
import 'app/router.dart';
import 'core/pigeon/native_events.g.dart';
import 'core/theme/app_theme.dart';
import 'features/cloud/cloud_backup_service.dart';
import 'features/cloud/e2e_key_service.dart';
import 'features/security/app_lock_wrapper.dart';
import 'features/security/pin_setup_screen.dart';
import 'firebase_options.dart';
import 'l10n/app_localizations.dart';

// ─────────────────────────────────────────────────────────────────────────────
// WorkManager background callback
// ─────────────────────────────────────────────────────────────────────────────
//
// Runs in a separate isolate. Must re-bootstrap Firebase + DB before backing up.
// ─────────────────────────────────────────────────────────────────────────────

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task != CloudBackupService.backupTaskName) return true;

    try {
      WidgetsFlutterBinding.ensureInitialized();
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final boot = await bootstrap();
      if (!boot.settings.backupEnabled) return true;

      final service = CloudBackupService(
        db: boot.db,
        settings: boot.settings,
        keyService: E2EKeyService(boot.settings),
      );
      await service.runBackup();
      await boot.db.close();
    } catch (e, stack) {
      // ignore: avoid_print
      print('[WorkManager] backup task failed: $e\n$stack');
    }
    return true;
  });
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // ignore: avoid_print
  print('[Kiko] main: binding ready');

  // Initialise Firebase before anything else.
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // ignore: avoid_print
  print('[Kiko] main: Firebase ready');

  // Background backup scheduler (Android WorkManager via workmanager plugin).
  // Never block first paint on WorkManager — OEM/WorkManager init can hang.
  try {
    await Workmanager()
        .initialize(callbackDispatcher)
        .timeout(const Duration(seconds: 8));
    // ignore: avoid_print
    print('[Kiko] main: Workmanager ready');
  } catch (e) {
    // ignore: avoid_print
    print('[Kiko] main: Workmanager init skipped: $e');
  }

  // ignore: avoid_print
  print('[Kiko] main: bootstrap start');
  final boot = await bootstrap();
  // ignore: avoid_print
  print('[Kiko] main: bootstrap done');

  // Ensure the periodic task matches the current backup preference.
  // Fire-and-forget so a stuck WorkManager register cannot freeze launch.
  if (boot.settings.backupEnabled) {
    unawaited(
      CloudBackupService.schedulePeriodicBackup().catchError((Object e) {
        // ignore: avoid_print
        print('[Kiko] main: schedulePeriodicBackup failed: $e');
      }),
    );
  }

  // ignore: avoid_print
  print('[Kiko] main: runApp');
  runApp(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(boot.db),
        appSettingsProvider.overrideWithValue(boot.settings),
      ],
      child: const KikoApp(),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// _scheduleReschedule
// ─────────────────────────────────────────────────────────────────────────────
//
// Re-arms all PENDING reminders and call-plan schedules whose native
// AlarmManager entries may have been cleared while the process was dead
// (e.g. after device reboot, force-stop, or OEM battery kill).
//
// Called both:
//   • On cold start (addPostFrameCallback in _KikoAppState.initState)
//   • On lifecycle resume (didChangeAppLifecycleState)
//
// Order: drain pending call events first so any status updates land in DB
// before rescheduleAll reads reminder/schedule rows.
// ─────────────────────────────────────────────────────────────────────────────

Future<void> _rescheduleAll(WidgetRef ref) async {
  // 1. Drain pending native call events first.
  await ref.read(pendingDrainServiceProvider).drain();

  // 2. Build leadId → name map for reminder notification titles.
  final leads = await ref.read(leadsRepositoryProvider).watchAllLeads().first;
  final leadNames = {for (final l in leads) l.id: l.name};

  // 3. Re-arm reminders.
  await ref.read(reminderServiceProvider).rescheduleAll(leadNames: leadNames);

  // 4. Re-arm call-plan schedules.
  await ref.read(callPlanServiceProvider).rescheduleAll();
}

// ─────────────────────────────────────────────────────────────────────────────
// _AppLifecycleObserver
// ─────────────────────────────────────────────────────────────────────────────
//
// Triggers the full reschedule + drain whenever the app returns to the
// foreground. Registered on the WidgetsBinding by KikoApp.
// Note: auto-lock lifecycle is handled inside AppLockWrapper.
// ─────────────────────────────────────────────────────────────────────────────

class _AppLifecycleObserver extends WidgetsBindingObserver {
  _AppLifecycleObserver(this._ref);

  final WidgetRef _ref;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Fire-and-forget; errors are handled inside each service.
      _rescheduleAll(_ref);
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _KikoNativeEventHandler
// ─────────────────────────────────────────────────────────────────────────────
//
// Receives Kotlin→Dart callbacks sent via NativeEventsFlutterApi.
//
// onUnknownCallerDialogResult: user tapped "Yes, add as lead" or dismissed.
//   → navigate to /leads/add?phone=<e164>
//
// onPostCallDialogResult: user set a status after the call.
//   → find the lead by e164 and update its status via LeadsRepository.
// ─────────────────────────────────────────────────────────────────────────────

class _KikoNativeEventHandler implements NativeEventsFlutterApi {
  _KikoNativeEventHandler(this._ref);

  final WidgetRef _ref;

  @override
  void onUnknownCallerDialogResult(String e164, bool addAsLead) {
    if (!addAsLead) return;
    // Navigate to add-lead screen pre-filled with the caller's number.
    final nav = appNavigatorKey.currentState;
    if (nav == null) {
      appRouter.go('/leads/add?phone=${Uri.encodeComponent(e164)}');
    } else {
      appRouter.push('/leads/add?phone=${Uri.encodeComponent(e164)}');
    }
  }

  @override
  void onPostCallDialogResult(String e164, String? newStatusCode) {
    if (newStatusCode == null || newStatusCode.isEmpty) return;
    // Fire-and-forget: update lead status by e164 lookup.
    _updateLeadStatus(e164, newStatusCode);
  }

  Future<void> _updateLeadStatus(String e164, String statusCode) async {
    try {
      final leadsRepo = _ref.read(leadsRepositoryProvider);
      final leads = await leadsRepo.findDuplicatesByPhones([e164]);
      if (leads.isEmpty) return;
      await leadsRepo.updateStatus(leads.first.id, statusCode);
    } catch (e) {
      // Best-effort; errors surfaced on next app open via drain.
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// KikoApp
// ─────────────────────────────────────────────────────────────────────────────

class KikoApp extends ConsumerStatefulWidget {
  const KikoApp({super.key});

  @override
  ConsumerState<KikoApp> createState() => _KikoAppState();
}

class _KikoAppState extends ConsumerState<KikoApp> {
  late final _AppLifecycleObserver _lifecycleObserver;

  @override
  void initState() {
    super.initState();
    _lifecycleObserver = _AppLifecycleObserver(ref);
    WidgetsBinding.instance.addObserver(_lifecycleObserver);
    // Run once on cold start after the first frame so the provider container
    // is fully initialised before we read from it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 1. Register the Kotlin→Dart callback handler (NativeEventsFlutterApi).
      _registerNativeEventHandler();
      // 2. Load live Android permission status (also feeds bridgeHealthProvider).
      ref.read(permissionStatusProvider);
      // 3. Drain pending call events, then reschedule alarms/reminders.
      _rescheduleAll(ref);
      // 4. Show onboarding / PIN setup if needed.
      _maybeShowOnboarding();
      _maybeOfferPinSetup();
    });
  }

  /// Registers the Dart-side handler for Kotlin→Flutter callbacks.
  ///
  /// Kotlin sends these after the user interacts with the overlay/post-call
  /// dialog while Flutter was already running (or just resumed).
  void _registerNativeEventHandler() {
    NativeEventsFlutterApi.setUp(null, _KikoNativeEventHandler(ref));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(_lifecycleObserver);
    super.dispose();
  }

  // ── Onboarding gate ───────────────────────────────────────────────────────
  //
  // On first launch (onboardingComplete == false) replace the current route
  // with /onboarding.  Called once per cold start before PIN setup offer,
  // so the onboarding wizard has a chance to run PIN setup itself.

  void _maybeShowOnboarding() {
    final settings = ref.read(appSettingsProvider);
    // Full first-run wizard, or account-only after an explicit sign-out.
    if (!settings.onboardingComplete || settings.needsSignIn) {
      appRouter.go('/onboarding');
    }
  }

  // ── First-launch PIN setup ────────────────────────────────────────────────
  //
  // On the very first launch (pinSetupOffered == false), show the skippable
  // PIN setup screen via an overlay modal route.  Marks the flag after the
  // screen is dismissed (whether the user set a PIN or skipped).
  // Only runs when onboarding is already complete (onboarding covers PIN itself).

  Future<void> _maybeOfferPinSetup() async {
    final settings = ref.read(appSettingsProvider);
    // Skip if onboarding hasn't been completed — it handles PIN setup.
    if (!settings.onboardingComplete) return;
    if (settings.pinSetupOffered) return;

    // If a PIN is already set (e.g. restored from backup), skip the offer.
    final hasPinSet = await settings.hasPinSet();
    if (hasPinSet) {
      await settings.setPinSetupOffered(true);
      return;
    }

    final nav = appNavigatorKey.currentState;
    if (nav == null || !mounted) return;

    await nav.push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PinSetupScreen(
          allowSkip: true,
          onComplete: () {
            // Mark as offered so this screen never shows again.
            settings.setPinSetupOffered(true);
            nav.pop();
          },
        ),
      ),
    );

    // Fallback: also mark as offered if the user dismissed via system back.
    await settings.setPinSetupOffered(true);
  }

  ThemeMode _themeModeFromPref(String pref) {
    return switch (pref) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  @override
  Widget build(BuildContext context) {
    // Watch the locale preference so the app rebuilds when language changes.
    final localeCode = ref.watch(localePrefProvider);
    final locale = Locale(localeCode);
    final themePref = ref.watch(themeModePrefProvider);

    return MaterialApp.router(
      title: 'Kiko',
      routerConfig: appRouter,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _themeModeFromPref(themePref),
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) {
        // Wrap the entire navigator tree with AppLockWrapper.
        return AppLockWrapper(child: child ?? const SizedBox.shrink());
      },
    );
  }
}
