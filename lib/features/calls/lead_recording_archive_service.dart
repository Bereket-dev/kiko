import 'dart:developer' as dev;

import '../../core/db/call_events_repository.dart';
import '../../core/db/database.dart';
import '../../core/pigeon/call_log_api.g.dart';
import '../../core/pigeon/recording_files_api.g.dart';
import '../parser/phone_match.dart';
import 'pending_recording_attaches.dart';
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
    Set<String> excludeUris = const {},
  }) async {
    final phones = e164s.where((p) => p.isNotEmpty).toSet();
    if (phones.isEmpty) return 0;

    try {
      final sinceMs =
          DateTime.now().subtract(lookback).millisecondsSinceEpoch;
      final raw = await _callLog.getRecentCalls(sinceMs, 200);
      final entries = raw.whereType<CallLogEntry>().where((e) {
        if (e.e164.isEmpty) return false;
        if (phones.contains(e.e164)) return true;
        return phones.any((p) => PhoneMatch.sameSubscriber(p, e.e164));
      }).toList();
      if (entries.isEmpty) return 0;

      final oldest = entries
          .map((e) => e.timestampMs)
          .reduce((a, b) => a < b ? a : b);
      final files = await _recordings.getRecordingsSince(
        oldest - const Duration(minutes: 5).inMilliseconds,
      );
      if (files.isEmpty) return 0;

      var imported = 0;
      final usedUris = {...excludeUris};
      // Prefer newest calls first (same ordering as rematch after manual attach).
      final ordered = [...entries]
        ..sort((a, b) => b.timestampMs.compareTo(a.timestampMs));
      for (final entry in ordered) {
        // Skip calls that already have a locked recording (e.g. pending binds).
        final existing = await _callEvents.findByLeadAndStartedAt(
          leadId,
          entry.timestampMs,
        );
        if (existing != null) {
          final attached =
              await _callEvents.getRecordingsForCall(existing.id);
          if (attached.any((r) => isLockedUri(r.uri))) continue;
        }

        // Match unregistered preview threshold (0.50) so files the user
        // already saw get copied when the number becomes a lead.
        final match = _engine.findBestMatchForCallLog(
          files,
          entry,
          minScore: 0.50,
          excludeUris: usedUris,
        );
        if (match == null) continue;

        final ok = await _archiveMatch(
          leadId: leadId,
          e164: entry.e164,
          callType: entry.callType,
          startedAtMs: entry.timestampMs,
          durationSec: entry.durationSec,
          file: match.file,
        );
        if (ok) {
          imported++;
          usedUris.add(match.file.uri);
        }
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

  /// Archive manually / preview-bound OEM files from the unregistered screen.
  /// Returns OEM URIs that should stay excluded from later auto-match.
  Future<Set<String>> archivePendingAttaches({
    required String leadId,
    required String e164,
    required List<PendingRecordingAttach> attaches,
  }) async {
    final used = <String>{};
    for (final a in attaches) {
      await archiveMatchedFile(
        leadId: leadId,
        e164: e164,
        callType: a.callType,
        startedAtMs: a.startedAtMs,
        durationSec: a.durationSec,
        file: a.file,
        isManuallyAttached: a.isManuallyAttached,
      );
      // Always reserve the bound URI so rematch cannot steal it,
      // even when this call already had a locked copy.
      used.add(a.file.uri);
    }
    return used;
  }

  /// Copy [file] into locked storage and attach it to the matching call event.
  Future<bool> archiveMatchedFile({
    required String leadId,
    required String e164,
    required String callType,
    required int startedAtMs,
    required int durationSec,
    required RecordingFile file,
    bool isManuallyAttached = false,
  }) {
    return _archiveMatch(
      leadId: leadId,
      e164: e164,
      callType: callType,
      startedAtMs: startedAtMs,
      durationSec: durationSec,
      file: file,
      isManuallyAttached: isManuallyAttached,
    );
  }

  /// Attach [file] to one call, then auto-match remaining unmatched calls for
  /// the same phone (skipping already-used file URIs). Returns the full
  /// timestamp → file map including the manual pick and rematches.
  Future<Map<int, RecordingFile>> attachAndRematch({
    required List<CallLogEntry> phoneCalls,
    required int targetStartedAtMs,
    required RecordingFile selected,
    required List<RecordingFile> allFiles,
    required Map<int, RecordingFile> alreadyMatched,
    String? leadId,
    double minScore = 0.50,
  }) async {
    final result = Map<int, RecordingFile>.from(alreadyMatched);
    result[targetStartedAtMs] = selected;

    CallLogEntry? target;
    for (final e in phoneCalls) {
      if (e.timestampMs == targetStartedAtMs) {
        target = e;
        break;
      }
    }
    if (leadId != null && target != null) {
      await archiveMatchedFile(
        leadId: leadId,
        e164: target.e164,
        callType: target.callType,
        startedAtMs: target.timestampMs,
        durationSec: target.durationSec,
        file: selected,
        isManuallyAttached: true,
      );
    }

    final unmatched = phoneCalls
        .where((e) => !result.containsKey(e.timestampMs))
        .toList();
    if (unmatched.isEmpty || allFiles.isEmpty) return result;

    final usedUris = result.values.map((f) => f.uri).toSet();
    final rematched = _engine.matchRemainingCalls(
      entries: unmatched,
      files: allFiles,
      usedUris: usedUris,
      minScore: minScore,
    );

    for (final entry in unmatched) {
      final file = rematched[entry.timestampMs];
      if (file == null) continue;
      result[entry.timestampMs] = file;
      if (leadId != null) {
        await archiveMatchedFile(
          leadId: leadId,
          e164: entry.e164,
          callType: entry.callType,
          startedAtMs: entry.timestampMs,
          durationSec: entry.durationSec,
          file: file,
        );
      }
    }
    return result;
  }

  /// Import for an existing [CallEvent] (used by RecordingScanService).
  Future<CallRecording?> archiveForCallEvent({
    required CallEvent event,
    required RecordingFile file,
    bool isManuallyAttached = false,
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
        isManuallyAttached: isManuallyAttached,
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
    bool isManuallyAttached = false,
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

    final attached = await archiveForCallEvent(
      event: event,
      file: file,
      isManuallyAttached: isManuallyAttached,
    );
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
