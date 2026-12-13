import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/pigeon/recording_files_api.g.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RecordingPlaybackState
// ─────────────────────────────────────────────────────────────────────────────

@immutable
class RecordingPlaybackState {
  const RecordingPlaybackState({
    this.uri,
    this.playing = false,
    this.loading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.error,
  });

  /// Logical URI shown in the UI (OEM content:// or locked absolute path).
  final String? uri;
  final bool playing;
  final bool loading;
  final Duration position;
  final Duration duration;
  final String? error;

  bool isActive(String uri) => this.uri == uri;

  RecordingPlaybackState copyWith({
    String? uri,
    bool? playing,
    bool? loading,
    Duration? position,
    Duration? duration,
    String? error,
    bool clearUri = false,
    bool clearError = false,
  }) {
    return RecordingPlaybackState(
      uri: clearUri ? null : (uri ?? this.uri),
      playing: playing ?? this.playing,
      loading: loading ?? this.loading,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// RecordingPlaybackController
// ─────────────────────────────────────────────────────────────────────────────

class RecordingPlaybackController
    extends StateNotifier<RecordingPlaybackState> {
  RecordingPlaybackController({RecordingFilesApi? recordingsApi})
      : _recordings = recordingsApi ?? RecordingFilesApiClient(),
        super(const RecordingPlaybackState()) {
    _init();
  }

  final RecordingFilesApi _recordings;
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<PlayerState>? _stateSub;
  bool _sessionReady = false;
  String? _loadedLogicalUri;
  String? _loadedFilePath;
  int _playGeneration = 0;

  Future<void> _init() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(
        const AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playback,
          avAudioSessionMode: AVAudioSessionMode.spokenAudio,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.duckOthers,
          androidAudioAttributes: AndroidAudioAttributes(
            contentType: AndroidAudioContentType.speech,
            usage: AndroidAudioUsage.media,
          ),
          androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
          androidWillPauseWhenDucked: true,
        ),
      );
      _sessionReady = true;
    } catch (e) {
      debugPrint('AudioSession configure failed: $e');
    }

    _posSub = _player.positionStream.listen((pos) {
      if (!mounted) return;
      // Skip noisy updates while still resolving/loading a new source.
      if (state.loading) return;
      state = state.copyWith(position: pos);
    });
    _durSub = _player.durationStream.listen((dur) {
      if (!mounted || dur == null) return;
      state = state.copyWith(duration: dur);
    });
    _stateSub = _player.playerStateStream.listen((ps) {
      if (!mounted) return;
      final loading = ps.processingState == ProcessingState.loading ||
          ps.processingState == ProcessingState.buffering;
      state = state.copyWith(
        playing: ps.playing,
        loading: loading && state.uri != null,
      );
      if (ps.processingState == ProcessingState.completed) {
        unawaited(_onCompleted());
      }
    });
  }

  Future<void> _onCompleted() async {
    try {
      await _player.seek(Duration.zero);
      await _player.pause();
    } catch (_) {}
    if (!mounted) return;
    state = state.copyWith(playing: false, position: Duration.zero);
  }

  /// Play [uri] in-app. If the same URI is already loaded, toggles pause/play.
  Future<void> toggle(String uri) async {
    if (state.uri == uri && _loadedLogicalUri == uri && !state.loading) {
      if (state.playing) {
        state = state.copyWith(playing: false);
        await pause();
      } else {
        state = state.copyWith(playing: true, clearError: true);
        await play();
      }
      return;
    }
    await playUri(uri);
  }

