import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_content_container.dart';
import '../../core/widgets/app_keypad.dart';

// ─────────────────────────────────────────────────────────────────────────────
// PinSetupScreen
// ─────────────────────────────────────────────────────────────────────────────
//
// Two-step PIN setup:
//   Step 1 — user enters a new 4-digit PIN.
//   Step 2 — user confirms by re-entering the same PIN.
//
// [onComplete] is called after successful setup (or skip).
// [allowSkip]  when true, shows a "Skip" action (first-launch flow).
// [isChanging] when true, the title says "Change PIN" instead of "Set up PIN".
// ─────────────────────────────────────────────────────────────────────────────

class PinSetupScreen extends ConsumerStatefulWidget {
  const PinSetupScreen({
    super.key,
    required this.onComplete,
    this.allowSkip = false,
    this.isChanging = false,
  });

  final VoidCallback onComplete;
  final bool allowSkip;
  final bool isChanging;

  @override
  ConsumerState<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends ConsumerState<PinSetupScreen> {
  final List<String> _entered = [];
  String? _firstPin;
  bool _isConfirmStep = false;
  String? _errorMessage;
  bool _isSaving = false;

  String get _title {
    if (widget.isChanging) return _isConfirmStep ? 'Confirm new PIN' : 'Enter new PIN';
    return _isConfirmStep ? 'Confirm PIN' : 'Set up PIN';
  }

  String get _subtitle {
    if (_isConfirmStep) return 'Re-enter your PIN to confirm';
    return 'Choose a 4-digit PIN to protect your data';
  }

  void _onDigitPressed(String digit) {
    if (_isSaving) return;
    if (_entered.length >= 4) return;
    setState(() {
      _entered.add(digit);
      _errorMessage = null;
    });
    if (_entered.length == 4) {
      _onComplete();
    }
  }

  void _onBackspace() {
    if (_isSaving || _entered.isEmpty) return;
    setState(() {
      _entered.removeLast();
      _errorMessage = null;
    });
  }

  Future<void> _onComplete() async {
    final pin = _entered.join();

    if (!_isConfirmStep) {
      // Step 1 → move to confirmation
      setState(() {
        _firstPin = pin;
        _entered.clear();
        _isConfirmStep = true;
      });
      return;
    }

    // Step 2 — confirmation step
    if (pin != _firstPin) {
      HapticFeedback.vibrate();
      setState(() {
        _entered.clear();
        _isConfirmStep = false;
        _firstPin = null;
        _errorMessage = "PINs didn't match. Please try again.";
      });
      return;
    }

    // Save PIN
    setState(() => _isSaving = true);
    try {
      await ref.read(pinServiceProvider).setPin(pin);
      if (mounted) widget.onComplete();
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _entered.clear();
          _isConfirmStep = false;
          _firstPin = null;
          _errorMessage = 'Failed to save PIN. Please try again.';
        });
      }
    }
  }

  void _onSkip() {
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(_title),
        actions: [
          if (widget.allowSkip)
            TextButton(
              onPressed: _isSaving ? null : _onSkip,
              child: const Text('Skip'),
            ),
        ],
      ),
      body: SafeArea(
        child: AppContentContainer(
          maxWidth: 480,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 640;
              return Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        compact ? AppSpacing.lg : AppSpacing.xxl,
                        AppSpacing.lg,
                        AppSpacing.md,
                      ),
                      child: Column(
                        children: [
                          Icon(
                            _isConfirmStep
                                ? Icons.lock_outline_rounded
                                : Icons.lock_open_outlined,
                            size: compact ? 40 : 56,
                            color: cs.primary,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            _title,
                            style: theme.textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            _subtitle,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: cs.onSurfaceVariant),
                          ),
                          SizedBox(
                            height: compact ? AppSpacing.md : AppSpacing.xl,
                          ),
                          _PinDots(length: _entered.length),
                          const SizedBox(height: AppSpacing.md),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: _errorMessage != null
                                ? Text(
                                    _errorMessage!,
                                    key: ValueKey(_errorMessage),
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall
                                        ?.copyWith(color: cs.error),
                                  )
                                : const SizedBox(
                                    height: 20,
                                    key: ValueKey('empty'),
                                  ),
                          ),
                          if (_isSaving)
                            const Padding(
                              padding: EdgeInsets.only(top: AppSpacing.sm),
                              child: LinearProgressIndicator(),
                            ),
                        ],
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight:
                          (constraints.maxHeight * 0.55).clamp(160.0, 340.0),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: constraints.maxWidth,
                        child: AppKeypad(
                          onDigit: _isSaving ? null : _onDigitPressed,
                          onBackspace: _isSaving ? null : _onBackspace,
                        ),
                      ),
                    ),
                  ),
                  _StepIndicator(step: _isConfirmStep ? 2 : 1),
                  const SizedBox(height: AppSpacing.sm),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _PinDots
// ─────────────────────────────────────────────────────────────────────────────

class _PinDots extends StatelessWidget {
  const _PinDots({required this.length});
  final int length;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(4, (i) {
        final filled = i < length;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(horizontal: 10),
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled ? cs.primary : Colors.transparent,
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
// _StepIndicator
// ─────────────────────────────────────────────────────────────────────────────

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.step});
  final int step;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(2, (i) {
        final active = i + 1 == step;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: active ? 24 : 8,
          height: 8,
          decoration: BoxDecoration(
            borderRadius: AppRadii.borderPill,
            color: active ? cs.primary : cs.outlineVariant,
          ),
        );
      }),
    );
  }
}
