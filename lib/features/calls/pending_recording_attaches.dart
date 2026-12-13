import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/pigeon/recording_files_api.g.dart';

// ─────────────────────────────────────────────────────────────────────────────
// PendingRecordingAttaches — survives Unregistered → Add lead
// ─────────────────────────────────────────────────────────────────────────────

@immutable
class PendingRecordingAttach {
  const PendingRecordingAttach({
    required this.startedAtMs,
    required this.callType,
    required this.durationSec,
    required this.file,
    this.isManuallyAttached = false,
  });

  final int startedAtMs;
  final String callType;
  final int durationSec;
  final RecordingFile file;
  final bool isManuallyAttached;
}

/// In-memory OEM attaches for a phone, keyed by E.164 then call start ms.
/// Cleared when consumed on lead create / open-existing.
class PendingRecordingAttachesNotifier
    extends StateNotifier<Map<String, List<PendingRecordingAttach>>> {
  PendingRecordingAttachesNotifier() : super(const {});

  void setForPhone(String e164, List<PendingRecordingAttach> attaches) {
    if (e164.isEmpty) return;
    if (attaches.isEmpty) {
      if (!state.containsKey(e164)) return;
      final next = Map<String, List<PendingRecordingAttach>>.from(state)
        ..remove(e164);
      state = next;
      return;
    }
    state = {
      ...state,
      e164: List<PendingRecordingAttach>.unmodifiable(attaches),
    };
  }

  /// Removes and returns pending attaches for [e164], if any.
  List<PendingRecordingAttach> take(String e164) {
    if (!state.containsKey(e164)) return const [];
    final taken = state[e164]!;
    state = Map<String, List<PendingRecordingAttach>>.from(state)..remove(e164);
    return taken;
  }
}

final pendingRecordingAttachesProvider = StateNotifierProvider<
    PendingRecordingAttachesNotifier,
    Map<String, List<PendingRecordingAttach>>>((ref) {
  return PendingRecordingAttachesNotifier();
});
