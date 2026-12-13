import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/core/pigeon/call_log_api.g.dart';
import 'package:kiko/core/pigeon/recording_files_api.g.dart';
import 'package:kiko/features/calls/recording_match_engine.dart';

void main() {
  const engine = RecordingMatchEngine();

  CallLogEntry call({
    required int startedAtMs,
    required int durationSec,
    String e164 = '+251911223344',
  }) {
    return CallLogEntry(
      e164: e164,
      timestampMs: startedAtMs,
      durationSec: durationSec,
      callType: 'outgoing',
    );
  }

  RecordingFile file({
    required int lastModifiedMs,
    required int durationMs,
    String displayName = 'call_recording.m4a',
  }) {
    return RecordingFile(
      uri: 'content://media/external/audio/media/1',
      displayName: displayName,
      durationMs: durationMs,
      sizeBytes: 1000,
      lastModifiedMs: lastModifiedMs,
    );
  }

  test('matches by call-end time and duration', () {
    final started = 1_700_000_000_000;
    final durationSec = 90;
    final entry = call(startedAtMs: started, durationSec: durationSec);
    final recording = file(
      lastModifiedMs: started + durationSec * 1000,
      durationMs: durationSec * 1000,
    );

    final match = engine.findBestMatchForCallLog([recording], entry);
    expect(match, isNotNull);
    expect(match!.score, greaterThanOrEqualTo(0.60));
  });

  test('matches tight timestamp when file duration is unknown', () {
    final started = 1_700_000_000_000;
    final durationSec = 60;
    final entry = call(startedAtMs: started, durationSec: durationSec);
    final recording = file(
      lastModifiedMs: started + durationSec * 1000 + 5_000,
      durationMs: 0,
    );

    final match = engine.findBestMatchForCallLog([recording], entry);
    expect(match, isNotNull);
    expect(match!.isPossibleMatch, isTrue);
  });

  test('boosts score when filename contains phone digits', () {
    final started = 1_700_000_000_000;
    final entry = call(startedAtMs: started, durationSec: 30);
    final recording = file(
      lastModifiedMs: started + 30_000,
      durationMs: 30_000,
      displayName: 'Call_911223344_2024.m4a',
    );

    final result = engine.scoreCallLog(recording, entry);
    expect(result.score, greaterThanOrEqualTo(0.85));
    expect(result.isAutoMatch, isTrue);
  });

  test('ignores files far from the call window', () {
    final started = 1_700_000_000_000;
    final entry = call(startedAtMs: started, durationSec: 30);
    final recording = file(
      lastModifiedMs: started + const Duration(hours: 2).inMilliseconds,
      durationMs: 30_000,
    );

    expect(engine.findBestMatchForCallLog([recording], entry), isNull);
  });
}
