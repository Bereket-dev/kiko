import 'package:flutter/material.dart';

/// Full-screen animated splash shown during cold-start bootstrap.
///
/// Animation: the K mark scales from 0.72 → 1.0 and fades in over 480 ms
/// with an ease-out curve, giving the impression of snappy, purposeful motion.
/// The background is always cobalt (#2563EB) regardless of theme pref so it
/// matches the native launch window exactly — no flash on transition.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  static const Color _cobalt = Color(0xFF2563EB);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );

    _scale = Tween<double>(begin: 0.72, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic),
    );

    _fade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _ctrl,
        // Fade completes slightly before scale so the logo "arrives" cleanly.
        curve: const Interval(0.0, 0.75, curve: Curves.easeOut),
      ),
    );

    // Start immediately — no delay, we want the first frame to feel alive.
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: SplashScreen._cobalt,
      child: Center(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, child) {
            return FadeTransition(
              opacity: _fade,
              child: ScaleTransition(
                scale: _scale,
                child: child,
              ),
            );
          },
          child: Image.asset(
            'assets/icons/standalone_fg.png',
            width: 120,
            height: 120,
            // The fg asset is a white K on transparent — renders perfectly on cobalt.
            filterQuality: FilterQuality.high,
          ),
        ),
      ),
    );
  }
}
