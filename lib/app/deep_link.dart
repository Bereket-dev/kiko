import 'package:flutter/services.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DeepLinkChannel
// ─────────────────────────────────────────────────────────────────────────────
//
// Dart side of the "com.bereket.kiko/deep_link" MethodChannel defined in
// MainActivity.
//
// Native side forwards kiko:// VIEW intents (alarm ring screen "Open lead /
// Open plan" buttons and alarm shade notifications) as in-app router paths:
//
//   • [takeInitialRoute] — pulls the route that launched the Activity
//     (cold start). Returns null when the app was opened normally.
//   • [listen]           — registers the live push handler used when a new
//     VIEW intent arrives while Flutter is already running.
//
// Both funnel through [DeepLinkRoute.normalize], which whitelists the
// navigable prefixes so a malformed URI can never wander the router.
// ─────────────────────────────────────────────────────────────────────────────

abstract final class DeepLinkChannel {
  static const _channel = MethodChannel('com.bereket.kiko/deep_link');

  /// Route prefixes a kiko:// deep link is allowed to navigate to.
  static const allowedPrefixes = <String>[
    '/leads/',
    '/call-plan/',
  ];

  /// Consumes the cold-start deep-link route, if the app was launched from a
  /// kiko:// intent. Returns null on a normal launch or on non-Android
  /// platforms where the channel does not exist.
  static Future<String?> takeInitialRoute() async {
    try {
      final route = await _channel.invokeMethod<String>('takeInitialRoute');
      return normalizeDeepLinkRoute(route);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Registers the handler for routes pushed while the app is running.
  static void listen(void Function(String route) onRoute) {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'route') return;
      final route = normalizeDeepLinkRoute(call.arguments as String?);
      if (route != null) onRoute(route);
    });
  }
}

/// Normalizes a raw native route: keeps only whitelisted lead / call-plan
/// paths so nothing else can hijack navigation.
String? normalizeDeepLinkRoute(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final route = raw.startsWith('/') ? raw : '/$raw';
  for (final prefix in DeepLinkChannel.allowedPrefixes) {
    if (route.startsWith(prefix)) return route;
  }
  return null;
}
