import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/pigeon/recording_files_api.g.dart';
import '../../core/pigeon/settings_sync.g.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_content_container.dart';
import '../cloud/cloud_auth_service.dart';
import '../security/app_lock_wrapper.dart';
import '../security/pin_setup_screen.dart';
import 'alarm_settings_section.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Auto-lock timeout options
// ─────────────────────────────────────────────────────────────────────────────

const _autoLockOptions = <({String label, int ms})>[
  (label: 'Immediately', ms: 0),
  (label: 'After 30 seconds', ms: 30 * 1000),
  (label: 'After 1 minute', ms: 60 * 1000),
  (label: 'After 5 minutes', ms: 5 * 60 * 1000),
  (label: 'After 15 minutes', ms: 15 * 60 * 1000),
];

// ─────────────────────────────────────────────────────────────────────────────
// SettingsScreen — Stitch settings layout (Option A Signal Field tokens)
// ─────────────────────────────────────────────────────────────────────────────

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _syncing = false;
  bool? _hasPinSet;
  String? _recordingsFolderUri;
  bool _pickingFolder = false;

  @override
  void initState() {
    super.initState();
    _loadPinState();
    _loadRecordingsFolder();
  }

  Future<void> _loadPinState() async {
    final settings = ref.read(appSettingsProvider);
    final has = await settings.hasPinSet();
    if (mounted) setState(() => _hasPinSet = has);
  }

  Future<void> _loadRecordingsFolder() async {
    try {
      final uri = await RecordingFilesApiClient().getRecordingsFolderUri();
      if (mounted) setState(() => _recordingsFolderUri = uri);
    } catch (_) {
      // Channel may be unavailable in tests / desktop.
    }
  }

  Future<void> _pickRecordingsFolder() async {
    if (_pickingFolder) return;
    setState(() => _pickingFolder = true);
    try {
      final uri = await RecordingFilesApiClient().pickRecordingsFolder();
      if (!mounted) return;
      if (uri != null) {
        final settings = ref.read(appSettingsProvider);
        await settings.setRecordingsFolderUri(uri);
        if (!mounted) return;
        setState(() => _recordingsFolderUri = uri);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Recordings folder linked. Kiko will also auto-scan common paths.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open folder picker: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _pickingFolder = false);
    }
  }

  // ── Overlay sync ──────────────────────────────────────────────────────────

  Future<void> _syncOverlay() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final settings = ref.read(appSettingsProvider);
      await SettingsSyncApiClient().syncOverlaySettings(
        OverlaySettings(
          masterEnabled: settings.overlayMasterEnabled,
          showHistory: settings.overlayShowHistory,
          askUnknown: settings.askUnknown,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to sync overlay settings: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  // ── Dismissed numbers ─────────────────────────────────────────────────────

  Future<void> _resetDismissedNumbers() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset dismissed numbers?'),
        content: const Text(
          'Kiko will start asking again whether unknown callers '
          'you previously dismissed are leads.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final repo = ref.read(callPlanRepositoryProvider);
      await repo.clearDismissedNumbers();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dismissed numbers cleared.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  // ── Security / PIN ────────────────────────────────────────────────────────

  Future<void> _onSetupPin() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PinSetupScreen(
          allowSkip: false,
          onComplete: () {
            Navigator.of(context).pop();
            _loadPinState();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('PIN lock enabled')),
            );
          },
        ),
      ),
    );
  }

  Future<void> _onChangePin() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PinSetupScreen(
          isChanging: true,
          allowSkip: false,
          onComplete: () {
            Navigator.of(context).pop();
            _loadPinState();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('PIN updated')),
            );
          },
        ),
      ),
    );
  }

  Future<void> _onDisablePin() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Disable PIN lock?'),
        content: const Text(
          'Your app data will not be PIN-protected. '
          'The database encryption key remains unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Disable'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await ref.read(pinServiceProvider).clearPin();
    _loadPinState();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PIN lock disabled')),
      );
    }
  }

  Future<void> _onPinLockTap() async {
    if (_hasPinSet == null) return;
    if (!_hasPinSet!) {
      await _onSetupPin();
      return;
    }

    await AppBottomSheet.show<void>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return AppBottomSheet(
          title: 'PIN lock',
          subtitle: 'Change or disable your 4-digit PIN',
          scrollable: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SheetActionTile(
                icon: Icons.lock_outline_rounded,
                iconColor: cs.primary,
                title: 'Change PIN',
                subtitle: 'Update your 4-digit PIN',
                onTap: () {
                  Navigator.of(ctx).pop();
                  // Sheet pop locks the navigator; push on the next frame.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _onChangePin();
                  });
                },
              ),
              const SizedBox(height: AppSpacing.xs),
              _SheetActionTile(
                icon: Icons.no_encryption_outlined,
                iconColor: cs.error,
                title: 'Disable PIN',
                subtitle: 'Remove PIN lock',
                destructive: true,
                onTap: () {
                  Navigator.of(ctx).pop();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) _onDisablePin();
                  });
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _onAutoLockChange() async {
    final settings = ref.read(appSettingsProvider);
    final current = settings.autoLockTimeoutMs;
    final picked = await AppBottomSheet.show<int>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: 'Auto-lock',
        scrollable: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: _autoLockOptions.map((opt) {
            final selected = opt.ms == current;
            return _SheetSelectTile(
              label: opt.label,
              selected: selected,
              onTap: () => Navigator.of(ctx).pop(opt.ms),
            );
          }).toList(),
        ),
      ),
    );
    if (picked != null && mounted) {
      await settings.setAutoLockTimeoutMs(picked);
      setState(() {});
    }
  }

  // ── Language ──────────────────────────────────────────────────────────────

  Future<void> _onLanguageChange() async {
    final settings = ref.read(appSettingsProvider);
    final current = settings.language;
    const options = <({String code, String label})>[
      (code: 'en', label: 'English'),
      (code: 'am', label: 'አማርኛ (Amharic)'),
    ];
    final picked = await AppBottomSheet.show<String>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: 'Language',
        scrollable: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: options.map((opt) {
            return _SheetSelectTile(
              label: opt.label,
              selected: opt.code == current,
              onTap: () => Navigator.of(ctx).pop(opt.code),
            );
          }).toList(),
        ),
      ),
    );
    if (picked != null && mounted) {
      await settings.setLanguage(picked);
      // Update the locale provider so KikoApp rebuilds.
      ref.read(localePrefProvider.notifier).state = picked;
      setState(() {});
    }
  }

  // ── Theme ─────────────────────────────────────────────────────────────────

  Future<void> _onThemeChange() async {
    final settings = ref.read(appSettingsProvider);
    final current = settings.themeMode;
    const options = <({String code, String label})>[
      (code: 'system', label: 'System default'),
      (code: 'light', label: 'Light'),
      (code: 'dark', label: 'Dark'),
    ];
    final picked = await AppBottomSheet.show<String>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: 'Theme',
        scrollable: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: options.map((opt) {
            return _SheetSelectTile(
              label: opt.label,
              selected: opt.code == current,
              onTap: () => Navigator.of(ctx).pop(opt.code),
            );
          }).toList(),
        ),
      ),
    );
    if (picked != null && mounted) {
      await settings.setThemeMode(picked);
      ref.read(themeModePrefProvider.notifier).state = picked;
      setState(() {});
    }
  }

  /// go_router + dialog/sheet: Route.completed can fire while Navigator is
  /// still locked. Wait out the exit transition before replacing routes.
  Future<void> _goWhenNavigatorIdle(String location) async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    appRouter.go(location);
  }

  // ── Sign out ──────────────────────────────────────────────────────────────

  Future<void> _onSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'You will need to sign in again to use cloud backup and sync. '
          'Leads on this device stay on the device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final settings = ref.read(appSettingsProvider);
      await ref.read(cloudAuthServiceProvider).signOut();
      // Keep local E2E keys / device id so re-login on this device skips
      // recovery-code entry. Only clear the signed-in email marker.
      await settings.setCloudUserEmail(null);
      await settings.setNeedsSignIn(true);
      if (!mounted) return;
      await _goWhenNavigatorIdle('/onboarding');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sign out failed: $e')),
      );
    }
  }

  // ── Delete account ────────────────────────────────────────────────────────

  Future<void> _onDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This permanently deletes your device registry and keystore in '
          'Firestore, your Firebase account, local encrypted backups, and '
          'all data on this device.\n\n'
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(deleteAccountServiceProvider).deleteAccount();
      if (!mounted) return;
      await _goWhenNavigatorIdle('/onboarding');
    } on ReauthRequiredException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'For security, sign out and sign in again, then retry delete account.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: $e')),
      );
    }
  }

  // ── Calendar ──────────────────────────────────────────────────────────────

  Future<void> _onCalendarModeChange() async {
    final settings = ref.read(appSettingsProvider);
    final current = settings.calendarDisplayMode;
    const options = <({String mode, String label})>[
      (mode: 'ET', label: 'Ethiopian (ዓ.ም)'),
      (mode: 'GR', label: 'Gregorian'),
      (mode: 'BOTH', label: 'Both'),
    ];
    final picked = await AppBottomSheet.show<String>(
      context: context,
      builder: (ctx) => AppBottomSheet(
        title: 'Calendar system',
        scrollable: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: options.map((opt) {
            return _SheetSelectTile(
              label: opt.label,
              selected: opt.mode == current,
              onTap: () => Navigator.of(ctx).pop(opt.mode),
            );
          }).toList(),
        ),
      ),
    );
    if (picked != null && mounted) {
      await settings.setCalendarDisplayMode(picked);
      setState(() {});
    }
  }

  // ── Overlay status helpers ────────────────────────────────────────────────

  ({String title, String subtitle, bool healthy}) _overlayStatus({
    required bool overlayEnabled,
    required BridgeHealth? health,
  }) {
    final status = health?.permissionStatus;
    final bridgeOk = health?.healthy ?? true;
    final permsOk = status == null
        ? bridgeOk
        : status.hasCallScreening &&
            status.hasOverlay &&
            status.hasCallLog &&
            status.hasPhoneState &&
            status.hasNotifications;

    if (!overlayEnabled) {
      return (
        title: 'Caller overlay off',
        subtitle: 'Enable the toggle below to show lead cards on calls',
        healthy: false,
      );
    }
    if (!bridgeOk) {
      return (
        title: 'Permissions unavailable',
        subtitle: health?.error ?? 'Native bridge unreachable',
        healthy: false,
      );
    }
    if (!permsOk) {
      return (
        title: 'Permissions needed',
        subtitle: 'Grant overlay and call permissions to activate',
        healthy: false,
      );
    }
    return (
      title: 'Caller overlay active',
      subtitle: 'All required permissions granted',
      healthy: true,
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final settings = ref.watch(appSettingsProvider);
    final bridgeAsync = ref.watch(bridgeHealthProvider);
    final bridgeHealth = bridgeAsync.asData?.value;
    final overlayStatus = _overlayStatus(
      overlayEnabled: settings.overlayMasterEnabled,
      health: bridgeHealth,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Settings',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: cs.onSurface,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.lg),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLowest,
                  borderRadius: AppRadii.borderPill,
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                child: Text(
                  'Signal Field',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: AppContentContainer(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.md,
            AppSpacing.xl,
            AppSpacing.shellListBottomPadding,
          ),
          children: [
            // ── Overlay ────────────────────────────────────────────────────
            AppSectionCard(
              header: 'OVERLAY',
              color: overlayStatus.healthy
                  ? cs.primaryContainer
                  : cs.errorContainer,
              padding: AppSpacing.cardPadding,
              onTap: () => context.push('/permissions-wizard'),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerLowest,
                      borderRadius: AppRadii.borderMd,
                    ),
                    child: Icon(
                      overlayStatus.healthy
                          ? Icons.verified_user_rounded
                          : Icons.gpp_maybe_rounded,
                      size: 20,
                      color: overlayStatus.healthy
                          ? cs.onPrimaryContainer
                          : cs.onErrorContainer,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          overlayStatus.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: overlayStatus.healthy
                                ? cs.onPrimaryContainer
                                : cs.onErrorContainer,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          overlayStatus.subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: overlayStatus.healthy
                                ? cs.onPrimaryContainer
                                : cs.onErrorContainer,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: overlayStatus.healthy
                        ? cs.onPrimaryContainer
                        : cs.onErrorContainer,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppSectionCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _SettingsToggleRow(
                    title: 'Show caller overlay',
                    subtitle: 'Display lead card on incoming calls',
                    value: settings.overlayMasterEnabled,
                    onChanged: (v) async {
                      await settings.setOverlayMasterEnabled(v);
                      setState(() {});
                      await _syncOverlay();
                    },
                  ),
                  const _SettingsDivider(),
                  _SettingsToggleRow(
                    title: 'Show call history',
                    subtitle: 'Include recent calls in overlay',
                    value: settings.overlayShowHistory,
                    onChanged: settings.overlayMasterEnabled
                        ? (v) async {
                            await settings.setOverlayShowHistory(v);
                            setState(() {});
                            await _syncOverlay();
                          }
                        : null,
                  ),
                  const _SettingsDivider(),
                  _SettingsToggleRow(
                    title: 'Ask about unknown callers',
                    subtitle: 'Prompt to save after call ends',
                    value: settings.askUnknown,
                    onChanged: settings.overlayMasterEnabled
                        ? (v) async {
                            await settings.setAskUnknown(v);
                            setState(() {});
                            await _syncOverlay();
                          }
                        : null,
                  ),
                  if (_syncing) const LinearProgressIndicator(minHeight: 2),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // ── Security ───────────────────────────────────────────────────
            AppSectionCard(
              header: 'SECURITY',
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  if (_hasPinSet == null)
                    const _SettingsNavRow(
                      icon: Icons.lock_outline_rounded,
                      title: 'Loading…',
                    )
                  else if (!_hasPinSet!)
                    _SettingsNavRow(
                      icon: Icons.lock_open_outlined,
                      iconColor: cs.primary,
                      title: 'PIN lock',
                      subtitle: 'Protect the app with a 4-digit PIN',
                      onTap: _onPinLockTap,
                    )
                  else ...[
                    _SettingsNavRow(
                      icon: Icons.pin_rounded,
                      iconColor: cs.primary,
                      title: 'PIN lock',
                      subtitle: 'Enabled · Change or disable PIN',
                      onTap: _onPinLockTap,
                    ),
                    const _SettingsDivider(),
                    _SettingsNavRow(
                      icon: Icons.timer_outlined,
                      title: 'Auto-lock',
                      subtitle: _autoLockLabel(settings.autoLockTimeoutMs),
                      onTap: _onAutoLockChange,
                    ),
                    const _SettingsDivider(),
                    _SettingsNavRow(
                      icon: Icons.lock_rounded,
                      title: 'Lock now',
                      onTap: () => appLockNotifier.value = true,
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // ── Language, Theme & Calendar ────────────────────────────────
            AppSectionCard(
              header: 'APPEARANCE',
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _SettingsNavRow(
                    icon: Icons.translate_rounded,
                    iconColor: cs.primary,
                    title: 'Language',
                    subtitle: _languageLabel(settings.language),
                    onTap: _onLanguageChange,
                  ),
                  const _SettingsDivider(),
                  _SettingsNavRow(
                    icon: Icons.palette_outlined,
                    iconColor: cs.primary,
                    title: 'Theme',
                    subtitle: _themeModeLabel(settings.themeMode),
                    onTap: _onThemeChange,
                  ),
                  const _SettingsDivider(),
                  _SettingsNavRow(
                    icon: Icons.calendar_today_rounded,
                    iconColor: cs.primary,
                    title: 'Calendar system',
                    subtitle:
                        _calendarModeLabel(settings.calendarDisplayMode),
                    onTap: _onCalendarModeChange,
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // ── Calls ──────────────────────────────────────────────────────
            AppSectionCard(
              header: 'CALLS',
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _SettingsNavRow(
                    icon: Icons.history_rounded,
                    iconColor: cs.primary,
                    title: 'Recent calls',
                    onTap: () => context.push('/recent-calls'),
                  ),
                  const _SettingsDivider(),
                  _SettingsNavRow(
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'Permissions',
                    onTap: () => context.push('/permissions-wizard'),
                  ),
                  const _SettingsDivider(),
                  _SettingsNavRow(
                    icon: Icons.folder_outlined,
                    iconColor: cs.primary,
                    title: 'Call recordings folder',
                    subtitle: _recordingsFolderUri == null
                        ? 'Auto-scan + optional folder for uncommon paths'
                        : 'Custom folder linked',
                    onTap: _pickingFolder ? null : _pickRecordingsFolder,
                  ),
                  const _SettingsDivider(),
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 20,
                          color: cs.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            'Kiko does not record calls. It finds your '
                            'phone\'s built-in recordings (e.g. Recordings/Call '
                            'and other OEM folders) and links them to calls. '
                            'You are responsible for complying with local '
                            'recording consent laws.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // ── Alarms ─────────────────────────────────────────────────────
            const AlarmSettingsSection(),

            const SizedBox(height: AppSpacing.xl),

            // ── Cloud ──────────────────────────────────────────────────────
            AppSectionCard(
              header: 'CLOUD',
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _SettingsNavRow(
                    icon: Icons.cloud_sync_rounded,
                    iconColor: cs.primary,
                    title: 'Backup & restore',
                    subtitle: settings.cloudUserEmail ??
                        'Encrypted export & restore',
                    onTap: () => context.push('/backup'),
                  ),
                  const _SettingsDivider(),
                  _SettingsNavRow(
                    icon: Icons.devices_rounded,
                    title: 'Devices',
                    subtitle: 'Manage registered devices (max 2)',
                    onTap: () => context.push('/devices'),
                  ),
                  if (settings.cloudUserEmail != null ||
                      ref.watch(authStateProvider).valueOrNull != null) ...[
                    const _SettingsDivider(),
                    _SettingsNavRow(
                      icon: Icons.logout_rounded,
                      title: 'Sign out',
                      subtitle: settings.cloudUserEmail,
                      onTap: _onSignOut,
                    ),
                  ],
                  const _SettingsDivider(),
                  _SettingsNavRow(
                    icon: Icons.delete_forever_outlined,
                    iconColor: cs.error,
                    title: 'Delete account',
                    titleColor: cs.error,
                    chevronColor: cs.error,
                    onTap: _onDeleteAccount,
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // ── Data ───────────────────────────────────────────────────────
            AppSectionCard(
              header: 'DATA',
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _SettingsNavRow(
                    icon: Icons.upload_file_rounded,
                    iconColor: cs.primary,
                    title: 'Import leads',
                    onTap: () => context.push('/import'),
                  ),
                  const _SettingsDivider(),
                  _SettingsNavRow(
                    icon: Icons.download_rounded,
                    title: 'Export leads',
                    onTap: () => context.push('/export'),
                  ),
                  const _SettingsDivider(),
                  _SettingsNavRow(
                    icon: Icons.restart_alt_rounded,
                    title: 'Reset dismissed numbers',
                    onTap: _resetDismissedNumbers,
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // ── About ──────────────────────────────────────────────────────
            AppSectionCard(
              header: 'ABOUT',
              padding: AppSpacing.cardPadding,
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 20, color: cs.primary),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'Kiko CRM',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    'v1.0.0',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }

  static String _autoLockLabel(int ms) {
    for (final opt in _autoLockOptions) {
      if (opt.ms == ms) return opt.label;
    }
    return 'After ${ms ~/ 1000}s';
  }

  static String _themeModeLabel(String mode) {
    return switch (mode) {
      'light' => 'Light',
      'dark' => 'Dark',
      _ => 'System default',
    };
  }

  static String _languageLabel(String code) {
    switch (code) {
      case 'am':
        return 'አማርኛ (Amharic)';
      default:
        return 'English · አማርኛ available';
    }
  }

  static String _calendarModeLabel(String mode) {
    switch (mode) {
      case 'ET':
        return 'Ethiopian (ዓ.ም)';
      case 'GR':
        return 'Gregorian';
      case 'BOTH':
        return 'Both (Ethiopian + Gregorian)';
      default:
        return 'Ethiopian (ዓ.ም)';
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Private row widgets
// ─────────────────────────────────────────────────────────────────────────────

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Divider(
      height: 1,
      thickness: 1,
      color: cs.outlineVariant.withValues(alpha: 0.5),
    );
  }
}

class _SettingsToggleRow extends StatelessWidget {
  const _SettingsToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final enabled = onChanged != null;

    return ConstrainedBox(
      constraints:
          const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: enabled ? cs.onSurface : cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Switch.adaptive(
              value: value,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsNavRow extends StatelessWidget {
  const _SettingsNavRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.iconColor,
    this.titleColor,
    this.chevronColor,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Color? titleColor;
  final Color? chevronColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: iconColor ?? cs.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: titleColor ?? cs.onSurface,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                if (onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    color: chevronColor ?? cs.onSurfaceVariant,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetActionTile extends StatelessWidget {
  const _SheetActionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.borderMd,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                Icon(icon, color: iconColor, size: 22),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: destructive ? cs.error : cs.onSurface,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetSelectTile extends StatelessWidget {
  const _SheetSelectTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.borderMd,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_rounded, size: 20, color: cs.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
