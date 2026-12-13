import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/crypto/db_key_manager.dart';
import '../../core/db/database.dart';
import '../../core/settings/app_settings.dart';
import 'cloud_auth_service.dart';
import 'cloud_backup_service.dart';
import 'e2e_key_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DeleteAccountException
// ─────────────────────────────────────────────────────────────────────────────

class DeleteAccountException implements Exception {
  const DeleteAccountException(this.message);
  final String message;

  @override
  String toString() => 'DeleteAccountException: $message';
}

// ─────────────────────────────────────────────────────────────────────────────
// DeleteAccountService
// ─────────────────────────────────────────────────────────────────────────────
//
// Spark option 1 (no Storage / Functions):
//   1. Delete Firestore devices + keystore + user doc.
//   2. Delete Firebase Auth user (may require recent login).
//   3. Clear local encrypted backups, DB key, settings, and close DB.
//
// The caller is responsible for navigating to /onboarding afterwards.
// ─────────────────────────────────────────────────────────────────────────────

class DeleteAccountService {
  const DeleteAccountService({
    required AppSettings settings,
    required AppDatabase db,
  })  : _settings = settings,
        _db = db;

  final AppSettings _settings;
  final AppDatabase _db;

  Future<void> deleteAccount() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw const DeleteAccountException('No signed-in user found.');
      }
      final uid = user.uid;

      // 1. Wipe Firestore data while still authenticated.
      await _deleteFirestoreData(uid);

      // 2. Delete the Auth account.
      try {
        await user.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code == 'requires-recent-login') {
          throw const ReauthRequiredException();
        }
        throw DeleteAccountException(
          e.message ?? 'Account deletion failed (${e.code})',
        );
      }

      // 3. Local wipe (backups + keys + settings + DB).
      final backupService = CloudBackupService(
        db: _db,
        settings: _settings,
        keyService: E2EKeyService(_settings),
      );
      await backupService.clearLocalBackups();
      await DbKeyManager().deleteKey();
      await _settings.clearAll();
      await _db.close();
    } on DeleteAccountException {
      rethrow;
    } on ReauthRequiredException {
      rethrow;
    } catch (e) {
      throw DeleteAccountException(e.toString());
    }
  }

  Future<void> _deleteFirestoreData(String uid) async {
    final userRef = FirebaseFirestore.instance.collection('users').doc(uid);

    await Future.wait([
      _deleteCollection(userRef.collection('devices')),
      _deleteCollection(userRef.collection('keystore')),
    ]);

    final userSnap = await userRef.get();
    if (userSnap.exists) {
      await userRef.delete();
    }
  }

  Future<void> _deleteCollection(
    CollectionReference<Map<String, dynamic>> col,
  ) async {
    final snap = await col.get();
    if (snap.docs.isEmpty) return;

    WriteBatch? batch;
    var ops = 0;
    for (final doc in snap.docs) {
      batch ??= FirebaseFirestore.instance.batch();
      batch.delete(doc.reference);
      ops++;
      if (ops >= 400) {
        await batch.commit();
        batch = null;
        ops = 0;
      }
    }
    if (batch != null) {
      await batch.commit();
    }
  }
}
