import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' show InsertMode, OrderingTerm, Value;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

import '../../core/db/database.dart';
import '../../core/settings/app_settings.dart';
import 'cloud_error_messages.dart';
import 'e2e_key_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// BackupResult  (sealed result type)
// ─────────────────────────────────────────────────────────────────────────────

sealed class BackupResult {
  const BackupResult._();

  factory BackupResult.success({
    required int sizeBytes,
    required String filePath,
  }) = BackupSuccess;
  factory BackupResult.skipped() = BackupSkipped;
  factory BackupResult.failed(String reason) = BackupFailed;
}

class BackupSuccess extends BackupResult {
  const BackupSuccess({
    required this.sizeBytes,
    required this.filePath,
  }) : super._();
  final int sizeBytes;
  final String filePath;
}

class BackupSkipped extends BackupResult {
  const BackupSkipped() : super._();
}

class BackupFailed extends BackupResult {
  const BackupFailed(this.reason) : super._();
  final String reason;
}

// ─────────────────────────────────────────────────────────────────────────────
// BackupEntry  (metadata for a single local backup file)
// ─────────────────────────────────────────────────────────────────────────────

class BackupEntry {
  const BackupEntry({
    required this.path,
    required this.timestamp,
    required this.sizeBytes,
  });

  final String path;
  final DateTime timestamp;
  final int sizeBytes;
}

// ─────────────────────────────────────────────────────────────────────────────
// CloudBackupService — Spark option 1: local encrypted export / import
// ─────────────────────────────────────────────────────────────────────────────

class CloudBackupService {
  CloudBackupService({
    required AppDatabase db,
    required AppSettings settings,
    required E2EKeyService keyService,
  })  : _db = db,
        _settings = settings,
        _keyService = keyService;

  final AppDatabase _db;
  final AppSettings _settings;
  final E2EKeyService _keyService;

  /// WorkManager unique name / task name for the daily local backup job.
  static const String backupTaskUniqueName = 'kiko_backup';
  static const String backupTaskName = 'kikoBackupTask';

  static const int _maxBackups = 3;
  static const int _nonceLength = 12;
  static const String _backupsFolderName = 'backups';

  // ── runBackup ─────────────────────────────────────────────────────────────

