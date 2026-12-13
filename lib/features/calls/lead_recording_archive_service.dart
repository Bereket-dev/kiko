import 'dart:developer' as dev;

import '../../core/db/call_events_repository.dart';
import '../../core/db/database.dart';
import '../../core/pigeon/call_log_api.g.dart';
import '../../core/pigeon/recording_files_api.g.dart';
import 'recording_match_engine.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LeadRecordingArchiveService
// ─────────────────────────────────────────────────────────────────────────────
//
// Discovers OEM call recordings, copies matched files into app-private locked
// storage (`filesDir/lead_recordings/<leadId>/`), creates CallEvent rows when
// needed, and attaches the locked path on CallRecordings.
//
// Unregistered callers keep ephemeral OEM URIs for preview. Once a number
// becomes a lead, this service owns the durable copy.
// ─────────────────────────────────────────────────────────────────────────────

class LeadRecordingArchiveService {
  LeadRecordingArchiveService({
    required CallEventsRepository callEventsRepo,
    RecordingFilesApi? recordingFilesApi,
    CallLogApiClient? callLogApi,
  })  : _callEvents = callEventsRepo,
        _recordings = recordingFilesApi ?? RecordingFilesApiClient(),
        _callLog = callLogApi ?? CallLogApiClient();

  final CallEventsRepository _callEvents;
  final RecordingFilesApi _recordings;
  final CallLogApiClient _callLog;
  final _engine = const RecordingMatchEngine();

  /// After a lead is created (or phones change), import matched OEM recordings
  /// for [e164s] into locked lead storage and attach them to call events.
  Future<int> archiveForLead({
    required String leadId,
    required List<String> e164s,
    Duration lookback = const Duration(days: 30),
  }) async {
    final phones = e164s.where((p) => p.isNotEmpty).toSet();
    if (phones.isEmpty) return 0;

    try {
      final sinceMs =
          DateTime.now().subtract(lookback).millisecondsSinceEpoch;
      final raw = await _callLog.getRecentCalls(sinceMs, 200);
      final entries = raw
          .whereType<CallLogEntry>()
          .where((e) => phones.contains(e.e164))
          .toList();
      if (entries.isEmpty) return 0;

      final oldest = entries
          .map((e) => e.timestampMs)
          .reduce((a, b) => a < b ? a : b);
      final files = await _recordings.getRecordingsSince(
        oldest - const Duration(minutes: 5).inMilliseconds,
      );
      if (files.isEmpty) return 0;

      var imported = 0;
      for (final entry in entries) {
        final match = _engine.findBestMatchForCallLog(files, entry);
        // Archive auto + possible matches so lead history is usable after
        // registration; skip weak/no matches.
        if (match == null || !match.isPossibleMatch) continue;

        final ok = await _archiveMatch(
          leadId: leadId,
          e164: entry.e164,
          callType: entry.callType,
          startedAtMs: entry.timestampMs,
          durationSec: entry.durationSec,
          file: match.file,
        );
        if (ok) imported++;
      }

      dev.log(
        'archiveForLead($leadId): imported=$imported from ${entries.length} calls',
        name: 'LeadRecordingArchive',
      );
      return imported;
    } catch (e, st) {
      dev.log(
        'archiveForLead($leadId) failed: $e',
        name: 'LeadRecordingArchive',
        error: e,
        stackTrace: st,
      );
      return 0;
    }
  }

  /// Copy [file] into locked storage and attach it to the matching call event.
  Future<bool> archiveMatchedFile({
    required String leadId,
    required String e164,
    required String callType,
    required int startedAtMs,
    required int durationSec,
    required RecordingFile file,
  }) {
    return _archiveMatch(
      leadId: leadId,
      e164: e164,
      callType: callType,
      startedAtMs: startedAtMs,
      durationSec: durationSec,
      file: file,
    );
  }

  /// Import for an existing [CallEvent] (used by RecordingScanService).
  Future<CallRecording?> archiveForCallEvent({
    required CallEvent event,
    required RecordingFile file,
  }) async {
    final localPath = await _importLocked(event.leadId, event, file);
    if (localPath == null) return null;

    try {
      return await _callEvents.attachRecording(
        callEventId: event.id,
        uri: localPath,
        displayName: file.displayName,
        durationMs: file.durationMs,
        sizeBytes: file.sizeBytes,
      );
    } catch (e) {
      // Unique (call_event_id, uri) — treat as already attached.
      dev.log(
        'attachRecording skipped for event ${event.id}: $e',
        name: 'LeadRecordingArchive',
      );
      return null;
    }
  }

  Future<void> deleteLockedForLead(String leadId) async {
    try {
      await _recordings.deleteLeadRecordings(leadId);
    } catch (e) {
      dev.log('deleteLockedForLead($leadId): $e', name: 'LeadRecordingArchive');
    }
  }

  // ── Internals ─────────────────────────────────────────────────────────────

  Future<bool> _archiveMatch({
    required String leadId,
    required String e164,
    required String callType,
    required int startedAtMs,
    required int durationSec,
    required RecordingFile file,
  }) async {
    // Skip if this OEM file (or a prior locked copy) is already attached to
    // a call event for this lead at the same start time.
    final existing = await _callEvents.findByLeadAndStartedAt(
      leadId,
      startedAtMs,
    );
    if (existing != null) {
      final recordings =
          await _callEvents.getRecordingsForCall(existing.id);
      if (recordings.isNotEmpty &&
          recordings.any((r) => isLockedUri(r.uri))) {
        return false;
      }
    }

    final event = existing ??
        await _callEvents.createCallEvent(
          leadId: leadId,
          e164: e164,
          callType: _normalizeCallType(callType),
          startedAtMs: startedAtMs,
          durationSec: durationSec,
        );

    final attached = await archiveForCallEvent(event: event, file: file);
    return attached != null;
  }

  Future<String?> _importLocked(
    String leadId,
    CallEvent event,
    RecordingFile file,
  ) async {
    // Key only — extension is derived natively from the source URI/MIME.
    final key = '${event.startedAt}_${_shortHash(file.uri)}';
    try {
      return await _recordings.importRecordingToLeadStorage(
        file.uri,
        leadId,
        key,
      );
    } catch (e) {
      dev.log('import failed for ${file.uri}: $e', name: 'LeadRecordingArchive');
      return null;
    }
  }

  /// True when [uri] points at app-private locked lead storage.
  static bool isLockedUri(String uri) =>
      uri.startsWith('/') || uri.contains('lead_recordings');

  /// Prefer a locked copy when both OEM and app-private URIs exist.
  static CallRecording? preferLocked(List<CallRecording> recordings) {
    if (recordings.isEmpty) return null;
    for (final r in recordings) {
      if (isLockedUri(r.uri)) return r;
    }
    return recordings.first;
  }

  String _normalizeCallType(String raw) {
    final upper = raw.toUpperCase();
    if (upper == 'INCOMING' || upper == 'OUTGOING' || upper == 'MISSED') {
      return upper;
    }
    return 'OUTGOING';
  }

  String _shortHash(String input) {
    // Stable short key from URI without pulling in crypto deps.
    var hash = 0;
    for (final code in input.codeUnits) {
      hash = 0x1fffffff & (hash + code);
      hash = 0x1fffffff & (hash + ((0x0007ffff & hash) << 10));
      hash ^= hash >> 6;
    }
    hash = 0x1fffffff & (hash + ((0x03ffffff & hash) << 3));
    hash ^= hash >> 11;
    return (hash & 0xfffff).toRadixString(16).padLeft(5, '0');
  }
}
