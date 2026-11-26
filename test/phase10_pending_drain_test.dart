// ignore_for_file: lines_longer_than_80_chars
// Integration test: pending drain
//
// Verifies that PendingDrainService.drain() completes without error when
// the native queue is empty (count=0) and when events are present.
//
// PendingDrainService → CallEventsRepository.drainAndPersistPending()
// which calls PendingEventsApiClient under the hood.
//
// We inject a FakePendingEventsApiClient via the CallEventsRepository
// constructor override to control what events are returned.

import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/core/db/call_events_repository.dart';
import 'package:kiko/core/db/database.dart';
import 'package:kiko/core/db/leads_repository.dart';
import 'package:kiko/core/db/pending_drain_service.dart';
import 'package:kiko/core/pigeon/api_shims.dart';
import 'package:kiko/core/pigeon/pending_events.g.dart';
import 'package:kiko/core/utils/lookup_index_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Fake LookupIndexService — tracks upsert calls
// ─────────────────────────────────────────────────────────────────────────────

class _FakeLookupIndexService extends LookupIndexService {
  const _FakeLookupIndexService();

  static int upsertCount = 0;
  static List<String> upsertedLeadIds = [];

  static void reset() {
    upsertCount = 0;
    upsertedLeadIds.clear();
  }

  @override
  Future<void> upsertLead({
    required Lead lead,
    required List<LeadPhone> phones,
  }) async {
    upsertCount++;
    upsertedLeadIds.add(lead.id);
  }

  @override
  Future<void> removeLead(List<String> e164Numbers) async {}

  @override
  Future<void> rebuildIndex({
    required List<Lead> leads,
    required Map<String, List<LeadPhone>> phonesByLeadId,
  }) async {}
}

// ─────────────────────────────────────────────────────────────────────────────
// TestCallEventsRepository — allows injecting a fake Pigeon client
// ─────────────────────────────────────────────────────────────────────────────

class _TestCallEventsRepository extends CallEventsRepository {
  _TestCallEventsRepository(super.db, {required this.fakeClient});

  final FakePendingEventsApiClient fakeClient;

  @override
  Future<int> drainAndPersistPending() async {
    // Drive the same logic but using our fake client.
    final rawEvents = await fakeClient.drainPendingEvents();
    final events = rawEvents.whereType<PendingCallEvent>().toList();
    if (events.isEmpty) return 0;

    int persisted = 0;

    await db.transaction(() async {
      final affectedLeadIds = <String>{};
      for (final event in events) {
        final phoneRows = await db.customSelect(
          'SELECT lead_id FROM lead_phones WHERE e164 = ? LIMIT 1',
          variables: [drift.Variable.withString(event.e164)],
        ).get();

        if (phoneRows.isEmpty) continue;

        final leadId = phoneRows.first.read<String>('lead_id');
        final now = DateTime.now().millisecondsSinceEpoch;

        try {
          await db.into(db.callEvents).insert(
                CallEventsCompanion.insert(
                  leadId: leadId,
                  e164: event.e164,
                  callType: event.callType,
                  startedAt: event.startedAtMs,
                  durationSec: drift.Value(event.durationSec),
                  createdAt: now,
                ),
                mode: drift.InsertMode.insertOrIgnore,
              );
        } catch (_) {
          continue;
        }

        persisted++;
        affectedLeadIds.add(leadId);

        await (db.update(db.leads)..where((t) => t.id.equals(leadId))).write(
          LeadsCompanion(
            lastContactAt: drift.Value(event.startedAtMs),
            updatedAt: drift.Value(now),
          ),
        );

        if (event.statusCode != null && event.statusCode!.isNotEmpty) {
          await (db.update(db.leads)..where((t) => t.id.equals(leadId))).write(
            LeadsCompanion(
              status: drift.Value(event.statusCode!),
              updatedAt: drift.Value(now),
            ),
          );
        }
      }
      for (final leadId in affectedLeadIds) {
        await db.rebuildLeadFts(leadId);
      }
    });

    if (persisted > 0) {
      await fakeClient.clearPendingEvents();
    }

    return persisted;
  }

  // Expose _db for the transaction above.
  @override
  AppDatabase get db => super.db;
}

// ─────────────────────────────────────────────────────────────────────────────
// Tests
// ─────────────────────────────────────────────────────────────────────────────

