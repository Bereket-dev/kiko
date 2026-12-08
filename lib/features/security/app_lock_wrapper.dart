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
//   • The app was just launched and a PIN is set.
//
// Auto-lock logic:
//   • When the app is fully backgrounded ([AppLifecycleState.paused]), record
//     the timestamp. Transient [hidden]/[inactive] states (dialer, picker,
//     permission sheets, biometric UI) are ignored so in-app actions don't
//     re-lock.
//   • On resume, compare elapsed time to [AppSettings.autoLockTimeoutMs].
//   • A timeout of 0 ms means "lock ASAP after a real background" — a short
//     floor still filters flickers from system UI.
//   • After unlock, a brief grace window absorbs biometric / system-UI resume
//     churn so the lock screen does not immediately reappear.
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
  const AppLockWrapper({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockWrapper> createState() => _AppLockWrapperState();
}

class _AppLockWrapperState extends ConsumerState<AppLockWrapper>
    with WidgetsBindingObserver {
  bool _locked = false;
  DateTime? _backgroundedAt;
  DateTime? _unlockedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Listen for programmatic "Lock now" requests (e.g. from settings screen).
    appLockNotifier.addListener(_onExternalLockRequest);
    // Check if we should lock on startup.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkInitialLock();
    });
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
      case AppLifecycleState.paused:
        // Only a full background counts — not hidden/inactive flickers from
        // dialer, pickers, share sheets, or biometric prompts.
        _backgroundedAt = DateTime.now();

      case AppLifecycleState.resumed:
        _checkAutoLock();

      case AppLifecycleState.hidden:
      case AppLifecycleState.inactive:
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
