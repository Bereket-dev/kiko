import '../../core/pigeon/alarms_api.g.dart';

/// Sentinel returned by native when the user picks "Silent" in the ringtone picker.
const kAlarmSoundSilentSentinel = '__silent__';

// ─────────────────────────────────────────────────────────────────────────────
// SoundPickerService
// ─────────────────────────────────────────────────────────────────────────────
//
// Thin Dart wrapper around the Pigeon SoundPickerApiClient.
// ─────────────────────────────────────────────────────────────────────────────

class SoundPickerService {
  SoundPickerService({SoundPickerApiClient? client})
      : _client = client ?? SoundPickerApiClient();

  final SoundPickerApiClient _client;

  /// Opens the system ringtone / alarm picker.
  ///
  /// Returns a content:// URI, [kAlarmSoundSilentSentinel] for silent, or null
  /// if cancelled.
  Future<String?> pickRingtone({String? currentUri}) =>
      _client.pickSound(currentUri);

  /// Opens the system document picker for audio files (device music).
  Future<String?> pickMusic() => _client.pickMusic();

  /// Play a preview of [uri] through the device's alarm audio stream.
  /// Stops any currently playing preview first.
  /// Pass null to stop without starting a new one.
  Future<void> previewSound(String? uri) => _client.previewSound(uri);

  /// Stop any preview started by [previewSound].
  Future<void> stopPreview() => _client.stopPreview();
}
