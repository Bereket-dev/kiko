import 'package:flutter_test/flutter_test.dart';
import 'package:kiko/core/db/database.dart';
import 'package:kiko/core/pigeon/recording_files_api.g.dart';
import 'package:kiko/features/calls/lead_recording_archive_service.dart';

void main() {
  group('LeadRecordingArchiveService helpers', () {
    test('isLockedUri detects absolute and lead_recordings paths', () {
      expect(
        LeadRecordingArchiveService.isLockedUri(
          '/data/user/0/com.bereket.kiko/files/lead_recordings/abc/1.m4a',
        ),
        isTrue,
      );
      expect(
        LeadRecordingArchiveService.isLockedUri(
          'content://media/external/audio/media/42',
        ),
        isFalse,
      );
      expect(
        LeadRecordingArchiveService.isLockedUri(
          'file:///something/lead_recordings/x.m4a',
        ),
        isTrue,
      );
    });

    test('preferLocked returns locked copy when present', () {
      final oem = CallRecording(
        id: 1,
        callEventId: 10,
        uri: 'content://media/external/audio/media/42',
        displayName: 'oem.m4a',
        durationMs: 1000,
        sizeBytes: 100,
        isManuallyAttached: false,
        createdAt: 1,
      );
      final locked = CallRecording(
        id: 2,
        callEventId: 10,
        uri: '/data/data/com.bereket.kiko/files/lead_recordings/L1/rec.m4a',
        displayName: 'oem.m4a',
        durationMs: 1000,
        sizeBytes: 100,
        isManuallyAttached: false,
        createdAt: 2,
      );

      expect(
        LeadRecordingArchiveService.preferLocked([oem, locked])?.id,
        locked.id,
      );
      expect(
        LeadRecordingArchiveService.preferLocked([oem])?.id,
        oem.id,
      );
      expect(LeadRecordingArchiveService.preferLocked(const []), isNull);
    });
  });

  test('RecordingFile model still constructs for archive wiring', () {
    final file = RecordingFile(
      uri: 'content://x',
      displayName: 'a.m4a',
      durationMs: 1000,
      sizeBytes: 10,
      lastModifiedMs: 1,
    );
    expect(file.uri, 'content://x');
  });
}
