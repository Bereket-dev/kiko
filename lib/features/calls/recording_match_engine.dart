import '../../core/db/database.dart';
import '../../core/pigeon/call_log_api.g.dart';
import '../../core/pigeon/recording_files_api.g.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RecordingMatchEngine
// ─────────────────────────────────────────────────────────────────────────────
//
// Scores a [RecordingFile] against a call (event or system log) using:
//
//   Signal                              Weight
//   Timestamp within 5 minutes          0.40  (vs call end when duration known)
//   Duration within 15 seconds          0.40  (skipped when file duration unknown)
//   Display name contains last 9 digits 0.20
//   Maximum                             1.00
//
// When file duration is unknown, timestamp weight is boosted so a tight
// time match alone can still reach the possible-match threshold.
//
// Thresholds:
//   score >= 0.85  → auto-attach (no confirmation needed)
//   score >= 0.60  → possible match (show confirm UI)
//   score <  0.60  → no match
// ─────────────────────────────────────────────────────────────────────────────

class RecordingMatchResult {
  const RecordingMatchResult({
    required this.file,
    required this.score,
  });

  final RecordingFile file;

  /// 0.0 – 1.0 composite score.
  final double score;

  bool get isAutoMatch => score >= 0.85;
  bool get isPossibleMatch => score >= 0.60;
  bool get isNoMatch => score < 0.60;
}

class RecordingMatchEngine {
  const RecordingMatchEngine();

  static const double _timestampWeight = 0.40;
  static const double _durationWeight = 0.40;
  static const double _nameWeight = 0.20;
  /// When duration metadata is missing, raise timestamp contribution so a
  /// near-exact end-of-call file still clears the 0.60 possible-match bar.
  static const double _timestampWeightWithoutDuration = 0.70;
  static const Duration _timestampTolerance = Duration(minutes: 5);
  static const int _durationToleranceSec = 15;

  /// Scores a single [file] against a [callEvent].
  RecordingMatchResult score(RecordingFile file, CallEvent callEvent) {
    return scoreSignals(
      file: file,
      e164: callEvent.e164,
      startedAtMs: callEvent.startedAt,
      durationSec: callEvent.durationSec,
    );
  }

  /// Scores a single [file] against a system [CallLogEntry].
  RecordingMatchResult scoreCallLog(RecordingFile file, CallLogEntry entry) {
    return scoreSignals(
      file: file,
      e164: entry.e164,
      startedAtMs: entry.timestampMs,
      durationSec: entry.durationSec,
    );
  }

  /// Shared scoring from phone / time / duration signals.
  RecordingMatchResult scoreSignals({
    required RecordingFile file,
    required String e164,
    required int startedAtMs,
    required int durationSec,
  }) {
    double s = 0.0;
    final hasFileDuration = file.durationMs > 0;
    final timestampWeight =
        hasFileDuration ? _timestampWeight : _timestampWeightWithoutDuration;

    // Prefer call-end time: OEM recorders write the file when the call hangs up.
    final callEndMs = startedAtMs + (durationSec > 0 ? durationSec * 1000 : 0);
    final diffEnd = (file.lastModifiedMs - callEndMs).abs();
    final diffStart = (file.lastModifiedMs - startedAtMs).abs();
    final diffMs = diffEnd < diffStart ? diffEnd : diffStart;

    if (diffMs <= _timestampTolerance.inMilliseconds) {
      final ratio = 1.0 - (diffMs / _timestampTolerance.inMilliseconds);
      s += timestampWeight * ratio;
    }

    if (hasFileDuration) {
      final fileDurSec = file.durationMs ~/ 1000;
      final durDiff = (fileDurSec - durationSec).abs();
      if (durDiff <= _durationToleranceSec) {
        final ratio = 1.0 - (durDiff / _durationToleranceSec);
        s += _durationWeight * ratio;
      }
    }

    final digits = e164.replaceAll(RegExp(r'\D'), '');
    final last9 =
        digits.length >= 9 ? digits.substring(digits.length - 9) : digits;
    if (last9.isNotEmpty &&
        file.displayName.replaceAll(RegExp(r'\D'), '').contains(last9)) {
      s += _nameWeight;
    }

    return RecordingMatchResult(file: file, score: s.clamp(0.0, 1.0));
  }

  /// Finds the best-scoring file from [files] for [callEvent].
  ///
  /// Returns null if no file scores at or above the possible-match threshold.
  RecordingMatchResult? findBestMatch(
      List<RecordingFile> files, CallEvent callEvent) {
    return _bestOf(files, (f) => score(f, callEvent));
  }

  /// Finds the best-scoring file from [files] for a [CallLogEntry].
  ///
  /// [minScore] defaults to the possible-match threshold (0.60). Use a
  /// slightly lower value for unregistered preview-only matching.
  /// [excludeUris] skips files already attached to other calls.
  RecordingMatchResult? findBestMatchForCallLog(
    List<RecordingFile> files,
    CallLogEntry entry, {
    double minScore = 0.60,
    Set<String> excludeUris = const {},
  }) {
    final available = excludeUris.isEmpty
        ? files
        : files.where((f) => !excludeUris.contains(f.uri)).toList();
    return _bestOf(
      available,
      (f) => scoreCallLog(f, entry),
      minScore: minScore,
    );
  }

  /// For each unmatched [entries] item, pick the best unused file.
  ///
  /// Returns timestampMs → matched file. Used URIs (seed + newly chosen)
  /// are excluded so one file is never assigned twice.
  Map<int, RecordingFile> matchRemainingCalls({
    required List<CallLogEntry> entries,
    required List<RecordingFile> files,
    required Set<String> usedUris,
    double minScore = 0.50,
  }) {
    final used = {...usedUris};
    final out = <int, RecordingFile>{};
    // Newest first so recent name-prefixed files get first claim.
    final ordered = [...entries]
      ..sort((a, b) => b.timestampMs.compareTo(a.timestampMs));
    for (final entry in ordered) {
      final match = findBestMatchForCallLog(
        files,
        entry,
        minScore: minScore,
        excludeUris: used,
      );
      if (match == null) continue;
      out[entry.timestampMs] = match.file;
      used.add(match.file.uri);
    }
    return out;
  }

  RecordingMatchResult? _bestOf(
    List<RecordingFile> files,
    RecordingMatchResult Function(RecordingFile) scorer, {
    double minScore = 0.60,
  }) {
    if (files.isEmpty) return null;

    final results = files
        .map(scorer)
        .where((r) => r.score >= minScore)
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    return results.isNotEmpty ? results.first : null;
  }
}
