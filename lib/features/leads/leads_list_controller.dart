import 'dart:async';
import 'package:flutter/material.dart';

import '../../core/db/database.dart';
import '../../core/db/leads_repository.dart';
import '../../core/utils/lookup_index_service.dart';

/// Controller managing leads list state, including deferred deletion with real Undo.
class LeadsListController extends ChangeNotifier {
  LeadsListController({
    required this.leadsRepo,
    this.lookupIndexService,
  });

  final LeadsRepository leadsRepo;
  final LookupIndexService? lookupIndexService;

  final Set<String> _pendingDeleteIds = {};
  Timer? _commitTimer;

  /// Set of lead IDs currently pending deletion (hidden from UI).
  Set<String> get pendingDeleteIds => Set.unmodifiable(_pendingDeleteIds);

  String? _activePendingLeadId;

  /// The active lead ID awaiting commit or undo.
  String? get activePendingLeadId => _activePendingLeadId;

  /// Whether [leadId] is pending deletion and should be hidden from UI.
  bool isPendingDelete(String leadId) => _pendingDeleteIds.contains(leadId);

  /// Starts deferred deletion for [lead].
  ///
  /// Hides the lead from the list, displays the Undo SnackBar, and sets up
  /// commit on timeout. If another delete is already pending, commits the earlier one first.
  Future<void> startDelete(
    Lead lead, {
    required ScaffoldMessengerState scaffoldMessenger,
    Color? actionTextColor,
  }) async {
    _commitTimer?.cancel();

    // If another delete is already pending, commit the earlier one first
    if (_activePendingLeadId != null && _activePendingLeadId != lead.id) {
      await commitPendingDelete(_activePendingLeadId!);
    }

    _activePendingLeadId = lead.id;
    _pendingDeleteIds.add(lead.id);
    notifyListeners();

    scaffoldMessenger.clearSnackBars();
    final snackBarController = scaffoldMessenger.showSnackBar(
      SnackBar(
        content: Text('Deleted "${lead.name}"'),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'Undo',
          textColor: actionTextColor,
          onPressed: () {
            undoDelete(lead.id);
          },
        ),
      ),
    );

    _commitTimer = Timer(const Duration(seconds: 5), () {
      commitPendingDelete(lead.id);
    });

    snackBarController.closed.then((reason) {
      if (reason != SnackBarClosedReason.action) {
        commitPendingDelete(lead.id);
      }
    });
  }

  /// Cancels deferred delete.
  ///
  /// The lead ID is removed from pending set and restored to visibility.
  /// No database changes were made, so all child records remain 100% intact with the same ID.
  void undoDelete(String leadId) {
    _commitTimer?.cancel();
    if (_pendingDeleteIds.remove(leadId)) {
      if (_activePendingLeadId == leadId) {
        _activePendingLeadId = null;
      }
      notifyListeners();
    }
  }

  /// Commits the real delete for [leadId] (or the active pending lead).
  ///
  /// Permanently removes lead and cascades, deletes image files from storage,
  /// and removes the native lookup index entry. Never deletes recording files.
  Future<void> commitPendingDelete([String? leadId]) async {
    _commitTimer?.cancel();
    final idToCommit = leadId ?? _activePendingLeadId;
    if (idToCommit == null || !_pendingDeleteIds.contains(idToCommit)) return;

    if (_activePendingLeadId == idToCommit) {
      _activePendingLeadId = null;
    }
    _pendingDeleteIds.remove(idToCommit);
    notifyListeners();

    await leadsRepo.deleteLead(
      idToCommit,
      lookupIndexService: lookupIndexService,
    );
  }

  /// Cancels any scheduled commit timer (used in process-kill simulation tests).
  @visibleForTesting
  void cancelPendingTimerForTesting() {
    _commitTimer?.cancel();
  }

  @override
  void dispose() {
    _commitTimer?.cancel();
    if (_activePendingLeadId != null) {
      final idToCommit = _activePendingLeadId!;
      _activePendingLeadId = null;
      _pendingDeleteIds.remove(idToCommit);
      unawaited(
        leadsRepo.deleteLead(
          idToCommit,
          lookupIndexService: lookupIndexService,
        ),
      );
    }
    super.dispose();
  }
}
