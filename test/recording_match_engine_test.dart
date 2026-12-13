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

  test('findBestMatchForCallLog skips excludeUris', () {
    final started = 1_700_000_000_000;
    final entry = call(startedAtMs: started, durationSec: 45);
    final used = RecordingFile(
      uri: 'content://media/used',
      displayName: 'Call_911223344_a.m4a',
      durationMs: 45_000,
      sizeBytes: 1000,
      lastModifiedMs: started + 45_000,
    );
    final other = RecordingFile(
      uri: 'content://media/other',
      displayName: 'Call_911223344_b.m4a',
      durationMs: 45_000,
      sizeBytes: 1000,
      lastModifiedMs: started + 45_000 + 2_000,
    );

    final withoutExclude =
        engine.findBestMatchForCallLog([used, other], entry);
    expect(withoutExclude?.file.uri, used.uri);

    final withExclude = engine.findBestMatchForCallLog(
      [used, other],
      entry,
      excludeUris: {used.uri},
    );
    expect(withExclude?.file.uri, other.uri);
  });

  test('matchRemainingCalls never reuses a URI', () {
    final t1 = 1_700_000_000_000;
    final t2 = t1 - const Duration(hours: 2).inMilliseconds;
    final calls = [
      call(startedAtMs: t1, durationSec: 40),
      call(startedAtMs: t2, durationSec: 55),
    ];
    final f1 = RecordingFile(
      uri: 'content://media/1',
      displayName: 'Call_911223344_1.m4a',
      durationMs: 40_000,
      sizeBytes: 1000,
      lastModifiedMs: t1 + 40_000,
    );
    final f2 = RecordingFile(
      uri: 'content://media/2',
      displayName: 'Call_911223344_2.m4a',
      durationMs: 55_000,
      sizeBytes: 1000,
      lastModifiedMs: t2 + 55_000,
    );

    final both = engine.matchRemainingCalls(
      entries: calls,
      files: [f1, f2],
      usedUris: const {},
      minScore: 0.50,
    );
    expect(both.length, 2);
    expect(both.values.map((f) => f.uri).toSet(), {f1.uri, f2.uri});

    // After manual attach of f1 to the newer call, rematch older only — f1 stays excluded.
    final rematch = engine.matchRemainingCalls(
      entries: [calls[1]],
      files: [f1, f2],
      usedUris: {f1.uri},
      minScore: 0.50,
    );
    expect(rematch[t2]?.uri, f2.uri);
    expect(rematch.values.map((f) => f.uri), isNot(contains(f1.uri)));
  });
}
