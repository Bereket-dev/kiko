import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'app/providers.dart';
import 'app/router.dart';
import 'core/pigeon/native_events.g.dart';
import 'core/settings/app_settings.dart';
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
      if (kDebugMode) {
        debugPrint('[WorkManager] backup task failed: $e\n$stack');
      }
    }
    return true;
  });
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Paint the splash immediately — Firebase / DB / WorkManager run after.
  runApp(const _BootstrapApp());
}

// ─────────────────────────────────────────────────────────────────────────────
// _BootstrapApp — first frame before heavy init
// ─────────────────────────────────────────────────────────────────────────────

class _BootstrapApp extends StatefulWidget {
  const _BootstrapApp();

  @override
  State<_BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<_BootstrapApp> {
  BootstrapResult? _boot;
  Object? _error;

  /// Persisted theme (`system` / `light` / `dark`). Loaded ASAP so splash
  /// matches the real app before Firebase/DB finish.
  String _themePref = 'system';
  String _localeCode = 'en';

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    if (kDebugMode) debugPrint('[Kiko] main: bootstrap start');
    try {
      // Prefs first — themed splash on the next frame, then heavy work.
      final prefs = await SharedPreferences.getInstance();
      final settings = AppSettings(prefs: prefs);
      if (mounted) {
        setState(() {
          _themePref = settings.themeMode;
          _localeCode = settings.language;
        });
      }

      // Firebase + encrypted DB (+ PIN gate) in parallel — biggest cold-start win.
      final results = await Future.wait<Object>([
        Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform),
        bootstrap(settings: settings),
      ]);
      final boot = results[1] as BootstrapResult;
      if (kDebugMode) {
        debugPrint(
          '[Kiko] main: Firebase + bootstrap ready (lock=${boot.requiresLock})',
        );
      }

      // Never block first real frame on WorkManager (OEM hangs are common).
      unawaited(
        Workmanager()
            .initialize(callbackDispatcher)
            .timeout(const Duration(seconds: 8))
            .then((_) {
          if (kDebugMode) debugPrint('[Kiko] main: Workmanager ready');
        }).catchError((Object e) {
          if (kDebugMode) {
            debugPrint('[Kiko] main: Workmanager init skipped: $e');
          }
        }),
      );

      if (boot.settings.backupEnabled) {
        unawaited(
          CloudBackupService.schedulePeriodicBackup().catchError((Object e) {
            if (kDebugMode) {
              debugPrint('[Kiko] main: schedulePeriodicBackup failed: $e');
            }
          }),
        );
      }

      if (!mounted) return;
      setState(() => _boot = boot);
    } catch (e, st) {
      if (kDebugMode) debugPrint('[Kiko] main: bootstrap failed: $e\n$st');
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  ThemeData _splashTheme() {
    final amharic = _localeCode == 'am';
    final dark = _resolveDark(_themePref);
    if (dark) {
      return amharic ? AppTheme.darkAmharic : AppTheme.dark;
    }
    return amharic ? AppTheme.lightAmharic : AppTheme.light;
  }

  bool _resolveDark(String pref) {
    return switch (pref) {
      'light' => false,
      'dark' => true,
      _ => WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark,
    };
  }

  @override
  Widget build(BuildContext context) {
    final boot = _boot;
    if (boot != null) {
      return ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(boot.db),
          appSettingsProvider.overrideWithValue(boot.settings),
        ],
        child: KikoApp(initialLocked: boot.requiresLock),
      );
    }

    final theme = _splashTheme();
    final cs = theme.colorScheme;
    final tt = theme.textTheme;

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Scaffold(
        backgroundColor: cs.surface,
        body: Center(
          child: _error == null
              ? _SplashLogo(textTheme: tt, colorScheme: cs)
              : _SplashError(
                  error: _error!,
                  onRetry: () {
                    setState(() => _error = null);
                    unawaited(_init());
                  },
                ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SplashLogo — brand wordmark shown during bootstrap
// ─────────────────────────────────────────────────────────────────────────────

class _SplashLogo extends StatefulWidget {
  const _SplashLogo({required this.textTheme, required this.colorScheme});
  final TextTheme textTheme;
  final ColorScheme colorScheme;

  @override
  State<_SplashLogo> createState() => _SplashLogoState();
}

class _SplashLogoState extends State<_SplashLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _slide = Tween(begin: const Offset(0, 0.08), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = widget.colorScheme;
    final tt = widget.textTheme;
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icon mark — cobalt rounded square
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: cs.primary,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Center(
                child: Text(
                  'K',
                  style: tt.headlineLarge?.copyWith(
                    color: cs.onPrimary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                    fontSize: 36,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Wordmark
            Text(
              'Kiko',
              style: tt.headlineMedium?.copyWith(
                color: cs.onSurface,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Your sales field, simplified',
              style: tt.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplashError extends StatelessWidget {
  const _SplashError({required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, size: 40, color: cs.error),
          const SizedBox(height: 12),
          Text('Could not start Kiko',
              style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}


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
  // 1. Drain pending native call events first (no full MediaStore scan).
  await ref.read(pendingDrainServiceProvider).drain();

  // 2. Names only for leads that actually have pending reminders.
  final pending =
      await ref.read(remindersRepositoryProvider).getPendingReminders();
  final leadIds = pending.map((r) => r.leadId);
  final leadNames =
      await ref.read(leadsRepositoryProvider).getLeadNamesByIds(leadIds);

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
      unawaited(_rescheduleAll(_ref));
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
    unawaited(_updateLeadStatus(e164, newStatusCode));
  }

  Future<void> _updateLeadStatus(String e164, String statusCode) async {
    try {
      final leadsRepo = _ref.read(leadsRepositoryProvider);
      final leads = await leadsRepo.findDuplicatesByPhones([e164]);
      if (leads.isEmpty) return;
      await leadsRepo.updateStatus(leads.first.id, statusCode);
      if (statusCode == 'WON' || statusCode == 'LOST') {
        await _ref
            .read(reminderServiceProvider)
            .cancelForLead(leads.first.id);
      }
    } catch (e) {
      // Best-effort; errors surfaced on next app open via drain.
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// KikoApp
// ─────────────────────────────────────────────────────────────────────────────

class KikoApp extends ConsumerStatefulWidget {
  const KikoApp({super.key, this.initialLocked = false});

  /// Cold-start lock gate from [bootstrap] — first frame is lock or app.
  final bool initialLocked;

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
      // 3. Show onboarding / PIN setup if needed (fast path).
      _maybeShowOnboarding();
      unawaited(_maybeOfferPinSetup());
      // 4. Defer drain + alarm reschedule so the leads list can paint first.
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        if (!mounted) return;
        unawaited(_rescheduleAll(ref));
      });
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
    final amharic = localeCode == 'am';

    return MaterialApp.router(
      title: 'Kiko',
      routerConfig: appRouter,
      theme: amharic ? AppTheme.lightAmharic : AppTheme.light,
      darkTheme: amharic ? AppTheme.darkAmharic : AppTheme.dark,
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
        // initialLocked comes from bootstrap so we never paint home then lock.
        return AppLockWrapper(
          initialLocked: widget.initialLocked,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
