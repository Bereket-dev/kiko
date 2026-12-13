import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../../app/providers.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_keypad.dart';
import 'pin_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LockScreen
// ─────────────────────────────────────────────────────────────────────────────
//
// Shown whenever the app auto-locks (see AppLockWrapper).
//
// Provides:
//   • 4-digit PIN entry via custom numeric keypad.
//   • Biometric (fingerprint / face) authentication via local_auth.
//   • Lockout UX with countdown timer.
//   • "Forgot PIN" action (stubbed; Phase 9 wires email OTP).
//
// [onAuthenticated] is called when the user is successfully verified.
// ─────────────────────────────────────────────────────────────────────────────

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({
    super.key,
    required this.onAuthenticated,
    this.showForgotPin = true,
  });

  final VoidCallback onAuthenticated;
  final bool showForgotPin;

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen>
    with SingleTickerProviderStateMixin {
  final LocalAuthentication _localAuth = LocalAuthentication();
  final List<String> _enteredDigits = [];

  String? _errorMessage;
  bool _isBusy = false;
  bool _isVerifying = false;

  late final AnimationController _shakeController;
  late final Animation<double> _shakeAnimation;

  // Lockout countdown
  LockoutState _lockout = LockoutState.none;
  String? _lockoutMessage;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _shakeAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -12), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -12, end: 12), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 12, end: -8), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -8, end: 8), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 8, end: 0), weight: 1),
    ]).animate(CurvedAnimation(
      parent: _shakeController,
      curve: Curves.easeOut,
    ));
    _updateLockout();
    // PIN entry is the default — biometric only when the user taps fingerprint.
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _playShake() async {
    _shakeController.reset();
    await _shakeController.forward();
  }

  void _updateLockout() {
    final pinService = ref.read(pinServiceProvider);
    setState(() {
      _lockout = pinService.lockoutState;
      _lockoutMessage = _buildLockoutMessage(_lockout);
    });
  }

  String? _buildLockoutMessage(LockoutState state) {
    if (!state.isLockedOut) return null;
    final remaining = state.remainingLockout;
    final secs = remaining.inSeconds;
    if (secs >= 60) {
      return 'Too many attempts. Try again in ${remaining.inMinutes}m ${secs % 60}s';
    }
    return 'Too many attempts. Try again in ${secs}s';
  }

  // ── Biometric ─────────────────────────────────────────────────────────────

  Future<void> _tryBiometric() async {
    if (_isBusy || _lockout.isLockedOut) return;
    final canUseBio = await _canAuthWithBiometric();
    if (!canUseBio || !mounted) return;

    setState(() => _isBusy = true);
    try {
      final authenticated = await _localAuth.authenticate(
        localizedReason: 'Unlock Kiko',
        options: const AuthenticationOptions(
          biometricOnly: false, // Allow device PIN fallback in system dialog
          stickyAuth: true,
        ),
      );
      if (authenticated && mounted) {
        ref.read(pinServiceProvider).resetLockout();
        widget.onAuthenticated();
      }
    } on PlatformException {
      // Biometric unavailable / cancelled / misconfigured — fall back to PIN.
      // Never surface raw platform messages on the lock screen.
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<bool> _canAuthWithBiometric() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isDeviceSupported = await _localAuth.isDeviceSupported();
      return canCheck && isDeviceSupported;
    } catch (_) {
      return false;
    }
  }

  // ── PIN entry ─────────────────────────────────────────────────────────────

  void _onDigitPressed(String digit) {
    if (_isBusy || _isVerifying || _lockout.isLockedOut) return;
    if (_enteredDigits.length >= 4) return;
    setState(() {
      _enteredDigits.add(digit);
      _errorMessage = null;
    });
    if (_enteredDigits.length == 4) {
      _submitPin();
    }
  }

  void _onBackspace() {
    if (_isBusy || _isVerifying || _enteredDigits.isEmpty) return;
    setState(() {
      _enteredDigits.removeLast();
      _errorMessage = null;
    });
  }

  Future<void> _submitPin() async {
    if (_isBusy || _isVerifying) return;
    // Keep keypad visually active; only block further input while hashing.
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    final pin = _enteredDigits.join();
    final pinService = ref.read(pinServiceProvider);
    final response = await pinService.verifyPin(pin);

    if (!mounted) return;

    switch (response.result) {
      case PinVerifyResult.success:
        setState(() {
          _isVerifying = false;
          _lockout = response.lockoutState;
        });
        widget.onAuthenticated();

      case PinVerifyResult.wrongPin:
        final left = response.attemptsRemaining ?? 0;
        setState(() {
          _isVerifying = false;
          _enteredDigits.clear();
          _lockout = response.lockoutState;
          _errorMessage = left > 0
              ? 'Incorrect PIN. $left attempt${left == 1 ? '' : 's'} remaining.'
              : 'Incorrect PIN.';
          _lockoutMessage = _buildLockoutMessage(_lockout);
        });
        HapticFeedback.heavyImpact();
        await _playShake();
        if (_lockout.isLockedOut) _startLockoutRefresh();

      case PinVerifyResult.lockedOut:
        setState(() {
          _isVerifying = false;
          _enteredDigits.clear();
          _lockout = response.lockoutState;
          _lockoutMessage = _buildLockoutMessage(_lockout);
        });
        await _playShake();
        _startLockoutRefresh();

      case PinVerifyResult.noPinSet:
        // Should not happen on lock screen — treat as bypass.
        setState(() => _isVerifying = false);
        widget.onAuthenticated();
    }
  }

  // ── Lockout countdown refresh ─────────────────────────────────────────────

  void _startLockoutRefresh() {
    Future<void> refresh() async {
      while (mounted && _lockout.isLockedOut) {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (!mounted) return;
        setState(() => _lockoutMessage = _buildLockoutMessage(_lockout));
      }
      if (mounted) setState(() => _lockoutMessage = null);
    }

    refresh();
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: AppContentContainer(
          maxWidth: 480,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 640;
              final contentWidth =
                  (constraints.maxWidth - AppSpacing.lg * 2).clamp(0.0, 480.0);
              // One centered block (header → modest gap → keypad) so there is
              // no Expanded-driven gulf. Scroll + scaleDown keep the biometric
              // sheet / short viewports from overflowing the bottom.
              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: compact ? 40 : 56,
                        color: cs.primary,
                      ),
                      SizedBox(
                          height: compact ? AppSpacing.sm : AppSpacing.md),
                      Text(
                        'Kiko is locked',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Enter your PIN to continue',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                      SizedBox(
                        height: compact ? AppSpacing.md : AppSpacing.xl,
                      ),
                      AnimatedBuilder(
                        animation: _shakeAnimation,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(_shakeAnimation.value, 0),
                            child: child,
                          );
                        },
                        child: _PinDots(
                          length: _enteredDigits.length,
                          isVerifying: _isVerifying,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: _lockout.isLockedOut
                            ? Text(
                                _lockoutMessage ?? '',
                                key: ValueKey(_lockoutMessage),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(color: cs.error),
                              )
                            : (_errorMessage != null
                                ? Text(
                                    _errorMessage!,
                                    key: ValueKey(_errorMessage),
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall
                                        ?.copyWith(color: cs.error),
                                  )
                                : const SizedBox(
                                    height: 18,
                                    key: ValueKey('empty'),
                                  )),
                      ),
                      SizedBox(
                        height: compact ? AppSpacing.md : AppSpacing.xl,
                      ),
                      // Cap keypad height so biometric / short viewports
                      // shrink digits instead of overflowing; scroll covers
                      // the rest if the header still does not fit.
                      SizedBox(
                        width: contentWidth,
                        height: (constraints.maxHeight * 0.48)
                            .clamp(100.0, 300.0),
                        child: FittedBox(
                          fit: BoxFit.contain,
                          alignment: Alignment.topCenter,
                          child: SizedBox(
                            width: contentWidth,
                            child: AppKeypad(
                              onDigit: _lockout.isLockedOut
                                  ? null
                                  : _onDigitPressed,
                              onBackspace: _lockout.isLockedOut
                                  ? null
                                  : _onBackspace,
                              onBiometric: _lockout.isLockedOut
                                  ? null
                                  : _tryBiometric,
                              isBusy: _isBusy,
                            ),
                          ),
                        ),
                      ),
                      if (widget.showForgotPin)
                        TextButton(
                          onPressed: _isBusy ? null : _onForgotPin,
                          child: const Text('Forgot PIN'),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _onForgotPin() async {
    final settings = ref.read(appSettingsProvider);
    final keyService = ref.read(e2eKeyServiceProvider);

    // Determine whether a recovery code hash was saved during setup.
    // verifyRecoveryCodeLocally throws (not returns false) when no hash exists.
    bool codeHashStored = false;
    try {
      await keyService.verifyRecoveryCodeLocally('');
      codeHashStored = true; // didn't throw → hash is present on device
    } catch (_) {
      codeHashStored = false; // threw → no hash stored
    }

    if (!mounted) return;

    if (!codeHashStored) {
      // No recovery code was saved — only option is a manual wipe.
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('No Recovery Code Found'),
          content: const Text(
            'You did not save a recovery code during setup, so the PIN '
            'cannot be reset without losing your local data.\n\n'
            'To continue, clear the app data via Android Settings › Apps › '
            'Kiko › Storage › Clear Storage.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    // Show recovery-code entry sheet.
    if (!mounted) return;
    final reset = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _ForgotPinSheet(keyService: keyService),
    );

    if (reset == true && mounted) {
      // Clear the PIN so the user can set a new one.
      await settings.clearPin();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('PIN cleared. Set a new PIN in Settings › Security.'),
            duration: Duration(seconds: 4),
          ),
        );
        // Unlock — user no longer has a PIN blocking them.
        widget.onAuthenticated();
      }
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _PinDots
// ─────────────────────────────────────────────────────────────────────────────

class _PinDots extends StatelessWidget {
  const _PinDots({
    required this.length,
    this.isVerifying = false,
  });

  final int length;
  final bool isVerifying;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(4, (i) {
        final filled = i < length;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.symmetric(horizontal: 10),
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled
                ? (isVerifying ? cs.primary.withValues(alpha: 0.7) : cs.primary)
                : Colors.transparent,
            border: Border.all(
              color: filled ? cs.primary : cs.outline,
              width: 2,
            ),
          ),
        );
      }),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ForgotPinSheet
