import 'dart:io';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../features/parser/phone_match.dart';
import '../../features/search/lead_filter.dart';
import '../db/database.dart';
import '../pigeon/recording_files_api.g.dart';
import '../utils/lookup_index_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LeadListExtras — primary phone + first image path for a lead list row
//
// Loaded in a single two-query batch (one for phones, one for images) so the
// list screen never fires N per-row database calls.
// ─────────────────────────────────────────────────────────────────────────────

class LeadListExtras {
  const LeadListExtras({
    this.primaryPhone,
    this.extraPhoneCount = 0,
    this.firstImagePath,
  });

  /// E.164 of the primary (or first) phone, null when the lead has no phones.
  final String? primaryPhone;

  /// Number of additional phones beyond the primary.
  final int extraPhoneCount;

  /// Filesystem path of the first image (position 0), null when no images.
  final String? firstImagePath;

  static const LeadListExtras empty = LeadListExtras();
}

// ─────────────────────────────────────────────────────────────────────────────
// MergeSnapshot — captures lead state before a merge for undo
// ─────────────────────────────────────────────────────────────────────────────

class MergeSnapshot {
  const MergeSnapshot({
    required this.leadId,
    required this.name,
    required this.businessType,
    required this.status,
    required this.notes,
    required this.phones,
    required this.sections,
  });

  final String leadId;
  final String name;
  final String? businessType;
  final String status;
  final String? notes;
  final List<({String e164, String? label, bool isPrimary})> phones;
  final List<({String title, String body})> sections;
}

// ─────────────────────────────────────────────────────────────────────────────
// LeadsRepository
// ─────────────────────────────────────────────────────────────────────────────
//
// All mutations that affect search fields rebuild the FTS5 row in the SAME
// transaction (spec requirement, Phase 1).
// ─────────────────────────────────────────────────────────────────────────────

/// Sanitizes user input before it reaches the SQLite FTS5 MATCH query.
///
/// Strips FTS5 syntax punctuation, normalizes whitespace, preserves valid
/// boolean operators (AND, OR) between terms, wraps search terms in prefix
/// quotes (`"term"*`), and returns `null` if no valid search tokens remain.
String? sanitizeFtsQuery(String query) {
  final trimmed = query.trim();
  if (trimmed.isEmpty) return null;

  // Replace FTS5 syntax special characters and punctuation with spaces.
  // We keep letters, numbers, and non-ASCII unicode characters (e.g. Amharic).
  final cleaned = trimmed.replaceAll(
    RegExp(r'["*^:()\-+~\[\]{}\\/=<>;?,.!@#$%&_]'),
    ' ',
  );

  final rawTokens = cleaned
      .split(RegExp(r'\s+'))
      .map((t) => t.trim())
      .where((t) => t.isNotEmpty)
      .toList();

  if (rawTokens.isEmpty) return null;

  final parts = <String>[];
  for (var i = 0; i < rawTokens.length; i++) {
    final token = rawTokens[i];
    final upper = token.toUpperCase();

    // If NEAR appears between terms (e.g. "Abebe NEAR Bikila"), omit it so
    // FTS5 treats it as an implicit proximity-ranked AND query on the surrounding terms.
    if (upper == 'NEAR' && i > 0 && i < rawTokens.length - 1) {
      continue;
    }

    // Check if token is a boolean operator AND / OR between terms
    if ((upper == 'OR' || upper == 'AND') &&
        i > 0 &&
        i < rawTokens.length - 1 &&
        parts.isNotEmpty &&
        parts.last != 'OR' &&
        parts.last != 'AND') {
      parts.add(upper);
    } else {
      final safeToken = token.replaceAll('"', '""');
      parts.add('"$safeToken"*');
    }
  }

  if (parts.isEmpty) return null;
  return parts.join(' ');
}

class LeadsRepository {
  LeadsRepository(this._db);

  final AppDatabase _db;
  final _uuid = const Uuid();

  // ── Create ────────────────────────────────────────────────────────────────

