import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import 'lock_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AppLockWrapper
// ─────────────────────────────────────────────────────────────────────────────
//
// Wraps the entire app widget tree and shows a [LockScreen] overlay whenever:
//   • The app returns from background and auto-lock timeout has expired.
//   • The app was just launched and a PIN is set ([initialLocked] from bootstrap).
//
// Cold start: bootstrap resolves PIN presence before [KikoApp] mounts, so the
// first Flutter frame is either lock or home — never home-then-lock.
//
// Auto-lock logic:
//   • Arm the timer only when the app is [AppLifecycleState.hidden] (not
//     visible). That is a real leave (Home / Recents / another app).
//   • [paused] / [inactive] alone do NOT arm lock — ANR dialogs, biometric
//     sheets, permission prompts, and other system UI pause without hiding
//     and must not lock the session.
//   • On resume, compare elapsed time to [AppSettings.autoLockTimeoutMs].
//   • A timeout of 0 ms means "lock ASAP after a real background" — a short
//     floor still filters flickers from system UI.
//   • After unlock, a brief grace window absorbs biometric / system-UI resume
//     churn so the lock screen does not immediately reappear.
//   • Cold start and explicit "Lock now" still lock immediately when a PIN
//     is set (security).
//   • If no PIN is set, the wrapper is transparent (passes through).
//
// The [LockScreen] is shown as a full-screen overlay using [Stack] so the
// Navigator state (and all provider state) is preserved beneath it.
// ─────────────────────────────────────────────────────────────────────────────

/// Ignore auto-lock for this long after a successful unlock so biometric /
/// system-UI lifecycle churn cannot immediately re-lock.
const _postUnlockGrace = Duration(seconds: 2);

/// Floor applied when the user chose "Immediately" (0 ms), so brief
/// background flickers from system sheets don't count as a real leave.
const _immediateLockFloorMs = 800;

class AppLockWrapper extends ConsumerStatefulWidget {
  const AppLockWrapper({
    super.key,
    required this.child,
    this.initialLocked = false,
  });

  final Widget child;

  /// When true, the first frame shows [LockScreen] (resolved during bootstrap).
  /// Avoids flashing the unlocked app before the async PIN check completes.
  final bool initialLocked;

  @override
  ConsumerState<AppLockWrapper> createState() => _AppLockWrapperState();
}

class _AppLockWrapperState extends ConsumerState<AppLockWrapper>
    with WidgetsBindingObserver {
  late bool _locked;
  DateTime? _backgroundedAt;
  DateTime? _unlockedAt;

  @override
  void initState() {
    super.initState();
    _locked = widget.initialLocked;
    WidgetsBinding.instance.addObserver(this);
    // Listen for programmatic "Lock now" requests (e.g. from settings screen).
    appLockNotifier.addListener(_onExternalLockRequest);
    // Cold-start lock is decided in bootstrap. Only re-check if we started
    // unlocked (e.g. no PIN at boot) so we never flash home → lock.
    if (!_locked) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkInitialLock();
      });
    }
  }

  @override
  void dispose() {
    appLockNotifier.removeListener(_onExternalLockRequest);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onExternalLockRequest() {
    if (appLockNotifier.value && mounted) {
      setState(() => _locked = true);
      // Reset the notifier so it can fire again next time.
      appLockNotifier.value = false;
    }
  }

  Future<void> _checkInitialLock() async {
    final settings = ref.read(appSettingsProvider);
    final hasPinSet = await settings.hasPinSet();
    if (hasPinSet && mounted) {
      setState(() => _locked = true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
        // App is not visible — real background leave. Arm auto-lock timer.
        _backgroundedAt ??= DateTime.now();

      case AppLifecycleState.resumed:
        _checkAutoLock();

      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
        // Pause/inactive without hide = system UI (ANR, biometric, sheets).
        // Do not arm auto-lock here.
        break;

      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _checkAutoLock() async {
    // If already locked, nothing to do.
    if (_locked) return;

    // Absorb resume churn right after unlock (biometric UI, etc.).
    final unlockedAt = _unlockedAt;
    if (unlockedAt != null &&
        DateTime.now().difference(unlockedAt) < _postUnlockGrace) {
      _backgroundedAt = null;
      return;
    }

    final settings = ref.read(appSettingsProvider);
    final hasPinSet = await settings.hasPinSet();
    if (!hasPinSet) return;

    final backgroundedAt = _backgroundedAt;
    if (backgroundedAt == null) {
      // Never left (or already handled) — do not lock "for safety".
      return;
    }

    final timeoutMs = settings.autoLockTimeoutMs;
    final effectiveTimeoutMs =
        timeoutMs <= 0 ? _immediateLockFloorMs : timeoutMs;
    final elapsed = DateTime.now().difference(backgroundedAt).inMilliseconds;
    if (elapsed >= effectiveTimeoutMs) {
      if (mounted) setState(() => _locked = true);
    }
    _backgroundedAt = null;
  }

  void _onAuthenticated() {
    if (mounted) {
      setState(() {
        _locked = false;
        _backgroundedAt = null;
        _unlockedAt = DateTime.now();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_locked)
          LockScreen(
            key: const ValueKey('lock_screen'),
            onAuthenticated: _onAuthenticated,
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// lockNow — programmatically lock the app (e.g. from settings)
// ─────────────────────────────────────────────────────────────────────────────

/// A [ValueNotifier] that the settings screen can flip to programmatically
/// trigger a lock. [AppLockWrapper] listens and sets [_locked] accordingly.
///
/// Usage:
///   appLockNotifier.value = true;
final appLockNotifier = ValueNotifier<bool>(false);