// ─────────────────────────────────────────────────────────────────────────────
//
// Bottom sheet that accepts the user's backup recovery code and verifies it
// locally (hash comparison via E2EKeyService). On success, pops with `true`
// so the caller can clear the PIN and let the user set a new one.
// ─────────────────────────────────────────────────────────────────────────────

class _ForgotPinSheet extends StatefulWidget {
  const _ForgotPinSheet({required this.keyService});

  final dynamic keyService; // E2EKeyService — imported via app/providers.dart

  @override
  State<_ForgotPinSheet> createState() => _ForgotPinSheetState();
}

class _ForgotPinSheetState extends State<_ForgotPinSheet> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _controller.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter your recovery code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final valid = await widget.keyService.verifyRecoveryCodeLocally(code);
      if (!mounted) return;
      if (valid == true) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _error = 'Recovery code is incorrect. Try again.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Verification failed. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final mq = MediaQuery.of(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(
          AppSpacing.xl, AppSpacing.xl, AppSpacing.xl, AppSpacing.xl + mq.viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: cs.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Reset PIN with Recovery Code',
            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Enter the recovery code you saved during account setup. '
            'Your data will be preserved — only the PIN lock is removed.',
            style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            controller: _controller,
            enabled: !_busy,
            autofocus: true,
            obscureText: true,
            decoration: InputDecoration(
              labelText: 'Recovery code',
              errorText: _error,
              border: const OutlineInputBorder(),
              suffixIcon: _busy
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : null,
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: const Text('Verify & Reset PIN'),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}
