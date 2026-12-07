import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';

@immutable
class PlayerPlaybackState {
  const PlayerPlaybackState({
    this.position = Duration.zero,
    this.duration = const Duration(minutes: 48),
    this.isPlaying = false,
    this.isBuffering = false,
    this.rate = 1.0,
    this.aspectMode = 'Fit',
    this.volumeBoostPercent = 100,
    this.audioDelaySec = 0.0,
    this.subtitleDelaySec = 0.0,
    this.activeAudioTrackId = 'track-1',
    this.activeSubtitleTrackId = 'sub-en',
    this.hasError = false,
    this.errorMessage,
  });

  final Duration position;
  final Duration duration;
  final bool isPlaying;
  final bool isBuffering;
  final double rate;
  final String aspectMode;
  final int volumeBoostPercent;
  final double audioDelaySec;
  final double subtitleDelaySec;
  final String activeAudioTrackId;
  final String activeSubtitleTrackId;
  final bool hasError;
  final String? errorMessage;

  PlayerPlaybackState copyWith({
    Duration? position,
    Duration? duration,
    bool? isPlaying,
    bool? isBuffering,
    double? rate,
    String? aspectMode,
    int? volumeBoostPercent,
    double? audioDelaySec,
    double? subtitleDelaySec,
    String? activeAudioTrackId,
    String? activeSubtitleTrackId,
    bool? hasError,
    String? errorMessage,
  }) {
    return PlayerPlaybackState(
      position: position ?? this.position,
      duration: duration ?? this.duration,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      rate: rate ?? this.rate,
      aspectMode: aspectMode ?? this.aspectMode,
      volumeBoostPercent: volumeBoostPercent ?? this.volumeBoostPercent,
      audioDelaySec: audioDelaySec ?? this.audioDelaySec,
      subtitleDelaySec: subtitleDelaySec ?? this.subtitleDelaySec,
      activeAudioTrackId: activeAudioTrackId ?? this.activeAudioTrackId,
      activeSubtitleTrackId:
          activeSubtitleTrackId ?? this.activeSubtitleTrackId,
      hasError: hasError ?? this.hasError,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

/// Abstract video engine so tests never load native libmpv FFI libraries.
abstract class VideoPlayerEngine {
  Stream<PlayerPlaybackState> get stateStream;
  PlayerPlaybackState get currentState;

  Future<void> open(Uri sourceUri, {Map<String, String> headers = const {}});
  Future<void> play();
  Future<void> pause();
  Future<void> playOrPause();
  Future<void> seek(Duration position);
  Future<void> setRate(double rate);
  Future<void> setVolumeBoost(int percent);
  void setAspectMode(String mode);
  void setAudioDelay(double seconds);
  void setSubtitleDelay(double seconds);
  Future<void> selectAudioTrack(String trackId);
  Future<void> selectSubtitleTrack(String trackId);
  Widget buildVideoSurface({required BoxFit fit});
  Future<void> dispose();
}

/// Production libmpv / media_kit implementation.
class MediaKitVideoPlayerEngine implements VideoPlayerEngine {
  MediaKitVideoPlayerEngine()
    : _player = Player(),
      _state = const PlayerPlaybackState() {
    _videoController = VideoController(_player);
    _subs.addAll([
      _player.stream.position.listen((p) {
        _emit(_state.copyWith(position: p));
      }),
      _player.stream.duration.listen((d) {
        if (d > Duration.zero) _emit(_state.copyWith(duration: d));
      }),
      _player.stream.playing.listen((playing) {
        _emit(_state.copyWith(isPlaying: playing));
      }),
      _player.stream.buffering.listen((buffering) {
        _emit(_state.copyWith(isBuffering: buffering));
      }),
      _player.stream.error.listen((msg) {
        if (msg.isNotEmpty) {
          PrisvaLogger.error('Player', 'libmpv stream error: $msg');
          _emit(_state.copyWith(hasError: true, errorMessage: msg));
        }
      }),
    ]);
  }

  final Player _player;
  late final VideoController _videoController;
  final List<StreamSubscription<dynamic>> _subs = [];
  final _broadcast = StreamController<PlayerPlaybackState>.broadcast();
  PlayerPlaybackState _state;

  void _emit(PlayerPlaybackState next) {
    _state = next;
    if (!_broadcast.isClosed) _broadcast.add(next);
  }

  @override
  PlayerPlaybackState get currentState => _state;

  @override
  Stream<PlayerPlaybackState> get stateStream => _broadcast.stream;

  @override
  Future<void> open(
    Uri sourceUri, {
    Map<String, String> headers = const {},
  }) async {
    _emit(_state.copyWith(isBuffering: true, hasError: false));
    try {
      await _player.open(
        Media(
          sourceUri.toString(),
          httpHeaders: headers.isEmpty ? null : headers,
        ),
      );
      _emit(_state.copyWith(isBuffering: false, isPlaying: true));
    } catch (e) {
      PrisvaLogger.error('Player', 'Failed to open $sourceUri', e);
      _emit(
        _state.copyWith(
          isBuffering: false,
          hasError: true,
          errorMessage: 'Unable to open media stream.',
        ),
      );
    }
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> playOrPause() => _player.playOrPause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setRate(double rate) async {
    await _player.setRate(rate);
    _emit(_state.copyWith(rate: rate));
  }

  @override
  Future<void> setVolumeBoost(int percent) async {
    final clamped = percent.clamp(0, 200);
    await _player.setVolume(clamped.toDouble());
    _emit(_state.copyWith(volumeBoostPercent: clamped));
  }

  @override
  void setAspectMode(String mode) {
    _emit(_state.copyWith(aspectMode: mode));
  }

  @override
  void setAudioDelay(double seconds) {
    _emit(_state.copyWith(audioDelaySec: seconds));
  }

  @override
  void setSubtitleDelay(double seconds) {
    _emit(_state.copyWith(subtitleDelaySec: seconds));
  }

  @override
  Future<void> selectAudioTrack(String trackId) async {
    _emit(_state.copyWith(activeAudioTrackId: trackId));
  }

  @override
  Future<void> selectSubtitleTrack(String trackId) async {
    _emit(_state.copyWith(activeSubtitleTrackId: trackId));
  }

  @override
  Widget buildVideoSurface({required BoxFit fit}) {
    return Video(
      controller: _videoController,
      controls: (_) => const SizedBox.shrink(),
      fit: fit,
    );
  }

  @override
  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    await _player.dispose();
    await _broadcast.close();
  }
}

/// Zero-FFI mock player for headless widget & golden tests.
class FakeVideoPlayerEngine implements VideoPlayerEngine {
  FakeVideoPlayerEngine({this.initialPlaying = true})
    : _state = PlayerPlaybackState(
        position: const Duration(minutes: 14, seconds: 20),
        duration: const Duration(minutes: 48, seconds: 10),
        isPlaying: initialPlaying,
      );

  final bool initialPlaying;
  final _broadcast = StreamController<PlayerPlaybackState>.broadcast();
  PlayerPlaybackState _state;

  void _emit(PlayerPlaybackState next) {
    _state = next;
    if (!_broadcast.isClosed) _broadcast.add(next);
  }

  @override
  PlayerPlaybackState get currentState => _state;

  @override
  Stream<PlayerPlaybackState> get stateStream => _broadcast.stream;

  @override
  Future<void> open(
    Uri sourceUri, {
    Map<String, String> headers = const {},
  }) async {
    _emit(_state.copyWith(isPlaying: true, isBuffering: false));
  }

  @override
  Future<void> play() async => _emit(_state.copyWith(isPlaying: true));

  @override
  Future<void> pause() async => _emit(_state.copyWith(isPlaying: false));

  @override
  Future<void> playOrPause() async =>
      _emit(_state.copyWith(isPlaying: !_state.isPlaying));

  @override
  Future<void> seek(Duration position) async {
    final clamped = position < Duration.zero
        ? Duration.zero
        : (position > _state.duration ? _state.duration : position);
    _emit(_state.copyWith(position: clamped));
  }

  @override
  Future<void> setRate(double rate) async => _emit(_state.copyWith(rate: rate));

  @override
  Future<void> setVolumeBoost(int percent) async =>
      _emit(_state.copyWith(volumeBoostPercent: percent.clamp(0, 200)));

  @override
  void setAspectMode(String mode) => _emit(_state.copyWith(aspectMode: mode));

  @override
  void setAudioDelay(double seconds) =>
      _emit(_state.copyWith(audioDelaySec: seconds));

  @override
  void setSubtitleDelay(double seconds) =>
      _emit(_state.copyWith(subtitleDelaySec: seconds));

  @override
  Future<void> selectAudioTrack(String trackId) async =>
      _emit(_state.copyWith(activeAudioTrackId: trackId));

  @override
  Future<void> selectSubtitleTrack(String trackId) async =>
      _emit(_state.copyWith(activeSubtitleTrackId: trackId));

  @override
  Widget buildVideoSurface({required BoxFit fit}) {
    return Builder(
      builder: (context) {
        final tokens = context.tokens;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              colors: [
                tokens.accentPrimary.withValues(alpha: 0.14),
                tokens.canvas,
              ],
            ),
          ),
          child: Center(
            child: Icon(
              _state.isPlaying
                  ? Icons.movie_creation_outlined
                  : Icons.pause_circle_outline_rounded,
              size: 44,
              color: tokens.heroTextSecondary.withValues(alpha: 0.35),
            ),
          ),
        );
      },
    );
  }

  @override
  Future<void> dispose() async {
    await _broadcast.close();
  }
}

typedef VideoPlayerEngineFactory = VideoPlayerEngine Function();

final videoPlayerEngineFactoryProvider = Provider<VideoPlayerEngineFactory>((
  ref,
) {
  return MediaKitVideoPlayerEngine.new;
});
