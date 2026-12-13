import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Hashed-colour initials circle, or photo when [imagePath] exists on disk.
///
/// Shared across leads list, search, detail, merge, and duplicate dialogs.
/// Light mode uses cool Signal Field pastels; dark mode uses muted slate fills
/// so avatars don't glow on dark cards.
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

  // Warmer, more distinct light pairs — each hue is clearly different at a glance
  static const _lightPairs = <(Color, Color)>[
    (Color(0xFFEFF6FF), Color(0xFF2563EB)), // cobalt blue
    (Color(0xFFE6FAF8), Color(0xFF0D9488)), // signal teal
    (Color(0xFFFFF7ED), Color(0xFFEA580C)), // warm amber/orange
    (Color(0xFFF5F3FF), Color(0xFF7C3AED)), // violet
    (Color(0xFFF0FDF4), Color(0xFF16A34A)), // fresh green
    (Color(0xFFFFF1F2), Color(0xFFE11D48)), // rose
  ];

  // Dark pairs: muted fills, lighter foregrounds for contrast on dark cards
  static const _darkPairs = <(Color, Color)>[
    (Color(0xFF172554), Color(0xFF93C5FD)), // cobalt
    (Color(0xFF0F2F2E), Color(0xFF5EEAD4)), // teal
    (Color(0xFF431407), Color(0xFFFBBF24)), // amber
    (Color(0xFF2E1065), Color(0xFFDDD6FE)), // violet
    (Color(0xFF052E16), Color(0xFF86EFAC)), // green
    (Color(0xFF4C0519), Color(0xFFFDA4AF)), // rose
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
    final initials = _InitialsCircle(name: name, size: size, bg: bg, fg: fg);

    if (imagePath == null || imagePath!.isEmpty) return initials;

    // Decode at display size (device pixels) — avoids full-res decode jank
    // while scrolling the leads list. Skip sync exists checks; errorBuilder
    // falls back to initials if the file is missing.
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final px = (size * dpr).round().clamp(48, 256);

    return ClipOval(
      child: Image.file(
        File(imagePath!),
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: px,
        cacheHeight: px,
        gaplessPlayback: true,
        errorBuilder: (context, error, _) => initials,
      ),
    );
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