AppDatabase _openTestDb() => AppDatabase(openInMemoryDatabase());

void main() {
  late AppDatabase db;
  late LeadsRepository leadsRepo;
  late PendingDrainService drainService;
  late FakePendingEventsApiClient fakeClient;
  late _TestCallEventsRepository callsRepo;

  setUp(() async {
    db = _openTestDb();
    leadsRepo = LeadsRepository(db);
    fakeClient = FakePendingEventsApiClient();
    callsRepo = _TestCallEventsRepository(db, fakeClient: fakeClient);
    _FakeLookupIndexService.reset();
    drainService = PendingDrainService(
      callEventsRepository: callsRepo,
      leadsRepository: leadsRepo,
      lookupIndexService: const _FakeLookupIndexService(),
      db: db,
    );
  });

  tearDown(() async => db.close());

  test('drain completes without error when queue is empty', () async {
    await drainService.drain();
    expect(_FakeLookupIndexService.upsertCount, 0);
  });

  test('drain persists a pending event and updates lookup index', () async {
    final lead = await leadsRepo.createLead(
      name: 'Selam Tesfaye',
      phones: [(e164: '+251911000001', label: null, isPrimary: true)],
    );

    final recentMs = DateTime.now().millisecondsSinceEpoch;
    fakeClient = FakePendingEventsApiClient(events: [
      PendingCallEvent(
        e164: '+251911000001',
        callType: 'INCOMING',
        startedAtMs: recentMs,
        durationSec: 120,
        isUnknown: false,
      ),
    ]);
    callsRepo = _TestCallEventsRepository(db, fakeClient: fakeClient);
    drainService = PendingDrainService(
      callEventsRepository: callsRepo,
      leadsRepository: leadsRepo,
      lookupIndexService: const _FakeLookupIndexService(),
      db: db,
    );

    await drainService.drain();

    final callEvents = await callsRepo.getCallsForLead(lead.id);
    expect(callEvents.length, 1);
    expect(callEvents.first.e164, '+251911000001');
    expect(callEvents.first.callType, 'INCOMING');
    expect(callEvents.first.durationSec, 120);

    final updated = await leadsRepo.getLeadById(lead.id);
    expect(updated!.lastContactAt, recentMs);
    expect(fakeClient.cleared, isTrue);
    expect(_FakeLookupIndexService.upsertCount, 1);
    expect(_FakeLookupIndexService.upsertedLeadIds, contains(lead.id));
  });

  test('drain skips events for unknown callers', () async {
    final recentMs = DateTime.now().millisecondsSinceEpoch;
    fakeClient = FakePendingEventsApiClient(events: [
      PendingCallEvent(
        e164: '+251999999999',
        callType: 'INCOMING',
        startedAtMs: recentMs,
        durationSec: 60,
        isUnknown: true,
      ),
    ]);
    callsRepo = _TestCallEventsRepository(db, fakeClient: fakeClient);
    drainService = PendingDrainService(
      callEventsRepository: callsRepo,
      leadsRepository: leadsRepo,
      lookupIndexService: const _FakeLookupIndexService(),
      db: db,
    );

    await drainService.drain();
    expect(_FakeLookupIndexService.upsertCount, 0);
  });

  test('drain applies status code from pending event', () async {
    final lead = await leadsRepo.createLead(
      name: 'Dawit Alemu',
      status: 'NEW',
      phones: [(e164: '+251911000002', label: null, isPrimary: true)],
    );

    final recentMs = DateTime.now().millisecondsSinceEpoch;
    fakeClient = FakePendingEventsApiClient(events: [
      PendingCallEvent(
        e164: '+251911000002',
        callType: 'OUTGOING',
        startedAtMs: recentMs,
        durationSec: 300,
        statusCode: 'CONTACTED',
        isUnknown: false,
      ),
    ]);
    callsRepo = _TestCallEventsRepository(db, fakeClient: fakeClient);
    drainService = PendingDrainService(
      callEventsRepository: callsRepo,
      leadsRepository: leadsRepo,
      lookupIndexService: const _FakeLookupIndexService(),
      db: db,
    );

    await drainService.drain();

    final updated = await leadsRepo.getLeadById(lead.id);
    expect(updated!.status, 'CONTACTED');
  });
}
