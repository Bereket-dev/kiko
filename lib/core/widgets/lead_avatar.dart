import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Hashed-colour initials circle, or photo when [imagePath] exists on disk.
///
/// Shared across leads list, search, detail, merge, and duplicate dialogs.
/// Light mode uses soft pastel fills; dark mode uses muted board-toned fills
/// so avatars don't glow on dark pin cards.
class LeadAvatar extends StatelessWidget {
  const LeadAvatar({
    super.key,
    required this.name,
    this.imagePath,
    this.size = AppSpacing.pinAvatarMd,
  });

  final String name;
  final String? imagePath;
  final double size;

  static const _lightPairs = <(Color, Color)>[
    (Color(0xFFD8EFDF), Color(0xFF2D6A4F)),
    (Color(0xFFE3F2FD), Color(0xFF0D47A1)),
    (Color(0xFFFAE0D6), Color(0xFFC45C3A)),
    (Color(0xFFF3E5F5), Color(0xFF4A148C)),
    (Color(0xFFE0F2F1), Color(0xFF00695C)),
    (Color(0xFFFFF3E0), Color(0xFFE65100)),
  ];

  /// Dark pairs: muted fills + lightened foregrounds for WCAG on dark pins.
  static const _darkPairs = <(Color, Color)>[
    (Color(0xFF1B4332), Color(0xFF95D5B2)),
    (Color(0xFF0A2B60), Color(0xFF90CAF9)),
    (Color(0xFF4A1E0D), Color(0xFFE8956C)),
    (Color(0xFF380E54), Color(0xFFCE93D8)),
    (Color(0xFF00332E), Color(0xFF80CBC4)),
    (Color(0xFF4A2800), Color(0xFFFFB74D)),
  ];

  static (Color, Color) colorsFor(String name, {required bool isDark}) {
    final pairs = isDark ? _darkPairs : _lightPairs;
    if (name.isEmpty) return pairs[0];
    final idx =
        name.codeUnits.fold(0, (sum, c) => sum + c) % pairs.length;
    return pairs[idx];
  }

  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (bg, fg) = colorsFor(name, isDark: isDark);

    if (imagePath != null) {
      final file = File(imagePath!);
      if (file.existsSync()) {
        return ClipOval(
          child: Image.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (context, error, _) =>
                _InitialsCircle(name: name, size: size, bg: bg, fg: fg),
          ),
        );
      }
    }

    return _InitialsCircle(name: name, size: size, bg: bg, fg: fg);
  }
}

class _InitialsCircle extends StatelessWidget {
  const _InitialsCircle({
    required this.name,
    required this.size,
    required this.bg,
    required this.fg,
  });

  final String name;
  final double size;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        LeadAvatar.initials(name),
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              fontSize: size * 0.32,
            ),
      ),
    );
  }
}
