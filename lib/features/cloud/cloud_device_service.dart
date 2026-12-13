import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/settings/app_settings.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Data classes
// ─────────────────────────────────────────────────────────────────────────────

/// Represents a device registered in the cloud keystore.
class DeviceInfo {
  const DeviceInfo({
    required this.deviceId,
    required this.deviceName,
    required this.registeredAt,
  });

  final String deviceId;
  final String deviceName;
  final DateTime registeredAt;

  factory DeviceInfo.fromMap(Map<String, dynamic> map) {
    return DeviceInfo(
      deviceId: map['deviceId'] as String,
      deviceName: map['deviceName'] as String,
      registeredAt: _parseDateTime(map['registeredAt']),
    );
  }

  static DateTime _parseDateTime(dynamic value) {
    if (value is Timestamp) return value.toDate().toLocal();
    if (value is String) return DateTime.parse(value).toLocal();
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
    if (value is double) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }
    // Firestore Timestamp-like map: { _seconds, _nanoseconds } or { seconds, nanoseconds }
    if (value is Map) {
      final seconds = value['seconds'] ?? value['_seconds'];
      if (seconds is int) {
        return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
      }
      if (seconds is double) {
        return DateTime.fromMillisecondsSinceEpoch((seconds * 1000).toInt());
      }
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  @override
  String toString() =>
      'DeviceInfo(deviceId: $deviceId, deviceName: $deviceName, '
      'registeredAt: $registeredAt)';
}

// ─────────────────────────────────────────────────────────────────────────────
// Custom exceptions
// ─────────────────────────────────────────────────────────────────────────────

class DeviceAlreadyRegisteredException implements Exception {
  const DeviceAlreadyRegisteredException();

  @override
  String toString() =>
      'DeviceAlreadyRegisteredException: this device is already registered';
}

class MaxDevicesException implements Exception {
  const MaxDevicesException();

  @override
  String toString() =>
      'MaxDevicesException: maximum number of registered devices reached '
      '(limit: ${CloudDeviceService.maxDevices})';
}

class InvalidOtpException implements Exception {
  const InvalidOtpException();

  @override
  String toString() => 'InvalidOtpException: the OTP code is invalid or expired';
}

// ─────────────────────────────────────────────────────────────────────────────
// CloudDeviceService — Spark-compatible (Firestore client, no Cloud Functions)
// ─────────────────────────────────────────────────────────────────────────────

/// Manages device registration via Firestore.
///
/// Cloud Functions require Blaze billing. This client path works on Spark by
/// writing `users/{uid}/devices/{deviceId}` directly under security rules.
/// Email OTP is skipped: Firebase Auth sign-in already proves account access.
class CloudDeviceService {
  CloudDeviceService(this._settings);

  final AppSettings _settings;

  /// Maximum number of devices a single user may register.
  static const int maxDevices = 2;

  /// Email OTP via Cloud Functions is unavailable on Spark.
  /// Auth session is treated as sufficient proof.
  static const bool emailOtpRequired = false;

  CollectionReference<Map<String, dynamic>> _devicesCol(String userId) =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('devices');

  Future<void> registerDevice({
    required String userId,
    required String deviceId,
    required String deviceName,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != userId) {
      throw StateError('Must be signed in as $userId to register a device');
    }

    final col = _devicesCol(userId);
    final existing = await col.doc(deviceId).get();
    if (existing.exists) {
      throw const DeviceAlreadyRegisteredException();
    }

    final all = await col.get();
    if (all.size >= maxDevices) {
      throw const MaxDevicesException();
    }

    await col.doc(deviceId).set({
      'deviceId': deviceId,
      'deviceName': deviceName,
      'registeredAt': FieldValue.serverTimestamp(),
    });
  }

  Future<List<DeviceInfo>> listDevices(String userId) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != userId) {
      throw StateError('Must be signed in as $userId to list devices');
    }

    final snap = await _devicesCol(userId).get();
    return snap.docs.map((doc) {
      final data = doc.data();
      return DeviceInfo.fromMap({
        'deviceId': data['deviceId'] ?? doc.id,
        'deviceName': data['deviceName'] ?? 'Device',
        'registeredAt': data['registeredAt'],
      });
    }).toList()
      ..sort((a, b) => b.registeredAt.compareTo(a.registeredAt));
  }

  Future<void> removeDevice({
    required String userId,
    required String deviceId,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != userId) {
      throw StateError('Must be signed in as $userId to remove a device');
    }
    await _devicesCol(userId).doc(deviceId).delete();
  }

  /// No-op token for Spark — Auth session replaces email OTP.
  Future<String> requestOtp(String email) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('Sign in before requesting device verification');
    }
    final normalized = email.trim().toLowerCase();
    final accountEmail = user.email?.trim().toLowerCase();
    if (accountEmail != null &&
        accountEmail.isNotEmpty &&
        normalized.isNotEmpty &&
        accountEmail != normalized) {
      throw StateError('Email must match the signed-in account');
    }
    return 'client-auth:${user.uid}';
  }

  /// Accepts the Spark client-auth token from [requestOtp].
  Future<void> verifyOtp({
    required String otpToken,
    required String otpCode,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || otpToken != 'client-auth:${user.uid}') {
      throw const InvalidOtpException();
    }
    // otpCode ignored — Cloud Functions OTP is not available on Spark.
  }

  Future<bool> isCurrentDeviceRegistered(String userId) async {
    final currentDeviceId = await _settings.getDeviceId();
    if (currentDeviceId == null) return false;

    final devices = await listDevices(userId);
    return devices.any((d) => d.deviceId == currentDeviceId);
  }
}
