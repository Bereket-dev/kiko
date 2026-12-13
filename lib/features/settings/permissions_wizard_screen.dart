import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/pigeon/permissions_api.g.dart';
import 'permission_status_controller.dart';

// ─────────────────────────────────────────────────────────────────────────────
// OEM battery guidance
// ─────────────────────────────────────────────────────────────────────────────

/// Manufacturer-specific battery optimisation instructions.
/// Detected via [MethodChannel] `device_info` — falls back to generic.
class OemBatteryGuide {
  const OemBatteryGuide._({
    required this.manufacturer,
    required this.autostartLabel,
    required this.autostartPath,
    required this.batteryPath,
    required this.instructions,
  });

  final String manufacturer;
  final String? autostartLabel;
  final String? autostartPath;
  final String batteryPath;
  final String instructions;

  static const _channel = MethodChannel('kiko/device_info');

  /// Detects the device manufacturer and returns the matching guide.
  /// Falls back to a generic guide if the manufacturer is unknown or the
  /// platform channel is unavailable (test/desktop environments).
  static Future<OemBatteryGuide> detect() async {
    String? manufacturer;
    try {
      manufacturer = await _channel.invokeMethod<String>('getManufacturer');
    } catch (_) {
      // Platform channel not available (test or desktop) — use generic.
    }
    return _guideFor(manufacturer);
  }

