import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Reusable layout wrapper that caps content width at 600dp and centers it.
///
/// Ensures compliance with requirement:
/// "On wide screens, cap content width at about 600dp and center it. No two-pane layouts."
class AppContentContainer extends StatelessWidget {
  const AppContentContainer({
    super.key,
    required this.child,
    this.maxWidth = AppSpacing.maxContentWidth,
    this.alignment = Alignment.topCenter,
    this.padding,
  });

  final Widget child;
  final double maxWidth;
  final AlignmentGeometry alignment;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    Widget content = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    );

    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }

    return Align(
      alignment: alignment,
      child: content,
    );
  }
}

extension AppContentExtension on Widget {
  /// Wraps this widget in an [AppContentContainer] with max width 600dp.
  Widget centeredMaxWidth({
    double maxWidth = 600.0,
    EdgeInsetsGeometry? padding,
    AlignmentGeometry alignment = Alignment.topCenter,
  }) {
    return AppContentContainer(
      maxWidth: maxWidth,
      padding: padding,
      alignment: alignment,
      child: this,
    );
  }
}