  Future<void> playUri(String uri) async {
    final gen = ++_playGeneration;
    state = state.copyWith(
      uri: uri,
      loading: true,
      playing: false,
      position: Duration.zero,
      duration: Duration.zero,
      clearError: true,
    );
    try {
      if (!_sessionReady) {
        try {
          final session = await AudioSession.instance;
          await session.configure(const AudioSessionConfiguration.speech());
          _sessionReady = true;
        } catch (_) {}
      }

      final path = await _resolvePlayablePath(uri);
      if (!mounted || gen != _playGeneration) return;

      // Stop previous source cleanly so UI doesn't stick on a stale buffer.
      try {
        await _player.stop();
      } catch (_) {}

      final duration = await _player.setFilePath(path);
      if (!mounted || gen != _playGeneration) return;

      _loadedLogicalUri = uri;
      _loadedFilePath = path;

      // Required on Android so ExoPlayer can take audio focus after configure.
      try {
        final session = await AudioSession.instance;
        await session.setActive(true);
      } catch (_) {}

      state = state.copyWith(
        loading: false,
        playing: true,
        duration: duration ?? _player.duration ?? Duration.zero,
        position: Duration.zero,
      );
      await _player.play();
      if (!mounted || gen != _playGeneration) return;
      state = state.copyWith(
        playing: _player.playing,
        duration: _player.duration ?? state.duration,
      );
    } catch (e) {
      if (!mounted || gen != _playGeneration) return;
      _loadedLogicalUri = null;
      _loadedFilePath = null;
      final missingPlugin = e.toString().contains('MissingPluginException');
      state = state.copyWith(
        loading: false,
        playing: false,
        error: missingPlugin
            ? 'Restart the app to enable playback'
            : 'Could not play recording',
      );
      debugPrint('playUri failed for $uri: $e');
    }
  }

  Future<void> play() async {
    try {
      await _player.play();
      if (!mounted) return;
      state = state.copyWith(playing: true, clearError: true);
    } catch (e) {
      debugPrint('play failed: $e');
      if (!mounted) return;
      state = state.copyWith(playing: false, error: 'Could not play recording');
    }
  }

  Future<void> pause() async {
    try {
      await _player.pause();
      if (!mounted) return;
      state = state.copyWith(playing: false);
    } catch (e) {
      debugPrint('pause failed: $e');
    }
  }

  Future<void> stop() async {
    _playGeneration++;
    try {
      await _player.stop();
    } catch (_) {}
    _loadedLogicalUri = null;
    _loadedFilePath = null;
    if (!mounted) return;
    state = const RecordingPlaybackState();
  }

  Future<void> seek(Duration position) async {
    try {
      final total = state.duration;
      final clamped = total > Duration.zero && position > total ? total : position;
      if (clamped < Duration.zero) {
        await _player.seek(Duration.zero);
      } else {
        await _player.seek(clamped);
      }
      if (!mounted) return;
      state = state.copyWith(position: clamped < Duration.zero ? Duration.zero : clamped);
    } catch (e) {
      debugPrint('seek failed: $e');
    }
  }

  /// Absolute paths play directly; OEM `content://` is copied into a private
  /// playback cache so just_audio can use a real file path.
  Future<String> _resolvePlayablePath(String uriOrPath) async {
    if (uriOrPath.startsWith('/')) return uriOrPath;
    if (uriOrPath.startsWith('file://')) {
      return Uri.parse(uriOrPath).toFilePath();
    }

    if (_loadedLogicalUri == uriOrPath &&
        _loadedFilePath != null &&
        _loadedFilePath!.isNotEmpty) {
      return _loadedFilePath!;
    }

    final key = 'play_${_shortHash(uriOrPath)}';
    final path = await _recordings.importRecordingToLeadStorage(
      uriOrPath,
      '_playback',
      key,
    );
    if (path == null || path.isEmpty) {
      throw StateError('Could not materialize recording for playback');
    }
    return path;
  }

  String _shortHash(String input) {
    var hash = 0;
    for (final code in input.codeUnits) {
      hash = 0x1fffffff & (hash + code);
      hash = 0x1fffffff & (hash + ((0x0007ffff & hash) << 10));
      hash ^= hash >> 6;
    }
    hash = 0x1fffffff & (hash + ((0x03ffffff & hash) << 3));
    hash ^= hash >> 11;
    return (hash & 0xfffff).toRadixString(16).padLeft(5, '0');
  }

  @override
  void dispose() {
    unawaited(_posSub?.cancel());
    unawaited(_durSub?.cancel());
    unawaited(_stateSub?.cancel());
    unawaited(_player.dispose());
    super.dispose();
  }
}

final recordingPlaybackProvider = StateNotifierProvider<
    RecordingPlaybackController, RecordingPlaybackState>((ref) {
  final controller = RecordingPlaybackController();
  ref.onDispose(controller.dispose);
  return controller;
});

String formatPlaybackClock(Duration d) {
  final total = d.inSeconds;
  final m = (total ~/ 60).toString().padLeft(2, '0');
  final s = (total % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Missed / unanswered calls have nothing useful to attach.
bool callSupportsRecordingAttach(String callType, int durationSec) {
  final type = callType.toUpperCase();
  if (type == 'MISSED') return false;
  if (durationSec <= 0) return false;
  return true;
}