  static OemBatteryGuide _guideFor(String? manufacturer) {
    final m = (manufacturer ?? '').toLowerCase();

    if (m.contains('samsung')) {
      return const OemBatteryGuide._(
        manufacturer: 'Samsung',
        autostartLabel: null,
        autostartPath: null,
        batteryPath: 'Settings → Apps → Kiko → Battery → Unrestricted',
        instructions: '1. Open Settings → Apps\n'
            '2. Find and tap Kiko\n'
            '3. Tap Battery\n'
            '4. Select "Unrestricted"',
      );
    }

    if (m.contains('xiaomi') || m.contains('redmi') || m.contains('poco')) {
      return const OemBatteryGuide._(
        manufacturer: 'Xiaomi',
        autostartLabel: 'Autostart',
        autostartPath:
            'Settings → Apps → Permissions → Autostart → Enable Kiko',
        batteryPath: 'Settings → Apps → Kiko → Battery saver → No restrictions',
        instructions: '1. Open Settings → Apps → Permissions → Autostart\n'
            '2. Find Kiko and enable the toggle\n'
            '3. Go back to Settings → Apps → Kiko\n'
            '4. Tap "Battery saver"\n'
            '5. Select "No restrictions"',
      );
    }

    if (m.contains('tecno') || m.contains('transsion')) {
      return const OemBatteryGuide._(
        manufacturer: 'Tecno',
        autostartLabel: 'Autostart Manager',
        autostartPath: 'Phone Manager → Autostart Manager → Enable Kiko',
        batteryPath: 'Settings → Battery → Kiko → Don\'t optimise',
        instructions: '1. Open Phone Manager (or HiOS Security)\n'
            '2. Tap Autostart Manager\n'
            '3. Find Kiko and enable it\n'
            '4. Open Settings → Battery\n'
            '5. Find Kiko and select "Don\'t optimise" (or "Unrestricted")',
      );
    }

    if (m.contains('infinix') || m.contains('infinix mobility')) {
      return const OemBatteryGuide._(
        manufacturer: 'Infinix',
        autostartLabel: 'Autostart Management',
        autostartPath: 'XOS Security → Autostart Management → Enable Kiko',
        batteryPath: 'Settings → Battery → Kiko → Don\'t optimise',
        instructions: '1. Open XOS Security\n'
            '2. Tap Autostart Management\n'
            '3. Find Kiko and enable it\n'
            '4. Open Settings → Battery\n'
            '5. Find Kiko and select "Don\'t optimise" (or "Unrestricted")',
      );
    }

    return const OemBatteryGuide._(
      manufacturer: 'Unknown',
      autostartLabel: 'Autostart',
      autostartPath: 'Settings → Apps → Permissions → Autostart → Enable Kiko',
      batteryPath: 'Settings → Apps → Kiko → Battery → Unrestricted',
      instructions: '1. Open Settings → Apps → Kiko\n'
          '2. Tap Battery\n'
          '3. Select "Unrestricted" or "Don\'t optimise"\n'
          '4. If your device has an Autostart manager, enable Kiko there too',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Permission step descriptor
// ─────────────────────────────────────────────────────────────────────────────

enum _PermissionId {
  callScreening,
  overlay,
  callLog,
  phoneState,
  notifications,
  audioAccess,
  batteryExemption,
}

class _PermissionStep {
  const _PermissionStep({
    required this.id,
    required this.icon,
    required this.title,
    required this.rationale,
    required this.buttonLabel,
  });

  final _PermissionId id;
  final IconData icon;
  final String title;
  final String rationale;
  final String buttonLabel;
}

const _steps = <_PermissionStep>[
  _PermissionStep(
    id: _PermissionId.callScreening,
    icon: Icons.call_outlined,
    title: 'Call Screening',
    rationale:
        'Allows Kiko to identify callers during incoming calls and show '
        'lead info on screen — even when the app is closed.',
    buttonLabel: 'Grant role',
  ),
  _PermissionStep(
    id: _PermissionId.overlay,
    icon: Icons.layers_outlined,
    title: 'Display Over Other Apps',
    rationale:
        'Required to show the caller overlay window during an incoming call '
        'when the screen is locked or another app is open.',
    buttonLabel: 'Open settings',
  ),
  _PermissionStep(
    id: _PermissionId.callLog,
    icon: Icons.history_outlined,
    title: 'Call Log Access',
    rationale:
        'Used to read your call history so Kiko can link calls to leads and '
        'show the Recent Calls screen.',
    buttonLabel: 'Allow',
  ),
  _PermissionStep(
    id: _PermissionId.phoneState,
    icon: Icons.phone_android_outlined,
    title: 'Phone State',
    rationale:
        'Lets Kiko detect when a call starts or ends so it can trigger the '
        'post-call status update dialog.',
    buttonLabel: 'Allow',
  ),
  _PermissionStep(
    id: _PermissionId.notifications,
    icon: Icons.notifications_outlined,
    title: 'Notifications',
    rationale:
        'Needed to show reminders and call-plan alerts as Android '
        'notifications (Android 13 and above).',
    buttonLabel: 'Allow',
  ),
  _PermissionStep(
    id: _PermissionId.audioAccess,
    icon: Icons.audio_file_outlined,
    title: 'Call Recordings',
    rationale:
        'Lets Kiko find your phone\'s built-in call recordings (for example '
        'under Recordings/Call) and link them to recent calls and leads. '
        'Kiko never records calls itself.',
    buttonLabel: 'Allow',
  ),
  _PermissionStep(
    id: _PermissionId.batteryExemption,
    icon: Icons.battery_charging_full_outlined,
    title: 'Battery Optimisation',
    rationale:
        'Some devices aggressively kill background services. Exempting Kiko '
        'from battery optimisation keeps the call overlay reliable.',
    buttonLabel: 'Exempt Kiko',
  ),
];

bool _isGranted(PermissionStatus status, _PermissionId id) {
  return switch (id) {
    _PermissionId.callScreening => status.hasCallScreening,
    _PermissionId.overlay => status.hasOverlay,
    _PermissionId.callLog => status.hasCallLog,
    _PermissionId.phoneState => status.hasPhoneState,
    _PermissionId.notifications => status.hasNotifications,
    _PermissionId.audioAccess => status.hasAudioAccess,
    _PermissionId.batteryExemption => status.hasBatteryOptimizationExempt,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// PermissionsWizardScreen
// ─────────────────────────────────────────────────────────────────────────────

class PermissionsWizardScreen extends ConsumerStatefulWidget {
  const PermissionsWizardScreen({
    super.key,
    this.embedded = false,
  });

  /// When true (onboarding embed), hide the local step progress bar so it
  /// doesn't stack with the parent onboarding dots.
  final bool embedded;

  @override
  ConsumerState<PermissionsWizardScreen> createState() =>
      _PermissionsWizardScreenState();
}

class _PermissionsWizardScreenState
    extends ConsumerState<PermissionsWizardScreen> {
  int _currentStep = 0;
  bool _requesting = false;
  bool _attemptedCurrent = false;
  bool _didAutoSkip = false;

  // OEM battery guide loaded when the battery step is reached.
  OemBatteryGuide? _batteryGuide;
  bool _batteryGuideLoading = false;
  bool _showOemInstructions = false;

  _PermissionStep get _step => _steps[_currentStep];
  bool get _isLast => _currentStep == _steps.length - 1;

  void _finishWizard() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  void _advance() {
    if (_isLast) {
      _finishWizard();
    } else {
      setState(() {
        _currentStep++;
        _attemptedCurrent = false;
        _showOemInstructions = false;
      });
      // Continue skipping already-granted steps after a manual advance.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _skipGrantedSteps();
      });
    }
  }

  /// Jump past permissions that Android already reports as granted.
  void _skipGrantedSteps() {
    final status = ref.read(permissionStatusProvider).valueOrNull;
    if (status == null) return;

    var index = _currentStep;
    while (index < _steps.length && _isGranted(status, _steps[index].id)) {
      index++;
    }

    if (index >= _steps.length) {
      _finishWizard();
      return;
    }

    if (index != _currentStep) {
      setState(() {
        _currentStep = index;
        _attemptedCurrent = false;
        _showOemInstructions = false;
      });
    }
  }

  Future<void> _onGrant() async {
    if (_requesting) return;
    final controller = ref.read(permissionStatusProvider.notifier);
    final status = ref.read(permissionStatusProvider).valueOrNull;

    // Already granted — advance without re-prompting.
    if (status != null && _isGranted(status, _step.id)) {
      _advance();
      return;
    }

    setState(() {
      _requesting = true;
      _attemptedCurrent = true;
    });
    try {
      final granted = await _requestPermission(_step.id, controller);
      if (!mounted) return;
      if (granted) {
        _advance();
      } else {
        setState(() {});
      }
    } finally {
      if (mounted) setState(() => _requesting = false);
    }
  }

  Future<bool> _requestPermission(
    _PermissionId id,
    PermissionStatusController controller,
  ) {
    return switch (id) {
      _PermissionId.callScreening => controller.requestCallScreening(),
      _PermissionId.overlay => controller.requestOverlay(),
      _PermissionId.callLog => controller.requestCallLog(),
      _PermissionId.phoneState => controller.requestPhoneState(),
      _PermissionId.notifications => controller.requestNotifications(),
      _PermissionId.audioAccess => controller.requestAudio(),
      _PermissionId.batteryExemption => controller.requestBatteryExemption(),
    };
  }

  Future<void> _openAppSettings() async {
    await ref.read(permissionStatusProvider.notifier).openAppSettings();
  }

  Future<void> _maybeLoadBatteryGuide() async {
    if (_step.id != _PermissionId.batteryExemption) return;
    if (_batteryGuide != null || _batteryGuideLoading) return;

    setState(() => _batteryGuideLoading = true);
    try {
      final guide = await OemBatteryGuide.detect();
      if (mounted) setState(() => _batteryGuide = guide);
    } finally {
      if (mounted) setState(() => _batteryGuideLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final statusAsync = ref.watch(permissionStatusProvider);
    final status = statusAsync.valueOrNull;
    final granted = status != null && _isGranted(status, _step.id);

    // Once live status arrives, auto-skip steps that are already granted.
    if (status != null && !_didAutoSkip) {
      _didAutoSkip = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _skipGrantedSteps();
      });
    }

    if (_step.id == _PermissionId.batteryExemption &&
        _batteryGuide == null &&
        !_batteryGuideLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _maybeLoadBatteryGuide();
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Permissions'),
        leading: _currentStep > 0
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() {
                  _currentStep--;
                  _attemptedCurrent = false;
                }),
              )
            : null,
      ),
      body: Column(
        children: [
          if (!widget.embedded) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Row(
                children: List.generate(_steps.length, (i) {
                  final isActive = i == _currentStep;
                  final isDone = i < _currentStep;
                  return Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(2),
                        color: isDone
                            ? cs.primary
                            : isActive
                                ? cs.primary.withValues(alpha: 0.6)
                                : cs.outlineVariant,
                      ),
                    ),
                  );
                }),
              ),
            ),
            Text(
              'Step ${_currentStep + 1} of ${_steps.length}',
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
          ],

          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final showOemDetails = _step.id == _PermissionId.batteryExemption &&
                    _showOemInstructions &&
                    _batteryGuide != null;
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(32, 24, 32, 16),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight - 40,
                    ),
                    child: Column(
                      mainAxisAlignment: showOemDetails
                          ? MainAxisAlignment.start
                          : MainAxisAlignment.center,
                      children: [
                        Icon(
                          _step.icon,
                          size: 72,
                          color: cs.primary,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          _step.title,
                          style: theme.textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        _PermissionStatusBadge(
                          loading: statusAsync.isLoading && status == null,
                          granted: granted,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _step.rationale,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: cs.onSurfaceVariant),
                          textAlign: TextAlign.center,
                        ),
                        if (_attemptedCurrent &&
                            !granted &&
                            status != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            'Permission not granted. You can try again or open '
                            'system settings if the prompt no longer appears.',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: cs.error),
                            textAlign: TextAlign.center,
                          ),
                        ],

                        if (_step.id == _PermissionId.batteryExemption) ...[
                          const SizedBox(height: 16),
                          if (_batteryGuideLoading)
                            const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else if (_batteryGuide != null) ...[
                            if (_batteryGuide!.manufacturer != 'Unknown') ...[
                              Text(
                                'Device detected: ${_batteryGuide!.manufacturer}',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: cs.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],
                            TextButton.icon(
                              onPressed: () => setState(() =>
                                  _showOemInstructions = !_showOemInstructions),
                              icon: Icon(_showOemInstructions
                                  ? Icons.expand_less
                                  : Icons.expand_more),
                              label: Text(_showOemInstructions
                                  ? 'Hide device-specific instructions'
                                  : 'Show device-specific instructions'),
                            ),
                            if (_showOemInstructions) ...[
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(12),
                                  border:
                                      Border.all(color: cs.outlineVariant),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    if (_batteryGuide!.autostartLabel !=
                                        null) ...[
                                      Text(
                                        '${_batteryGuide!.autostartLabel}:',
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                                fontWeight: FontWeight.bold),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _batteryGuide!.autostartPath!,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                    Text(
                                      'Battery:',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _batteryGuide!.batteryPath,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Steps:',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _batteryGuide!.instructions,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(
                    onPressed: _requesting ? null : _onGrant,
                    child: _requesting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            granted ? 'Continue' : _step.buttonLabel,
                          ),
                  ),
                  if (_attemptedCurrent && !granted) ...[
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _requesting ? null : _openAppSettings,
                      child: const Text('Open app settings'),
                    ),
                  ],
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _requesting ? null : _advance,
                    child: Text(_isLast ? 'Done' : 'Skip for now'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionStatusBadge extends StatelessWidget {
  const _PermissionStatusBadge({
    required this.loading,
    required this.granted,
  });

  final bool loading;
  final bool granted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (loading) {
      return Text(
        'Checking…',
        style: theme.textTheme.labelLarge?.copyWith(color: cs.onSurfaceVariant),
      );
    }

    final bg = granted ? cs.primaryContainer : cs.errorContainer;
    final fg = granted ? cs.onPrimaryContainer : cs.onErrorContainer;
    final label = granted ? 'Granted' : 'Not granted';
    final icon = granted ? Icons.check_circle_rounded : Icons.cancel_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelLarge
                ?.copyWith(color: fg, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
