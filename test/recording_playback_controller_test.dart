import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/features/calls/recording_playback_controller.dart';

void main() {
  group('RecordingPlaybackState', () {
    test('isActive only for the current uri', () {
      const idle = RecordingPlaybackState();
      expect(idle.isActive('a'), isFalse);

      const active = RecordingPlaybackState(uri: 'content://rec/1');
      expect(active.isActive('content://rec/1'), isTrue);
      expect(active.isActive('content://rec/2'), isFalse);
    });

    test('copyWith can clear uri and error', () {
      const state = RecordingPlaybackState(
        uri: 'file:///tmp/a.m4a',
        playing: true,
        error: 'boom',
      );
      final cleared = state.copyWith(clearUri: true, clearError: true);
      expect(cleared.uri, isNull);
      expect(cleared.error, isNull);
      expect(cleared.playing, isTrue);
    });
  });

  group('formatPlaybackClock', () {
    test('pads mm:ss', () {
      expect(formatPlaybackClock(Duration.zero), '00:00');
      expect(formatPlaybackClock(const Duration(seconds: 5)), '00:05');
      expect(formatPlaybackClock(const Duration(minutes: 3, seconds: 9)), '03:09');
      expect(
        formatPlaybackClock(const Duration(minutes: 12, seconds: 0)),
        '12:00',
      );
    });
  });

  group('callSupportsRecordingAttach', () {
    test('hides attach for missed and unanswered', () {
      expect(callSupportsRecordingAttach('MISSED', 0), isFalse);
      expect(callSupportsRecordingAttach('MISSED', 12), isFalse);
      expect(callSupportsRecordingAttach('INCOMING', 0), isFalse);
      expect(callSupportsRecordingAttach('OUTGOING', 0), isFalse);
      expect(callSupportsRecordingAttach('INCOMING', 15), isTrue);
      expect(callSupportsRecordingAttach('OUTGOING', 3), isTrue);
    });
  });
}
