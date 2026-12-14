// ─────────────────────────────────────────────────────────────────────────────
// api_shims.dart  —  TEST FAKES ONLY
//
// These classes are no-op implementations of the Pigeon-generated API
// clients, intended for use in widget and unit tests that run on the host
// (not on a real Android device).
//
// In production code, use the real generated clients directly:
//   • AlarmsApiClient          (lib/core/pigeon/alarms_api.g.dart)
//   • PendingEventsApiClient   (lib/core/pigeon/pending_events.g.dart)
//   • CallLogApiClient         (lib/core/pigeon/call_log_api.g.dart)
//   • RecordingFilesApiClient  (lib/core/pigeon/recording_files_api.g.dart)
//   • PermissionsApi           (lib/core/pigeon/permissions_api.g.dart)
//   • SettingsSyncApiClient    (lib/core/pigeon/settings_sync.g.dart)
//   • LookupIndexApiClient     (lib/core/pigeon/lookup_index.g.dart)
//
// Usage in tests:
//   inject via constructor overrides on the services that accept a client.
//   e.g.  AlarmService(client: FakeAlarmsApiClient())
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/services.dart';

import 'alarms_api.g.dart';
import 'call_log_api.g.dart';
import 'lookup_index.g.dart';
import 'pending_events.g.dart';
import 'permissions_api.g.dart';
import 'recording_files_api.g.dart';
import 'settings_sync.g.dart';

// ─────────────────────────────────────────────────────────────────────────────
// FakeAlarmsApiClient
// ─────────────────────────────────────────────────────────────────────────────

class FakeAlarmsApiClient extends AlarmsApiClient {
  FakeAlarmsApiClient() : super(binaryMessenger: _noOpMessenger);

  final scheduled = <ScheduledAlarm>[];
  final cancelled = <String>[];
  bool cancelledAll = false;

  @override
  Future<void> scheduleAlarm(ScheduledAlarm alarm) async {
    scheduled.add(alarm);
  }

  @override
  Future<void> cancelAlarm(String alarmId) async {
    cancelled.add(alarmId);
  }