  /// Builds an encrypted `.enc` backup on device (no Firebase Storage).
  ///
  /// Returns the local [BackupSuccess.filePath] so the UI can share/export it.
  Future<BackupResult> runBackup({bool force = false}) async {
    try {
      if (!_settings.backupEnabled && !force) {
        return BackupResult.skipped();
      }

      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        return BackupResult.failed('No authenticated user.');
      }

      // ── 1. Load data ──────────────────────────────────────────────────────

      final leads = await (_db.select(_db.leads)
            ..where((t) => t.archived.equals(false))
            ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
          .get();

      final leadIds = leads.map((l) => l.id).toList();

      final allPhones = leadIds.isEmpty
          ? <LeadPhone>[]
          : await (_db.select(_db.leadPhones)
                ..where((t) => t.leadId.isIn(leadIds)))
              .get();

      final allSections = leadIds.isEmpty
          ? <LeadSection>[]
          : await (_db.select(_db.leadSections)
                ..where((t) => t.leadId.isIn(leadIds))
                ..orderBy([(t) => OrderingTerm.asc(t.position)]))
              .get();

      final callEventsList = <CallEvent>[];
      for (final leadId in leadIds) {
        final events = await (_db.select(_db.callEvents)
              ..where((t) => t.leadId.equals(leadId))
              ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
              ..limit(30))
            .get();
        callEventsList.addAll(events);
      }

      final pendingReminders = await (_db.select(_db.reminders)
            ..where((t) => t.state.equals('PENDING'))
            ..orderBy([(t) => OrderingTerm.asc(t.dueAt)]))
          .get();

      // ── 2. Serialise ──────────────────────────────────────────────────────

      final phonesBy = <String, List<LeadPhone>>{};
      for (final p in allPhones) {
        (phonesBy[p.leadId] ??= []).add(p);
      }

      final sectionsBy = <String, List<LeadSection>>{};
      for (final s in allSections) {
        (sectionsBy[s.leadId] ??= []).add(s);
      }

      final now = DateTime.now();
      final exportedAt = now.toUtc().toIso8601String();

      final leadsJson = leads.map((lead) {
        final phones = (phonesBy[lead.id] ?? [])
            .map((p) => {
                  'e164': p.e164,
                  'label': p.label,
                  'isPrimary': p.isPrimary,
                })
            .toList();

        final sections = (sectionsBy[lead.id] ?? [])
            .map((s) => {
                  'title': s.title,
                  'body': s.body,
                  'position': s.position,
                })
            .toList();

        return {
          'id': lead.id,
          'name': lead.name,
          'businessType': lead.businessType,
          'status': lead.status,
          'notes': lead.notes,
          'source': lead.source,
          'createdAt':
              DateTime.fromMillisecondsSinceEpoch(lead.createdAt, isUtc: true)
                  .toIso8601String(),
          'updatedAt':
              DateTime.fromMillisecondsSinceEpoch(lead.updatedAt, isUtc: true)
                  .toIso8601String(),
          'phones': phones,
          'sections': sections,
        };
      }).toList();

      final callEventsJson = callEventsList
          .map((ce) => {
                'id': ce.id,
                'leadId': ce.leadId,
                'e164': ce.e164,
                'callType': ce.callType,
                'startedAt': DateTime.fromMillisecondsSinceEpoch(
                        ce.startedAt,
                        isUtc: true)
                    .toIso8601String(),
                'durationSec': ce.durationSec,
                'notes': ce.notes,
              })
          .toList();

      final remindersJson = pendingReminders
          .map((r) => {
                'id': r.id,
                'leadId': r.leadId,
                'alarmId': r.alarmId,
                'dueAt': DateTime.fromMillisecondsSinceEpoch(r.dueAt,
                        isUtc: true)
                    .toIso8601String(),
                'state': r.state,
                'notes': r.notes,
              })
          .toList();

      final backupMap = {
        'version': 1,
        'exportedAt': exportedAt,
        'leads': leadsJson,
        'callEvents': callEventsJson,
        'reminders': remindersJson,
      };

      final jsonString = jsonEncode(backupMap);
      final jsonBytes = Uint8List.fromList(utf8.encode(jsonString));

      // ── 3. Hash check (skip if unchanged) ────────────────────────────────

      final newHash = await computeSnapshotHash(backupMap);

      if (!force && _settings.lastBackupHash == newHash) {
        return BackupResult.skipped();
      }

      // ── 4. GZip compress ──────────────────────────────────────────────────

      final compressed =
          Uint8List.fromList(GZipEncoder().encode(jsonBytes) ?? jsonBytes);

      // ── 5. AES-256-GCM encrypt ────────────────────────────────────────────

      final dataKey = await _keyService.getOrCreateDataKey();
      final nonce = _generateRandomBytes(_nonceLength);

      final aesGcm = AesGcm.with256bits();
      final secretKey = SecretKey(dataKey);
      final secretBox = await aesGcm.encrypt(
        compressed,
        secretKey: secretKey,
        nonce: nonce,
      );

      final ciphertext = Uint8List.fromList(secretBox.cipherText);
      final tag = Uint8List.fromList(secretBox.mac.bytes);
      final blob = Uint8List(nonce.length + ciphertext.length + tag.length)
        ..setRange(0, nonce.length, nonce)
        ..setRange(nonce.length, nonce.length + ciphertext.length, ciphertext)
        ..setRange(nonce.length + ciphertext.length,
            nonce.length + ciphertext.length + tag.length, tag);

      // ── 6. Write local encrypted file ─────────────────────────────────────

      final timestampMs = now.millisecondsSinceEpoch;
      final filename = '$timestampMs.enc';
      final dir = await _backupsDirectory();
      final filePath = p.join(dir.path, filename);
      await File(filePath).writeAsBytes(blob, flush: true);

      // ── 7. Trim old local backups ─────────────────────────────────────────

      await _trimOldBackups();

      // ── 8. Persist metadata ───────────────────────────────────────────────

      await _settings.setLastBackupMs(timestampMs);
      await _settings.setLastBackupHash(newHash);

      return BackupResult.success(sizeBytes: blob.length, filePath: filePath);
    } catch (e, stack) {
      if (kDebugMode) {
        debugPrint('[CloudBackupService] runBackup failed: $e\n$stack');
      }
      return BackupResult.failed(friendlyCloudError(e));
    }
  }

  // ── listBackups ───────────────────────────────────────────────────────────

  /// Lists encrypted backups in the app documents folder, newest first.
  Future<List<BackupEntry>> listBackups() async {
    final dir = await _backupsDirectory();
    if (!await dir.exists()) return [];

    final entries = <BackupEntry>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      if (!name.endsWith('.enc')) continue;

      try {
        final tsStr = name.replaceAll('.enc', '');
        final tsMs = int.tryParse(tsStr);
        final stat = await entity.stat();
        final timestamp = tsMs != null
            ? DateTime.fromMillisecondsSinceEpoch(tsMs, isUtc: true)
            : stat.modified.toUtc();

        entries.add(BackupEntry(
          path: entity.path,
          timestamp: timestamp,
          sizeBytes: stat.size,
        ));
      } catch (_) {
        // Skip unreadable files.
      }
    }

