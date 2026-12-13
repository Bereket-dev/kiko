// Pigeon IDL — Recording files via Storage Access Framework
// Dart host API: Dart calls → Kotlin

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(PigeonOptions(
  dartOut: 'lib/core/pigeon/recording_files_api.g.dart',
  kotlinOut:
      'android/app/src/main/kotlin/com/bereket/kiko/pigeon/RecordingFilesApi.kt',
  kotlinOptions: KotlinOptions(package: 'com.bereket.kiko.pigeon'),
))

/// Metadata for a single audio recording file.
class RecordingFile {
  /// Content URI (e.g. "content://…") or file URI of the recording.
  late String uri;

  /// Human-readable file name (without directory path).
  late String displayName;

  /// Duration of the audio in milliseconds.
  late int durationMs;

  /// File size in bytes.
  late int sizeBytes;

  /// Unix epoch milliseconds of the file's last-modified timestamp.
  late int lastModifiedMs;
}

@HostApi()
abstract class RecordingFilesApi {
  /// Persist the SAF folder [uri] returned by the system folder picker.
  ///
  /// Kotlin takes a persistable URI permission and stores the URI so it
  /// survives process death.
  void setRecordingsFolderUri(String uri);

  /// Open the system folder picker (SAF) so the user can grant access to
  /// their OEM call-recordings directory.
  ///
  /// Returns the persisted tree URI, or null if the user cancelled.
  @async
  String? pickRecordingsFolder();

  /// Return the currently configured SAF folder URI, or null.
  String? getRecordingsFolderUri();

  /// List call-recording audio files modified after [sinceTimestampMs].
  ///
  /// Discovers files via MediaStore across common OEM paths (e.g.
  /// Recordings/Call, MIUI call_recorder) and merges any user-selected
  /// SAF folder. Returns an empty list when nothing is found or audio
  /// permission is missing.
  @async
  List<RecordingFile> getRecordingsSince(int sinceTimestampMs);

  /// Copy an OEM/SAF recording into app-private locked storage for a lead.
  ///
  /// Files land under the app's internal `filesDir/lead_recordings/<leadId>/`
  /// directory — other apps cannot browse or delete them. Returns the
  /// absolute local file path, or null on failure.
  @async
  String? importRecordingToLeadStorage(
    String sourceUri,
    String leadId,
    String fileKey,
  );

  /// Delete the locked recordings directory for [leadId] (best-effort).
  void deleteLeadRecordings(String leadId);

  /// Open [uriOrPath] in an external audio player.
  ///
  /// Supports OEM `content://` URIs and app-private absolute paths (via
  /// FileProvider with a temporary read grant).
  @async
  void openRecording(String uriOrPath);
}
