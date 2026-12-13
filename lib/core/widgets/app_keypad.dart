import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_tokens.dart';

/// Responsive, Accessible Numeric Keypad for PIN and Lock Screens
class AppKeypad extends StatelessWidget {
  const AppKeypad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    this.onBiometric,
    this.isBusy = false,
  });

  final ValueChanged<String>? onDigit;
  final VoidCallback? onBackspace;
  final VoidCallback? onBiometric;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Adapt button size from width and (when bounded) height so short
        // lock / PIN screens do not overflow.
        final byWidth = (constraints.maxWidth / 4.5).clamp(40.0, 68.0);
        final byHeight = constraints.hasBoundedHeight &&
                constraints.maxHeight.isFinite &&
                constraints.maxHeight > 0
            ? ((constraints.maxHeight - 3 * AppSpacing.sm) / 4)
                .clamp(40.0, 68.0)
            : byWidth;
        final buttonSize =
            byWidth < byHeight ? byWidth : byHeight;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildRow(['1', '2', '3'], buttonSize, context),
              const SizedBox(height: AppSpacing.sm),
              _buildRow(['4', '5', '6'], buttonSize, context),
              const SizedBox(height: AppSpacing.sm),
              _buildRow(['7', '8', '9'], buttonSize, context),
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildActionButton(
                    icon: Icons.fingerprint_rounded,
                    tooltip: 'Biometric Unlock',
                    onTap: onBiometric,
                    size: buttonSize,
                    context: context,
                  ),
                  _buildDigitButton('0', buttonSize, context),
                  _buildActionButton(
                    icon: Icons.backspace_outlined,
                    tooltip: 'Backspace',
                    onTap: onBackspace,
                    size: buttonSize,
                    context: context,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRow(List<String> digits, double size, BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits.map((d) => _buildDigitButton(d, size, context)).toList(),
    );
  }

  Widget _buildDigitButton(String digit, double size, BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final enabled = onDigit != null && !isBusy;

    return Semantics(
      button: true,
      label: 'Digit $digit',
      child: SizedBox(
        width: size,
        height: size,
        child: Material(
          color: cs.surfaceContainerHigh,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled
                ? () {
                    HapticFeedback.lightImpact();
                    onDigit!(digit);
                  }
                : null,
            child: Center(
              child: Text(
                digit,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: (size * 0.42).clamp(18.0, 28.0),
                      height: 1,
                      color: enabled ? cs.onSurface : cs.outline,
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
    required double size,
    required BuildContext context,
  }) {
    final cs = Theme.of(context).colorScheme;
    final enabled = onTap != null && !isBusy;

    return Semantics(
      button: true,
      label: tooltip,
      child: SizedBox(
        width: size,
        height: size,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled
                ? () {
                    HapticFeedback.lightImpact();
                    onTap();
                  }
                : null,
            child: Center(
              child: Icon(
                icon,
                size: 24,
                color: enabled ? cs.onSurfaceVariant : cs.outline.withValues(alpha: 0.3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