  @override
  Future<void> cancelAllAlarms() async {
    cancelledAll = true;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FakePendingEventsApiClient
// ─────────────────────────────────────────────────────────────────────────────

class FakePendingEventsApiClient extends PendingEventsApiClient {
  FakePendingEventsApiClient({List<PendingCallEvent>? events})
      : _events = events ?? [],
        super(binaryMessenger: _noOpMessenger);

  final List<PendingCallEvent> _events;
  bool cleared = false;

  @override
  Future<List<PendingCallEvent?>> drainPendingEvents() async => List.of(_events);

  @override
  Future<void> clearPendingEvents() async {
    cleared = true;
    _events.clear();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FakeCallLogApiClient
// ─────────────────────────────────────────────────────────────────────────────

class FakeCallLogApiClient extends CallLogApiClient {
  FakeCallLogApiClient({List<CallLogEntry>? entries})
      : _entries = entries ?? [],
        super(binaryMessenger: _noOpMessenger);

  final List<CallLogEntry> _entries;

  @override
  Future<List<CallLogEntry?>> getRecentCalls(
      int sinceTimestampMs, int limit) async {
    return _entries
        .where((e) => e.timestampMs > sinceTimestampMs)
        .take(limit)
        .toList();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FakeRecordingFilesApiClient
// ─────────────────────────────────────────────────────────────────────────────

class FakeRecordingFilesApiClient extends RecordingFilesApi {
  FakeRecordingFilesApiClient({List<RecordingFile>? files})
      : _files = files ?? [],
        super(binaryMessenger: _noOpMessenger);

  final List<RecordingFile> _files;
  String? savedFolderUri;

  @override
  Future<void> setRecordingsFolderUri(String uri) async {
    savedFolderUri = uri;
  }

  @override
  Future<String?> pickRecordingsFolder() async {
    const uri =
        'content://com.android.externalstorage.documents/tree/primary%3ARecordings%2FCall';
    savedFolderUri = uri;
    return uri;
  }

  @override
  Future<String?> getRecordingsFolderUri() async => savedFolderUri;

  @override
  Future<List<RecordingFile>> getRecordingsSince(int sinceTimestampMs) async {
    return _files
        .where((f) => f.lastModifiedMs >= sinceTimestampMs)
        .toList();
  }

  final imported = <String, String>{};
  final deletedLeadIds = <String>[];
  final opened = <String>[];

  @override
  Future<String?> importRecordingToLeadStorage(
    String sourceUri,
    String leadId,
    String fileKey,
  ) async {
    final path = '/fake/lead_recordings/$leadId/$fileKey.m4a';
    imported['$leadId/$fileKey'] = path;
    return path;
  }

  @override
  Future<void> deleteLeadRecordings(String leadId) async {
    deletedLeadIds.add(leadId);
  }

  @override
  Future<void> openRecording(String uriOrPath) async {
    opened.add(uriOrPath);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FakePermissionsApi — TEST ONLY (never used in production)
// ─────────────────────────────────────────────────────────────────────────────

class FakePermissionsApi extends PermissionsApi {
  FakePermissionsApi({PermissionStatus? status})
      : status = status ??
            PermissionStatus(
              hasCallScreening: false,
              hasOverlay: false,
              hasCallLog: false,
              hasPhoneState: false,
              hasNotifications: false,
              hasBatteryOptimizationExempt: false,
              hasAudioAccess: false,
              hasExactAlarms: true,
            ),
        super(binaryMessenger: _noOpMessenger);

  /// Mutable snapshot — tests flip fields to simulate Android grants.
  PermissionStatus status;
  bool openAppSettingsCalled = false;

  /// When true, the next request* call grants the corresponding field.
  bool grantOnRequest = true;

  @override
  Future<PermissionStatus> checkPermissions() async => status;

  @override
  Future<bool> requestCallScreeningRole() async {
    if (grantOnRequest) status.hasCallScreening = true;
    return status.hasCallScreening;
  }

  @override
  Future<bool> requestOverlayPermission() async {
    if (grantOnRequest) status.hasOverlay = true;
    return status.hasOverlay;
  }

  @override
  Future<bool> requestCallLogPermission() async {
    if (grantOnRequest) status.hasCallLog = true;
    return status.hasCallLog;
  }

  @override
  Future<bool> requestPhoneStatePermission() async {
    if (grantOnRequest) status.hasPhoneState = true;
    return status.hasPhoneState;
  }

  @override
  Future<bool> requestNotificationsPermission() async {
    if (grantOnRequest) status.hasNotifications = true;
    return status.hasNotifications;
  }

  @override
  Future<bool> requestBatteryOptimizationExemption() async {
    if (grantOnRequest) status.hasBatteryOptimizationExempt = true;
    return status.hasBatteryOptimizationExempt;
  }

  @override
  Future<bool> requestAudioPermission() async {
    if (grantOnRequest) status.hasAudioAccess = true;
    return status.hasAudioAccess;
  }

  @override
  Future<bool> requestExactAlarmsPermission() async {
    if (grantOnRequest) status.hasExactAlarms = true;
    return status.hasExactAlarms;
  }

  @override
  Future<void> openAppSettings() async {
    openAppSettingsCalled = true;
  }
}

/// Deprecated alias — prefer [FakePermissionsApi].
typedef FakePermissionsApiClient = FakePermissionsApi;

// ─────────────────────────────────────────────────────────────────────────────
// FakeSettingsSyncApiClient
// ─────────────────────────────────────────────────────────────────────────────

class FakeSettingsSyncApiClient extends SettingsSyncApiClient {
  FakeSettingsSyncApiClient()
      : super(binaryMessenger: _noOpMessenger);

  OverlaySettings? lastSynced;

  @override
  Future<void> syncOverlaySettings(OverlaySettings settings) async {
    lastSynced = settings;
  }

  @override
  Future<OverlaySettings> getOverlaySettings() async {
    return lastSynced ??
        OverlaySettings(
            masterEnabled: true, showHistory: true, askUnknown: true);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FakeLookupIndexApiClient
// ─────────────────────────────────────────────────────────────────────────────

class FakeLookupIndexApiClient extends LookupIndexApiClient {
  FakeLookupIndexApiClient() : super(binaryMessenger: _noOpMessenger);

  final _store = <String, LookupEntry>{};

  @override
  Future<void> upsertEntry(LookupEntry entry) async {
    _store[entry.e164] = entry;
  }

  @override
  Future<void> removeEntry(String e164) async {
    _store.remove(e164);
  }

  @override
  Future<void> rebuildIndex(List<LookupEntry?> entries) async {
    _store.clear();
    for (final e in entries.whereType<LookupEntry>()) {
      _store[e.e164] = e;
    }
  }

  @override
  Future<LookupEntry?> lookupByE164(String e164) async => _store[e164];
}

// ─────────────────────────────────────────────────────────────────────────────
// _noOpMessenger — prevents platform channel errors in test environments
// ─────────────────────────────────────────────────────────────────────────────

class _NoOpBinaryMessenger extends BinaryMessenger {
  const _NoOpBinaryMessenger();

  @override
  Future<void> handlePlatformMessage(
      String channel, ByteData? data, PlatformMessageResponseCallback? callback) async {}

  @override
  Future<ByteData?> send(String channel, ByteData? message) async => null;

  @override
  void setMessageHandler(String channel, MessageHandler? handler) {}
}

const BinaryMessenger _noOpMessenger = _NoOpBinaryMessenger();
