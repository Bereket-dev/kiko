import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

/// Hashed-colour initials circle, or photo when [imagePath] exists on disk.
///
/// Shared across leads list, search, detail, merge, and duplicate dialogs.
/// Soft, low-saturation fills so avatars don't compete with content.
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

  // Light: quiet pastel fills + mid-tone glyphs
  static const _lightPairs = <(Color, Color)>[
    (Color(0xFFEFF6FF), Color(0xFF3B82F6)), // blue
    (Color(0xFFF0FDFA), Color(0xFF0F766E)), // teal
    (Color(0xFFFFF7ED), Color(0xFFC2410C)), // amber
    (Color(0xFFF5F3FF), Color(0xFF6D28D9)), // violet
    (Color(0xFFF0FDF4), Color(0xFF15803D)), // green
    (Color(0xFFFFF1F2), Color(0xFFBE123C)), // rose
  ];

  // Dark: muted fills, lighter foregrounds
  static const _darkPairs = <(Color, Color)>[
    (Color(0xFF1E293B), Color(0xFF93C5FD)), // blue
    (Color(0xFF134E4A), Color(0xFF5EEAD4)), // teal
    (Color(0xFF431407), Color(0xFFFBBF24)), // amber
    (Color(0xFF1E1B2E), Color(0xFFDDD6FE)), // violet
    (Color(0xFF14532D), Color(0xFF86EFAC)), // green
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
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
              fontSize: size * 0.32,
            ),
      ),
    );
  }
}
