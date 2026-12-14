import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../db/database.dart';
import '../pigeon/pending_events.g.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CallEventsRepository
// ─────────────────────────────────────────────────────────────────────────────

class CallEventsRepository {
  CallEventsRepository(this._db);

  final AppDatabase _db;

  /// Protected accessor for subclasses (e.g. test fakes).
  @protected
  AppDatabase get db => _db;

  // ── Create ────────────────────────────────────────────────────────────────

  Future<CallEvent> createCallEvent({
    required String leadId,
    required String e164,
    required String callType, // INCOMING | OUTGOING | MISSED
    required int startedAtMs,
    int durationSec = 0,
    String? notes,
  }) async {
    return _db.transaction(() async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final rowId = await _db.into(_db.callEvents).insert(
            CallEventsCompanion.insert(
              leadId: leadId,
              e164: e164,
              callType: callType,
              startedAt: startedAtMs,
              durationSec: Value(durationSec),
              notes: Value(notes),
              createdAt: now,
            ),
          );
      await _db.rebuildLeadFts(leadId);
      return (_db.select(_db.callEvents)
            ..where((t) => t.id.equals(rowId)))
          .getSingle();
    });
  }

  // ── Batch insert (drain pending events) ──────────────────────────────────

  Future<List<CallEvent>> insertBatch(
      List<CallEventsCompanion> companions) async {
    final inserted = <CallEvent>[];
    await _db.transaction(() async {
      final affectedLeadIds = <String>{};
      for (final c in companions) {
        final id = await _db.into(_db.callEvents).insert(c);
        final row = await (_db.select(_db.callEvents)
              ..where((t) => t.id.equals(id)))
            .getSingle();
        inserted.add(row);
        affectedLeadIds.add(row.leadId);
      }
      for (final leadId in affectedLeadIds) {
        await _db.rebuildLeadFts(leadId);
      }
    });
    return inserted;
  }

  // ── Read ──────────────────────────────────────────────────────────────────

  Stream<List<CallEvent>> watchCallsForLead(String leadId) {
    return (_db.select(_db.callEvents)
          ..where((t) => t.leadId.equals(leadId))
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
        .watch();
  }

  /// Emits the [limit] most-recent call events any time the table changes.
  ///
  /// Used by RecentCallsScreen to react automatically when a drain persists
  /// new events — eliminates the manual refresh button.
  Stream<List<CallEvent>> watchRecentCallEvents({int limit = 200}) {
    return (_db.select(_db.callEvents)
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
          ..limit(limit))
        .watch();
  }

  Future<List<CallEvent>> getCallsForLead(String leadId) {
    return (_db.select(_db.callEvents)
          ..where((t) => t.leadId.equals(leadId))
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
        .get();
  }

  Future<CallEvent?> getLatestCallForLead(String leadId) {
    return (_db.select(_db.callEvents)
          ..where((t) => t.leadId.equals(leadId))
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
          ..limit(1))
        .getSingleOrNull();
  }

  /// Get a single call event by its integer primary key.
  Future<CallEvent?> getCallEventById(int id) {
    return (_db.select(_db.callEvents)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  /// Find a call event for [leadId] that started at exactly [startedAtMs].
  Future<CallEvent?> findByLeadAndStartedAt(String leadId, int startedAtMs) {
    return (_db.select(_db.callEvents)
          ..where(
            (t) => t.leadId.equals(leadId) & t.startedAt.equals(startedAtMs),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  /// Batch lookup keyed as `leadId|startedAtMs` → [CallEvent].
  ///
  /// One query instead of N× [findByLeadAndStartedAt] on Recent Calls / detail.
  Future<Map<String, CallEvent>> findByLeadAndStartedAts(
    Iterable<({String leadId, int startedAtMs})> keys,
  ) async {
    final list = keys.toList();
    if (list.isEmpty) return {};

    final leadIds = list.map((k) => k.leadId).toSet().toList();
    final startedAts = list.map((k) => k.startedAtMs).toSet().toList();
    final wanted = {
      for (final k in list) '${k.leadId}|${k.startedAtMs}',
    };

    final rows = await (_db.select(_db.callEvents)
          ..where(
            (t) => t.leadId.isIn(leadIds) & t.startedAt.isIn(startedAts),
          ))
        .get();

    final out = <String, CallEvent>{};
    for (final row in rows) {
      final key = '${row.leadId}|${row.startedAt}';
      if (wanted.contains(key)) out[key] = row;
    }
    return out;
  }

  /// Returns call events since [sinceMs] that have no attached recording.
  Future<List<CallEvent>> getCallEventsWithNoRecordingSince(
      int sinceMs) async {
    final rows = await _db.customSelect(
      'SELECT ce.* FROM call_events ce '
      'LEFT JOIN call_recordings cr ON cr.call_event_id = ce.id '
      'WHERE ce.started_at >= ? AND cr.id IS NULL '
      'ORDER BY ce.started_at DESC',
      variables: [Variable.withInt(sinceMs)],
    ).get();

    return rows.map((r) => CallEvent(
          id: r.read<int>('id'),
          leadId: r.read<String>('lead_id'),
          e164: r.read<String>('e164'),
          callType: r.read<String>('call_type'),
          startedAt: r.read<int>('started_at'),
          durationSec: r.read<int>('duration_sec'),
          notes: r.readNullable<String>('notes'),
          createdAt: r.read<int>('created_at'),
        )).toList();
  }

  // ── Update ────────────────────────────────────────────────────────────────

  Future<void> updateNotes(int callEventId, String notes) async {
    await _db.transaction(() async {
      final call = await getCallEventById(callEventId);
      await (_db.update(_db.callEvents)
            ..where((t) => t.id.equals(callEventId)))
          .write(CallEventsCompanion(notes: Value(notes)));
      if (call != null) {
        await _db.rebuildLeadFts(call.leadId);
      }
    });
  }

  // ── Delete ────────────────────────────────────────────────────────────────

  Future<void> deleteCallEvent(int callEventId) async {
    await _db.transaction(() async {
      final call = await getCallEventById(callEventId);
      await (_db.delete(_db.callEvents)
            ..where((t) => t.id.equals(callEventId)))
          .go();
      if (call != null) {
        await _db.rebuildLeadFts(call.leadId);
      }
    });
  }

  // ── Recordings ────────────────────────────────────────────────────────────

  Future<CallRecording> attachRecording({
    required int callEventId,
    required String uri,
    required String displayName,
    int durationMs = 0,
    int sizeBytes = 0,
    bool isManuallyAttached = false,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final rowId = await _db.into(_db.callRecordings).insert(
          CallRecordingsCompanion.insert(
            callEventId: callEventId,
            uri: uri,
            displayName: displayName,
            durationMs: Value(durationMs),
            sizeBytes: Value(sizeBytes),
            isManuallyAttached: Value(isManuallyAttached),
            createdAt: now,
          ),
        );
    return (_db.select(_db.callRecordings)
          ..where((t) => t.id.equals(rowId)))
        .getSingle();
  }

  Future<List<CallRecording>> getRecordingsForCall(int callEventId) {
    return (_db.select(_db.callRecordings)
          ..where((t) => t.callEventId.equals(callEventId)))
        .get();
  }

  /// Batch recordings for many call events — one query, grouped by event id.
  Future<Map<int, List<CallRecording>>> getRecordingsForCalls(
    Iterable<int> callEventIds,
  ) async {
    final ids = callEventIds.toSet().toList();
    if (ids.isEmpty) return {};

    final rows = await (_db.select(_db.callRecordings)
          ..where((t) => t.callEventId.isIn(ids)))
        .get();

    final out = <int, List<CallRecording>>{};
    for (final row in rows) {
      out.putIfAbsent(row.callEventId, () => []).add(row);
    }
    return out;
  }

  Future<void> removeRecording(int recordingId) async {
    await (_db.delete(_db.callRecordings)
          ..where((t) => t.id.equals(recordingId)))
        .go();
  }

  // ── Drain pending events from native layer ────────────────────────────────

  /// Drains the native pending-events queue into the Drift DB in one
  /// transaction.
  ///
  /// 1. Calls [PendingEventsApiClient.drainPendingEvents()] via the real
  ///    Pigeon channel to the Kotlin PendingEventQueue.
  /// 2. For each event: look up leadId by e164; if found, inserts a
  ///    [CallEvent] row, updates [Lead.lastContactAt], and optionally updates
  ///    [Lead.status] when [PendingCallEvent.statusCode] is set.
  /// 3. Calls [PendingEventsApiClient.clearPendingEvents()] only after
  ///    the transaction commits successfully.
  /// 4. Returns the count of events actually persisted.
  ///
  /// Idempotent: duplicates are silently skipped via the unique constraint on
  /// (leadId, startedAt) — any [SqlException] for a duplicate row is caught and
  /// the loop continues.
  Future<int> drainAndPersistPending() async {
    final client = PendingEventsApiClient();
    final rawEvents = await client.drainPendingEvents();
    final events = rawEvents.whereType<PendingCallEvent>().toList();
    if (events.isEmpty) return 0;

    int persisted = 0;

    await _db.transaction(() async {
      final affectedLeadIds = <String>{};
      for (final event in events) {
        // 1. Look up the lead that owns this phone number.
        final phoneRows = await _db.customSelect(
          'SELECT lead_id FROM lead_phones WHERE e164 = ? LIMIT 1',
          variables: [Variable.withString(event.e164)],
        ).get();

        if (phoneRows.isEmpty) {
          // Unknown caller — no matching lead; skip.
          continue;
        }

        final leadId = phoneRows.first.read<String>('lead_id');
        final now = DateTime.now().millisecondsSinceEpoch;

        // 2. Insert the call event; skip on unique-constraint violation.
        try {
          await _db.into(_db.callEvents).insert(
                CallEventsCompanion.insert(
                  leadId: leadId,
                  e164: event.e164,
                  callType: event.callType,
                  startedAt: event.startedAtMs,
                  durationSec: Value(event.durationSec),
                  createdAt: now,
                ),
                mode: InsertMode.insertOrIgnore,
              );
        } catch (_) {
          // Unique constraint violation or other insert error — skip this row.
          continue;
        }

        persisted++;
        affectedLeadIds.add(leadId);

        // 3. Update lastContactAt on the lead.
        await (_db.update(_db.leads)
              ..where((t) => t.id.equals(leadId)))
            .write(
          LeadsCompanion(
            lastContactAt: Value(event.startedAtMs),
            updatedAt: Value(now),
          ),
        );

        // 4. If the event carries a status code, update the lead status too.
        if (event.statusCode != null && event.statusCode!.isNotEmpty) {
          await (_db.update(_db.leads)
                ..where((t) => t.id.equals(leadId)))
              .write(
            LeadsCompanion(
              status: Value(event.statusCode!),
              updatedAt: Value(now),
            ),
          );
        }
      }

      for (final leadId in affectedLeadIds) {
        await _db.rebuildLeadFts(leadId);
      }
    });

    // 5. Clear the native queue only after a successful commit.
    if (persisted > 0) {
      await client.clearPendingEvents();
    }

    return persisted;
  }
}
