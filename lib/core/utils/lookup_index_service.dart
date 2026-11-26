import '../db/database.dart';
import '../pigeon/lookup_index.g.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LookupIndexService
// ─────────────────────────────────────────────────────────────────────────────
//
// Dart-side wrapper around the Pigeon LookupIndexApiClient.
// After every lead save/update/delete, Dart must upsert/remove the native
// encrypted lookup store so the Kotlin CallScreeningService can find it.
// ─────────────────────────────────────────────────────────────────────────────

class LookupIndexService {
  const LookupIndexService();

  LookupIndexApiClient get _client => LookupIndexApiClient();

  /// Upsert a single lead's E.164 numbers into the native lookup index.
  Future<void> upsertLead({
    required Lead lead,
    required List<LeadPhone> phones,
  }) async {
    final client = _client;
    for (final phone in phones) {
      await client.upsertEntry(
        LookupEntry(
          e164:       phone.e164,
          name:       lead.name,
          statusCode: lead.status,
          lastNote:   lead.notes?.substring(
                  0, lead.notes!.length.clamp(0, 80)),
          lastCallAt: lead.lastContactAt,
        ),
      );
    }
  }

  /// Remove all phone entries for a lead from the native lookup index.
  Future<void> removeLead(List<String> e164Numbers) async {
    final client = _client;
    for (final e164 in e164Numbers) {
      await client.removeEntry(e164);
    }
  }

  /// Full rebuild of the native index (after import/restore).
  Future<void> rebuildIndex({
    required List<Lead> leads,
    required Map<String, List<LeadPhone>> phonesByLeadId,
  }) async {
    final entries = <LookupEntry>[];
    for (final lead in leads) {
      final phones = phonesByLeadId[lead.id] ?? [];
      for (final phone in phones) {
        entries.add(LookupEntry(
          e164:       phone.e164,
          name:       lead.name,
          statusCode: lead.status,
          lastNote:   lead.notes?.substring(
                  0, lead.notes!.length.clamp(0, 80)),
          lastCallAt: lead.lastContactAt,
        ));
      }
    }
    await _client.rebuildIndex(entries);
  }
}