  Future<Lead> createLead({
    required String name,
    String? businessType,
    String status = 'NEW',
    String source = 'MANUAL',
    String? notes,
    List<({String e164, String? label, bool isPrimary})> phones = const [],
    List<({String title, String body})> sections = const [],
  }) async {
    final id = _uuid.v4();
    final now = DateTime.now().millisecondsSinceEpoch;

    return _db.transaction(() async {
      await _db.into(_db.leads).insert(
            LeadsCompanion.insert(
              id: id,
              name: name,
              businessType: Value(businessType),
              status: Value(status),
              source: Value(source),
              notes: Value(notes),
              createdAt: now,
              updatedAt: now,
            ),
          );

      for (final (index, phone) in phones.indexed) {
        await _db.into(_db.leadPhones).insert(
              LeadPhonesCompanion.insert(
                leadId: id,
                e164: phone.e164,
                label: Value(phone.label),
                isPrimary: Value(index == 0 || phone.isPrimary),
              ),
            );
      }

      for (final (index, section) in sections.indexed) {
        await _db.into(_db.leadSections).insert(
              LeadSectionsCompanion.insert(
                leadId: id,
                title: section.title,
                body: section.body,
                position: Value(index),
              ),
            );
      }

      await _rebuildFts(id);
      return (await (_db.select(_db.leads)..where((t) => t.id.equals(id)))
          .getSingle());
    });
  }

  // ── Read ──────────────────────────────────────────────────────────────────