    entries.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return entries;
  }

  // ── restoreBackup ─────────────────────────────────────────────────────────

  /// Restores from a local `.enc` file path and/or raw [blob] bytes.
  Future<void> restoreBackup({
    required Uint8List dataKey,
    String? filePath,
    Uint8List? blob,
  }) async {
    final bytes = blob ??
        (filePath != null ? await File(filePath).readAsBytes() : null);
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Backup file is empty or missing');
    }

    await _restoreFromBlob(bytes, dataKey);
  }

  /// Deletes all local encrypted backup files (e.g. on account wipe).
  Future<void> clearLocalBackups() async {
    try {
      final dir = await _backupsDirectory();
      if (!await dir.exists()) return;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File) {
          await entity.delete();
        }
      }
    } catch (_) {
      // Best-effort.
    }
  }

  // ── schedulePeriodicBackup ────────────────────────────────────────────────

  /// Computes the SHA-256 hex hash of a backup snapshot [backupMap].
  static Future<String> computeSnapshotHash(
      Map<String, dynamic> backupMap) async {
    final jsonString = jsonEncode(backupMap);
    final jsonBytes = Uint8List.fromList(utf8.encode(jsonString));

    final sha256 = Sha256();
    final hashSink = sha256.newHashSink();
    hashSink.add(jsonBytes);
    hashSink.close();
    final hashBytes = await hashSink.hash();
    return hashBytes.bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  /// Registers a daily local backup task (no network required).
  ///
  /// [wifiOnly] is kept for API compatibility but ignored — local export does
  /// not use the network.
  static Future<void> schedulePeriodicBackup({bool wifiOnly = true}) async {
    await Workmanager().registerPeriodicTask(
      backupTaskUniqueName,
      backupTaskName,
      frequency: const Duration(hours: 24),
      constraints: Constraints(
        networkType: NetworkType.notRequired,
        requiresCharging: false,
      ),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      tag: backupTaskUniqueName,
    );
  }

  /// Cancels the scheduled periodic backup task.
  static Future<void> cancelPeriodicBackup() async {
    await Workmanager().cancelByUniqueName(backupTaskUniqueName);
  }

  // ── Private helpers ───────────────────────────────────────────────────────

  Future<Directory> _backupsDirectory() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, _backupsFolderName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<void> _restoreFromBlob(Uint8List blob, Uint8List dataKey) async {
    if (blob.length <= _nonceLength + 16) {
      throw StateError(
          'Backup file too small to be valid (${blob.length} bytes).');
    }

    final nonce = blob.sublist(0, _nonceLength);
    final tagStart = blob.length - 16;
    final cipherText = blob.sublist(_nonceLength, tagStart);
    final tag = blob.sublist(tagStart);

    final aesGcm = AesGcm.with256bits();
    final secretKey = SecretKey(dataKey);
    final secretBox = SecretBox(
      cipherText,
      nonce: nonce,
      mac: Mac(tag),
    );

    final compressed = Uint8List.fromList(
      await aesGcm.decrypt(secretBox, secretKey: secretKey),
    );

    final jsonBytes =
        Uint8List.fromList(GZipDecoder().decodeBytes(compressed));
    final jsonString = utf8.decode(jsonBytes);
    final Map<String, dynamic> backupMap =
        jsonDecode(jsonString) as Map<String, dynamic>;

    final leadsRaw = (backupMap['leads'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();

    await _db.transaction(() async {
      await _db.delete(_db.leads).go();

      for (final leadMap in leadsRaw) {
        final leadId = leadMap['id'] as String;
        final createdAt = _parseEpochMs(leadMap['createdAt']);
        final updatedAt = _parseEpochMs(leadMap['updatedAt']);

        await _db.into(_db.leads).insert(
              LeadsCompanion.insert(
                id: leadId,
                name: leadMap['name'] as String,
                businessType: Value(leadMap['businessType'] as String?),
                status: Value((leadMap['status'] as String?) ?? 'NEW'),
                source: Value((leadMap['source'] as String?) ?? 'MANUAL'),
                notes: Value(leadMap['notes'] as String?),
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
            );

        final phones = (leadMap['phones'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        for (final phone in phones) {
          await _db.into(_db.leadPhones).insert(
                LeadPhonesCompanion.insert(
                  leadId: leadId,
                  e164: phone['e164'] as String,
                  label: Value(phone['label'] as String?),
                  isPrimary: Value((phone['isPrimary'] as bool?) ?? false),
                ),
                mode: InsertMode.insertOrIgnore,
              );
        }

        final sections = (leadMap['sections'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        for (final (i, section) in sections.indexed) {
          await _db.into(_db.leadSections).insert(
                LeadSectionsCompanion.insert(
                  leadId: leadId,
                  title: section['title'] as String,
                  body: section['body'] as String,
                  position: Value((section['position'] as int?) ?? i),
                ),
              );
        }

        await _db.rebuildLeadFts(leadId);
      }
      await _db.rebuildAllSearchIndex();
    });
  }

  static Uint8List _generateRandomBytes(int length) {
    final rng = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => rng.nextInt(256)),
    );
  }

  static int _parseEpochMs(dynamic value) {
    if (value == null) return DateTime.now().millisecondsSinceEpoch;
    if (value is int) return value;
    if (value is String) {
      final dt = DateTime.tryParse(value);
      if (dt != null) return dt.millisecondsSinceEpoch;
    }
    return DateTime.now().millisecondsSinceEpoch;
  }

  Future<void> _trimOldBackups() async {
    try {
      final entries = await listBackups();
      if (entries.length <= _maxBackups) return;

      final toDelete = entries.sublist(_maxBackups);
      await Future.wait(
        toDelete.map((e) => File(e.path).delete()),
      );
    } catch (_) {
      // Trim failures are non-fatal; backup has already been stored.
    }
  }
}
