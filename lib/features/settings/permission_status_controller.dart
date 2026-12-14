import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/pigeon/permissions_api.g.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Permission status — single Dart source of truth
// ─────────────────────────────────────────────────────────────────────────────
//
// Mirrors live Android permission/role state via [PermissionsApi].
// Never synthesizes "granted". AppSettings feature toggles stay separate.
// ─────────────────────────────────────────────────────────────────────────────

/// Production client. Tests may override via [permissionsApiProvider].
final permissionsApiProvider = Provider<PermissionsApi>((ref) {
  return PermissionsApi();
});

/// Live Android permission snapshot. Refreshes on app resume.
final permissionStatusProvider =
    AsyncNotifierProvider<PermissionStatusController, PermissionStatus>(
  PermissionStatusController.new,
);

class PermissionStatusController extends AsyncNotifier<PermissionStatus> {
  PermissionsApi get _api => ref.read(permissionsApiProvider);

  AppLifecycleListener? _lifecycle;

  @override
  Future<PermissionStatus> build() async {
    _lifecycle?.dispose();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        unawaited(refresh(quiet: true));
      },
    );
    ref.onDispose(() {
      _lifecycle?.dispose();
      _lifecycle = null;
    });
    return _api.checkPermissions();
  }

  /// Re-read permission state from Android.
  Future<PermissionStatus> refresh({bool quiet = false}) async {
    if (!quiet) {
      state = const AsyncLoading();
    }
    try {
      final status = await _api.checkPermissions();
      state = AsyncData(status);
      return status;
    } catch (e, st) {
      if (!quiet || !state.hasValue) {
        state = AsyncError(e, st);
      }
      rethrow;
    }
  }

  Future<bool> requestCallScreening() => _request(
        _api.requestCallScreeningRole,
        (s) => s.hasCallScreening,
      );

  Future<bool> requestOverlay() => _request(
        _api.requestOverlayPermission,
        (s) => s.hasOverlay,
      );

  Future<bool> requestCallLog() => _request(
        _api.requestCallLogPermission,
        (s) => s.hasCallLog,
      );

  Future<bool> requestPhoneState() => _request(
        _api.requestPhoneStatePermission,
        (s) => s.hasPhoneState,
      );

  Future<bool> requestNotifications() => _request(
        _api.requestNotificationsPermission,
        (s) => s.hasNotifications,
      );

  Future<bool> requestBatteryExemption() => _request(
        _api.requestBatteryOptimizationExemption,
        (s) => s.hasBatteryOptimizationExempt,
      );

  Future<bool> requestAudio() => _request(
        _api.requestAudioPermission,
        (s) => s.hasAudioAccess,
      );

  Future<bool> requestExactAlarms() => _request(
        _api.requestExactAlarmsPermission,
        (s) => s.hasExactAlarms,
      );

  Future<void> openAppSettings() => _api.openAppSettings();

  /// Runs the native request, then re-checks Android and returns the field.
  Future<bool> _request(
    Future<bool> Function() request,
    bool Function(PermissionStatus status) readField,
  ) async {
    try {
      await request();
    } on PlatformException catch (e) {
      debugPrint('Permission request failed: ${e.message}');
    } catch (e) {
      debugPrint('Permission request failed: $e');
    }
    try {
      final status = await refresh(quiet: true);
      return readField(status);
    } catch (e, st) {
      state = AsyncError(e, st);
      return false;
    }
  }
}

/// Bridge health derived from the live permission snapshot.
final bridgeHealthProvider = Provider<AsyncValue<BridgeHealth>>((ref) {
  final asyncStatus = ref.watch(permissionStatusProvider);
  return asyncStatus.when(
    data: (status) => AsyncData(
      BridgeHealth(
        permissionsReachable: true,
        permissionStatus: status,
      ),
    ),
    loading: () => const AsyncLoading(),
    error: (e, _) => AsyncData(
      BridgeHealth(
        permissionsReachable: false,
        error: e.toString(),
      ),
    ),
  );
});

class BridgeHealth {
  const BridgeHealth({
    required this.permissionsReachable,
    this.permissionStatus,
    this.error,
  });

  final bool permissionsReachable;
  final PermissionStatus? permissionStatus;
  final String? error;

  bool get healthy => permissionsReachable;
}