  Future<Lead?> getLeadById(String id) {
    return (_db.select(_db.leads)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Stream<List<Lead>> watchAllLeads({bool includeArchived = false}) {
    return (_db.select(_db.leads)
          ..where((t) => includeArchived
              ? const Constant(true)
              : t.archived.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .watch();
  }

  Future<List<LeadPhone>> getPhonesForLead(String leadId) {
    return (_db.select(_db.leadPhones)
          ..where((t) => t.leadId.equals(leadId)))
        .get();
  }

  Future<List<LeadSection>> getSectionsForLead(String leadId) {
    return (_db.select(_db.leadSections)
          ..where((t) => t.leadId.equals(leadId))
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .get();
  }

  Future<List<LeadImage>> getImagesForLead(String leadId) {
    return (_db.select(_db.leadImages)
          ..where((t) => t.leadId.equals(leadId))
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .get();
  }

  /// Fetches primary phone + first image path for every id in [leadIds] using
  /// two flat queries (not N per-row queries).
  ///
  /// Returns a map from lead id → [LeadListExtras]. Leads with no phones or
  /// images still appear with [LeadListExtras.empty]-equivalent data so callers
  /// can use a simple `map[id] ?? LeadListExtras.empty` pattern.
  Future<Map<String, LeadListExtras>> getLeadListExtras(
    List<String> leadIds,
  ) async {
    if (leadIds.isEmpty) return {};

    final placeholders = List.filled(leadIds.length, '?').join(', ');
    final idVars = [for (final id in leadIds) Variable.withString(id)];

    // ── 1. All phones for the batch ────────────────────────────────────────
    final phoneRows = await _db.customSelect(
      'SELECT lead_id, e164, is_primary FROM lead_phones '
      'WHERE lead_id IN ($placeholders)',
      variables: idVars,
    ).get();

    // Group by lead_id: pick primary (or first) and count extras.
    final phonesByLead = <String, List<({String e164, bool isPrimary})>>{};
    for (final row in phoneRows) {
      final leadId = row.read<String>('lead_id');
      phonesByLead.putIfAbsent(leadId, () => []).add((
        e164: row.read<String>('e164'),
        isPrimary: row.read<bool>('is_primary'),
      ));
    }

    // ── 2. First image (position = min) for each lead in batch ────────────
    // Using GROUP BY + MIN(position) to stay in a single query.
    final imageRows = await _db.customSelect(
      'SELECT lead_id, file_path FROM lead_images '
      'WHERE lead_id IN ($placeholders) '
      'AND position = (SELECT MIN(position) FROM lead_images li2 '
      '               WHERE li2.lead_id = lead_images.lead_id)',
      variables: idVars,
    ).get();

    final imageByLead = <String, String>{
      for (final row in imageRows)
        row.read<String>('lead_id'): row.read<String>('file_path'),
    };

    // ── 3. Assemble result map ─────────────────────────────────────────────
    final result = <String, LeadListExtras>{};
    for (final id in leadIds) {
      final phones = phonesByLead[id] ?? [];
      String? primary;
      int extras = 0;

      if (phones.isNotEmpty) {
        final p = phones.firstWhere(
          (p) => p.isPrimary,
          orElse: () => phones.first,
        );
        primary = p.e164;
        extras = phones.length - 1;
      }

      result[id] = LeadListExtras(
        primaryPhone: primary,
        extraPhoneCount: extras,
        firstImagePath: imageByLead[id],
      );
    }
    return result;
  }

  // ── Update ────────────────────────────────────────────────────────────────

  Future<Lead> updateLead(
    String id, {
    Value<String> name = const Value.absent(),
    Value<String?> businessType = const Value.absent(),
    Value<String> status = const Value.absent(),
    Value<String?> notes = const Value.absent(),
    Value<bool> archived = const Value.absent(),
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    return _db.transaction(() async {
      await (_db.update(_db.leads)..where((t) => t.id.equals(id))).write(
        LeadsCompanion(
          name: name,
          businessType: businessType,
          status: status,
          notes: notes,
          archived: archived,
          updatedAt: Value(now),
        ),
      );

      await _rebuildFts(id);

      return (await (_db.select(_db.leads)..where((t) => t.id.equals(id)))
          .getSingle());
    });
  }

  Future<void> updateLastContactAt(String leadId, int timestampMs) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (_db.update(_db.leads)..where((t) => t.id.equals(leadId))).write(
      LeadsCompanion(
        lastContactAt: Value(timestampMs),
        updatedAt: Value(now),
      ),
    );
  }

  /// Convenience method used by the native-event handler to update a lead's
  /// status after a post-call dialog result arrives from Kotlin.
  Future<void> updateStatus(String leadId, String statusCode) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (_db.update(_db.leads)..where((t) => t.id.equals(leadId))).write(
      LeadsCompanion(
        status: Value(statusCode),
        updatedAt: Value(now),
      ),
    );
    await _rebuildFts(leadId);
  }

  // ── Phone mutations ───────────────────────────────────────────────────────

  Future<void> upsertPhone(
    String leadId,
    String e164, {
    String? label,
    bool isPrimary = false,
  }) async {
    await _db.transaction(() async {
      await _db.into(_db.leadPhones).insertOnConflictUpdate(
            LeadPhonesCompanion.insert(
              leadId: leadId,
              e164: e164,
              label: Value(label),
              isPrimary: Value(isPrimary),
            ),
          );
      await _rebuildFts(leadId);
    });
  }

  Future<void> removePhone(String leadId, String e164) async {
    await _db.transaction(() async {
      await (_db.delete(_db.leadPhones)
            ..where((t) => t.leadId.equals(leadId) & t.e164.equals(e164)))
          .go();
      await _rebuildFts(leadId);
    });
  }

  // ── Image mutations ───────────────────────────────────────────────────────

  /// Max 3 images enforced here. Throws [StateError] if limit reached.
  Future<LeadImage> addImage(String leadId, String filePath) async {
    return _db.transaction(() async {
      final count = await (_db.selectOnly(_db.leadImages)
            ..where(_db.leadImages.leadId.equals(leadId))
            ..addColumns([_db.leadImages.id.count()]))
          .map((row) => row.read(_db.leadImages.id.count())!)
          .getSingle();

      if (count >= 3) {
        throw StateError('A lead may have at most 3 images.');
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      final rowId = await _db.into(_db.leadImages).insert(
            LeadImagesCompanion.insert(
              leadId: leadId,
              filePath: filePath,
              position: Value(count),
              createdAt: now,
            ),
          );

      return (_db.select(_db.leadImages)
            ..where((t) => t.id.equals(rowId)))
          .getSingle();
    });
  }

  Future<void> removeImage(int imageId) async {
    await (_db.delete(_db.leadImages)
          ..where((t) => t.id.equals(imageId)))
        .go();
  }

  // ── Delete ────────────────────────────────────────────────────────────────

  Future<void> deleteLead(
    String id, {
    LookupIndexService? lookupIndexService,
  }) async {
    // 1. Collect image file paths and phones before cascade deletion
    final images = await getImagesForLead(id);
    final phones = await getPhonesForLead(id);

    // 2. Perform DB deletion and FTS removal in transaction
    await _db.transaction(() async {
      await _db.removeFtsRow(id);
      await (_db.delete(_db.leads)..where((t) => t.id.equals(id))).go();
    });

    // 3. Delete stored image files
    for (final img in images) {
      final file = File(img.filePath);
      if (file.existsSync()) {
        try {
          file.deleteSync();
        } catch (_) {}
      }
    }

    // 4. Delete app-private locked call recordings for this lead
    try {
      await RecordingFilesApiClient().deleteLeadRecordings(id);
    } catch (_) {}

    // 5. Remove entries from native lookup index
    if (lookupIndexService != null && phones.isNotEmpty) {
      await lookupIndexService.removeLead(phones.map((p) => p.e164).toList());
    }
  }

  // ── Business types autocomplete ───────────────────────────────────────────

  Future<List<String>> getDistinctBusinessTypes() async {
    final rows = await _db.customSelect(
      'SELECT DISTINCT TRIM(business_type) AS bt FROM leads '
      'WHERE business_type IS NOT NULL AND TRIM(business_type) != \'\' '
      'ORDER BY bt COLLATE NOCASE',
    ).get();
    return rows.map((r) => r.read<String>('bt')).toList();
  }

  // ── Full sections/phones replace (used by Add/Edit save) ─────────────────

  Future<void> replaceAllPhones(
    String leadId,
    List<({String e164, String? label, bool isPrimary})> phones,
  ) async {
    await _db.transaction(() async {
      await (_db.delete(_db.leadPhones)
            ..where((t) => t.leadId.equals(leadId)))
          .go();
      for (final (i, ph) in phones.indexed) {
        await _db.into(_db.leadPhones).insert(
              LeadPhonesCompanion.insert(
                leadId: leadId,
                e164: ph.e164,
                label: Value(ph.label),
                isPrimary: Value(i == 0 || ph.isPrimary),
              ),
            );
      }
      await _rebuildFts(leadId);
    });
  }

  Future<void> replaceAllSections(
    String leadId,
    List<({String title, String body})> sections,
  ) async {
    await _db.transaction(() async {
      await (_db.delete(_db.leadSections)
            ..where((t) => t.leadId.equals(leadId)))
          .go();
      for (final (i, s) in sections.indexed) {
        await _db.into(_db.leadSections).insert(
              LeadSectionsCompanion.insert(
                leadId: leadId,
                title: s.title,
                body: s.body,
                position: Value(i),
              ),
            );
      }
      await _rebuildFts(leadId);
    });
  }

  // ── Duplicate detection ───────────────────────────────────────────────────

  /// Returns all leads whose stored e164 phones conflict with any phone in
  /// [e164s], excluding [excludeLeadId] (the lead currently being edited).
  ///
  /// Matches exact E.164 strings first, then falls back to last-9-digit
  /// subscriber matching so call-log / local formats still conflict-detect.
  Future<List<Lead>> findDuplicatesByPhones(
    List<String> e164s, {
    String? excludeLeadId,
  }) async {
    if (e164s.isEmpty) return [];

    final ids = await _leadIdsMatchingPhones(
      e164s,
      excludeLeadId: excludeLeadId,
    );
    if (ids.isEmpty) return [];

    return (_db.select(_db.leads)..where((t) => t.id.isIn(ids))).get();
  }

  /// Resolves call-log / form phones → lead id + name, including last-9
  /// digit fallback so slight E.164 format differences still map.
  Future<Map<String, ({String id, String name})>> mapPhonesToLeads(
    Iterable<String> phones,
  ) async {
    final unique = phones.where((p) => p.trim().isNotEmpty).toSet();
    if (unique.isEmpty) return {};

    final leads = await findDuplicatesByPhones(unique.toList());
    if (leads.isEmpty) return {};

    final byExact = <String, ({String id, String name})>{};
    final byLast9 = <String, ({String id, String name})>{};

    // One phones query for the whole batch (avoids N+1 on Recent Calls).
    final leadIds = leads.map((l) => l.id).toList();
    final leadById = {for (final l in leads) l.id: l};
    final placeholders = List.filled(leadIds.length, '?').join(', ');
    final phoneRows = await _db.customSelect(
      'SELECT lead_id, e164 FROM lead_phones '
      'WHERE lead_id IN ($placeholders)',
      variables: [for (final id in leadIds) Variable.withString(id)],
    ).get();

    for (final row in phoneRows) {
      final leadId = row.read<String>('lead_id');
      final lead = leadById[leadId];
      if (lead == null) continue;
      final info = (id: lead.id, name: lead.name);
      final e164 = row.read<String>('e164');
      byExact.putIfAbsent(e164, () => info);
      final l9 = PhoneMatch.lastDigits(e164);
      if (l9 != null) byLast9.putIfAbsent(l9, () => info);
    }

    final out = <String, ({String id, String name})>{};
    for (final phone in unique) {
      final exact = byExact[phone];
      if (exact != null) {
        out[phone] = exact;
        continue;
      }
      final l9 = PhoneMatch.lastDigits(phone);
      if (l9 != null) {
        final fuzzy = byLast9[l9];
        if (fuzzy != null) out[phone] = fuzzy;
      }
    }
    return out;
  }

  /// id → name for a small set of leads (boot reminder titles).
  Future<Map<String, String>> getLeadNamesByIds(Iterable<String> ids) async {
    final list = ids.toSet().toList();
    if (list.isEmpty) return {};
    final rows =
        await (_db.select(_db.leads)..where((t) => t.id.isIn(list))).get();
    return {for (final r in rows) r.id: r.name};
  }

  Future<List<String>> _leadIdsMatchingPhones(
    List<String> e164s, {
    String? excludeLeadId,
  }) async {
    final idSet = <String>{};

    // Exact match
    final placeholders = List.filled(e164s.length, '?').join(', ');
    final exactVars = <Variable>[
      for (final e in e164s) Variable.withString(e),
    ];
    final exactSql = excludeLeadId != null
        ? 'SELECT DISTINCT lead_id FROM lead_phones '
            'WHERE e164 IN ($placeholders) AND lead_id != ?'
        : 'SELECT DISTINCT lead_id FROM lead_phones '
            'WHERE e164 IN ($placeholders)';
    if (excludeLeadId != null) {
      exactVars.add(Variable.withString(excludeLeadId));
    }
    final exactRows =
        await _db.customSelect(exactSql, variables: exactVars).get();
    idSet.addAll(exactRows.map((r) => r.read<String>('lead_id')));

    // Last-9 digit fallback (covers +251… vs 09… vs bare subscriber).
    final last9s = e164s
        .map(PhoneMatch.lastDigits)
        .whereType<String>()
        .where((d) => d.length >= 7)
        .toSet();
    for (final l9 in last9s) {
      final likeVars = <Variable>[Variable.withString('%$l9')];
      final likeSql = excludeLeadId != null
          ? 'SELECT DISTINCT lead_id FROM lead_phones '
              'WHERE e164 LIKE ? AND lead_id != ?'
          : 'SELECT DISTINCT lead_id FROM lead_phones WHERE e164 LIKE ?';
      if (excludeLeadId != null) {
        likeVars.add(Variable.withString(excludeLeadId));
      }
      final likeRows =
          await _db.customSelect(likeSql, variables: likeVars).get();
      idSet.addAll(likeRows.map((r) => r.read<String>('lead_id')));
    }

    return idSet.toList();
  }

  // ── Merge ─────────────────────────────────────────────────────────────────

  /// Merges the draft data (from the new/edited lead) into [targetLeadId].
  ///
  /// Steps performed in a single transaction:
  /// 1. Snapshot the current target lead + phones + sections (returned as
  ///    [MergeSnapshot] so the caller can offer an undo).
  /// 2. Overwrite target lead fields that the user chose from the draft.
  /// 3. Union phones: keep all existing, add draft phones not already present.
  ///    [draftPhoneE164s] lists every e164 the user kept checked.
  /// 4. Replace sections with the ordered list the user confirmed.
  /// 5. Rebuild FTS row.
  /// 6. Return the [MergeSnapshot] for undo.
  Future<MergeSnapshot> mergeLead({
    required String targetLeadId,
    // Fields to overwrite (null = keep existing):
    String? name,
    String? businessType,
    String? status,
    String? notes,
    // Phones: full union list as e164 → (label, isPrimary)
    required List<({String e164, String? label, bool isPrimary})> mergedPhones,
    // Sections: ordered final list
    required List<({String title, String body})> mergedSections,
  }) async {
    return _db.transaction(() async {
      // 1. Snapshot
      final targetLead = await (_db.select(_db.leads)
            ..where((t) => t.id.equals(targetLeadId)))
          .getSingle();
      final existingPhones = await (_db.select(_db.leadPhones)
            ..where((t) => t.leadId.equals(targetLeadId)))
          .get();
      final existingSections = await (_db.select(_db.leadSections)
            ..where((t) => t.leadId.equals(targetLeadId))
            ..orderBy([(t) => OrderingTerm.asc(t.position)]))
          .get();

      final snapshot = MergeSnapshot(
        leadId: targetLeadId,
        name: targetLead.name,
        businessType: targetLead.businessType,
        status: targetLead.status,
        notes: targetLead.notes,
        phones: existingPhones
            .map((p) => (
                  e164: p.e164,
                  label: p.label,
                  isPrimary: p.isPrimary,
                ))
            .toList(),
        sections: existingSections
            .map((s) => (title: s.title, body: s.body))
            .toList(),
      );

      // 2. Update lead fields
      final now = DateTime.now().millisecondsSinceEpoch;
      await (_db.update(_db.leads)
            ..where((t) => t.id.equals(targetLeadId)))
          .write(
        LeadsCompanion(
          name: name != null ? Value(name) : const Value.absent(),
          businessType: businessType != null
              ? Value(businessType.isEmpty ? null : businessType)
              : const Value.absent(),
          status:
              status != null ? Value(status) : const Value.absent(),
          notes: notes != null
              ? Value(notes.isEmpty ? null : notes)
              : const Value.absent(),
          updatedAt: Value(now),
        ),
      );

      // 3. Replace phones with merged list
      await (_db.delete(_db.leadPhones)
            ..where((t) => t.leadId.equals(targetLeadId)))
          .go();
      for (final (i, ph) in mergedPhones.indexed) {
        await _db.into(_db.leadPhones).insert(
              LeadPhonesCompanion.insert(
                leadId: targetLeadId,
                e164: ph.e164,
                label: Value(ph.label),
                isPrimary: Value(i == 0 || ph.isPrimary),
              ),
            );
      }

      // 4. Replace sections with merged/reordered list
      await (_db.delete(_db.leadSections)
            ..where((t) => t.leadId.equals(targetLeadId)))
          .go();
      for (final (i, s) in mergedSections.indexed) {
        await _db.into(_db.leadSections).insert(
              LeadSectionsCompanion.insert(
                leadId: targetLeadId,
                title: s.title,
                body: s.body,
                position: Value(i),
              ),
            );
      }

      // 5. Rebuild FTS
      await _rebuildFts(targetLeadId);

      return snapshot;
    });
  }

  /// Restores a lead to the state captured in [snapshot].
  Future<void> undoMerge(MergeSnapshot snapshot) async {
    await _db.transaction(() async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await (_db.update(_db.leads)
            ..where((t) => t.id.equals(snapshot.leadId)))
          .write(
        LeadsCompanion(
          name: Value(snapshot.name),
          businessType: Value(snapshot.businessType),
          status: Value(snapshot.status),
          notes: Value(snapshot.notes),
          updatedAt: Value(now),
        ),
      );

      await (_db.delete(_db.leadPhones)
            ..where((t) => t.leadId.equals(snapshot.leadId)))
          .go();
      for (final (i, ph) in snapshot.phones.indexed) {
        await _db.into(_db.leadPhones).insert(
              LeadPhonesCompanion.insert(
                leadId: snapshot.leadId,
                e164: ph.e164,
                label: Value(ph.label),
                isPrimary: Value(i == 0 || ph.isPrimary),
              ),
            );
      }

      await (_db.delete(_db.leadSections)
            ..where((t) => t.leadId.equals(snapshot.leadId)))
          .go();
      for (final (i, s) in snapshot.sections.indexed) {
        await _db.into(_db.leadSections).insert(
              LeadSectionsCompanion.insert(
                leadId: snapshot.leadId,
                title: s.title,
                body: s.body,
                position: Value(i),
              ),
            );
      }

      await _rebuildFts(snapshot.leadId);
    });
  }

  // ── FTS search ────────────────────────────────────────────────────────────

  /// Keyword-only FTS5 search (no structural filters).
  Future<List<Lead>> searchLeads(String query) {
    return queryLeads(LeadFilter(keyword: query));
  }

  /// Combined FTS5 keyword search + structural filters (Phase 7).
  ///
  /// Returns leads ordered by `updated_at DESC`. When [filter.keyword] is set,
  /// FTS rank is preferred for the matching subset, then remaining filtered
  /// leads follow by `updated_at`.
  Future<List<Lead>> queryLeads(LeadFilter filter) async {
    final variables = <Variable>[];
    final where = <String>[];

    if (!filter.includeArchived) {
      where.add('l.archived = 0');
    }

    if (filter.statuses.isNotEmpty) {
      final placeholders =
          List.filled(filter.statuses.length, '?').join(', ');
      where.add('l.status IN ($placeholders)');
      for (final s in filter.statuses) {
        variables.add(Variable.withString(s.dbValue));
      }
    }

    if (filter.sources.isNotEmpty) {
      final placeholders =
          List.filled(filter.sources.length, '?').join(', ');
      where.add('l.source IN ($placeholders)');
      for (final s in filter.sources) {
        variables.add(Variable.withString(s.dbValue));
      }
    }

    if (filter.createdRange.startMs != null) {
      where.add('l.created_at >= ?');
      variables.add(Variable.withInt(filter.createdRange.startMs!));
    }
    if (filter.createdRange.endMs != null) {
      where.add('l.created_at <= ?');
      variables.add(Variable.withInt(filter.createdRange.endMs!));
    }

    if (filter.lastContactRange.startMs != null) {
      where.add('l.last_contact_at IS NOT NULL AND l.last_contact_at >= ?');
      variables.add(Variable.withInt(filter.lastContactRange.startMs!));
    }
    if (filter.lastContactRange.endMs != null) {
      where.add('l.last_contact_at IS NOT NULL AND l.last_contact_at <= ?');
      variables.add(Variable.withInt(filter.lastContactRange.endMs!));
    }

    if (filter.hasReminder == true) {
      where.add(
        'EXISTS (SELECT 1 FROM reminders r '
        "WHERE r.lead_id = l.id AND r.state = 'PENDING')",
      );
    } else if (filter.hasReminder == false) {
      where.add(
        'NOT EXISTS (SELECT 1 FROM reminders r '
        "WHERE r.lead_id = l.id AND r.state = 'PENDING')",
      );
    }

    if (filter.callDirection != null) {
      where.add(
        'EXISTS (SELECT 1 FROM call_events c '
        'WHERE c.lead_id = l.id AND c.call_type = ?)',
      );
      variables.add(Variable.withString(filter.callDirection!.dbValue));
    }

    final ftsQuery = sanitizeFtsQuery(filter.keyword);
    final sql = StringBuffer();

    if (ftsQuery != null) {
      sql.write('''
        SELECT l.* FROM leads l
        JOIN lead_search ls ON l.id = ls.lead_id
      ''');
      where.add('lead_search MATCH ?');
      variables.add(Variable.withString(ftsQuery));

      if (where.isNotEmpty) {
        sql.write(' WHERE ${where.join(' AND ')}');
      }
      sql.write(' ORDER BY ls.rank');

      final rows = await _db
          .customSelect(
            sql.toString(),
            variables: variables,
            readsFrom: {_db.leads},
          )
          .get();

      return rows.map((r) => _db.leads.map(r.data)).toList();
    } else {
      sql.write('SELECT l.* FROM leads l');
      if (where.isNotEmpty) {
        sql.write(' WHERE ${where.join(' AND ')}');
      }
      sql.write(' ORDER BY l.updated_at DESC');

      final rows = await _db
          .customSelect(
            sql.toString(),
            variables: variables,
            readsFrom: {_db.leads},
          )
          .get();
      return rows.map((r) => _db.leads.map(r.data)).toList();
    }
  }

  /// Returns every lead id that has a phone in [e164s], mapped e164 → leadId.
  /// Includes last-9-digit fallback keys for each input phone.
  Future<Map<String, String>> mapPhonesToLeadIds(List<String> e164s) async {
    if (e164s.isEmpty) return {};
    final mapped = await mapPhonesToLeads(e164s);
    return {
      for (final e in mapped.entries) e.key: e.value.id,
    };
  }

  // ── FTS index management ───────────────────────────────────────────────────

  /// Rebuilds FTS index for [leadId] including phones, sections, call notes, and reminder notes.
  Future<void> rebuildLeadFts(String leadId) => _db.rebuildLeadFts(leadId);

  /// Rebuilds entire search index across all leads in database.
  Future<void> rebuildAllSearchIndex() => _db.rebuildAllSearchIndex();

  Future<void> _rebuildFts(String leadId) async {
    await _db.rebuildLeadFts(leadId);
  }
}
