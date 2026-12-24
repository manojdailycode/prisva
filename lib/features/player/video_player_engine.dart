import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

@immutable
class PlayerAudioTrackInfo {
  const PlayerAudioTrackInfo({
    required this.id,
    required this.label,
    this.language,
    this.channels,
  });

  final String id;
  final String label;
  final String? language;
  final String? channels;
}

@immutable
class PlayerSubtitleTrackInfo {
  const PlayerSubtitleTrackInfo({
    required this.id,
    required this.label,
    this.language,
    this.isExternal = false,
  });

  final String id;
  final String label;
  final String? language;
  final bool isExternal;
}

@immutable
class PlayerPlaybackState {
  const PlayerPlaybackState({
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.isPlaying = false,
    this.isBuffering = false,
    this.rate = 1.0,
    this.aspectMode = 'Fit',
    this.volumeBoostPercent = 100,
    this.audioDelaySec = 0.0,
    this.subtitleDelaySec = 0.0,
    this.activeAudioTrackId = 'auto',
    this.activeSubtitleTrackId = 'auto',
    this.audioTracks = const [],
    this.subtitleTracks = const [],
    this.chapters = const [],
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
  final List<PlayerAudioTrackInfo> audioTracks;
  final List<PlayerSubtitleTrackInfo> subtitleTracks;
  final List<PlayerChapter> chapters;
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
    List<PlayerAudioTrackInfo>? audioTracks,
    List<PlayerSubtitleTrackInfo>? subtitleTracks,
    List<PlayerChapter>? chapters,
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
      audioTracks: audioTracks ?? this.audioTracks,
      subtitleTracks: subtitleTracks ?? this.subtitleTracks,
      chapters: chapters ?? this.chapters,
      hasError: hasError ?? this.hasError,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

/// Abstract video engine so tests never load native libmpv FFI libraries.
abstract class VideoPlayerEngine {
  Stream<PlayerPlaybackState> get stateStream;
  PlayerPlaybackState get currentState;

  Future<void> open(
    Uri sourceUri, {
    Map<String, String> headers = const {},
    List<SubtitleOption> externalSubtitles = const [],
    Duration? initialPosition,
  });
  Future<void> applyPreferences(PlayerPreferencesState prefs);
  Future<void> play();
  Future<void> pause();
  Future<void> playOrPause();
  Future<void> seek(Duration position);
  Future<void> setRate(double rate);
  Future<void> setVolumeBoost(int percent);
  void setAspectMode(String mode);
  void setAudioDelay(double seconds);
  void setSubtitleDelay(double seconds);
  Future<void> setSharpenMode(String mode);
  Future<void> selectAudioTrack(String trackId);
  Future<void> selectSubtitleTrack(String trackId);
  Future<void> loadExternalSubtitle(String pathOrUri, {String? title});
  Widget buildVideoSurface({required BoxFit fit});
  Future<void> dispose();
}

/// Production libmpv / media_kit implementation.
class MediaKitVideoPlayerEngine implements VideoPlayerEngine {
  MediaKitVideoPlayerEngine()
    : _player = Player(),
      _state = const PlayerPlaybackState() {
    _videoController = VideoController(_player);
    unawaited(_setMpvProperty('volume-max', '200'));
    _subs.addAll([
      _player.stream.position.listen((p) {
        _emit(_state.copyWith(position: p));
      }),
      _player.stream.duration.listen((d) {
        if (d > Duration.zero) {
          _emit(_state.copyWith(duration: d));
          _applyPendingSeekIfReady(d);
          if (!_chaptersLoaded) {
            _chaptersLoaded = true;
            unawaited(_loadMpvChapters());
          }
        }
      }),
      _player.stream.playing.listen((playing) {
        _emit(_state.copyWith(isPlaying: playing));
      }),
      _player.stream.buffering.listen((buffering) {
        _emit(_state.copyWith(isBuffering: buffering));
      }),
      _player.stream.tracks.listen(_handleTracksChanged),
      _player.stream.track.listen(_handleActiveTrackChanged),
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
  PlayerPreferencesState? _prefs;
  Duration? _pendingInitialPosition;
  bool _chaptersLoaded = false;
  bool _appliedPreferredTracks = false;
  List<AudioTrack> _rawAudioTracks = const [];
  List<SubtitleTrack> _rawSubtitleTracks = const [];

  void _emit(PlayerPlaybackState next) {
    _state = next;
    if (!_broadcast.isClosed) _broadcast.add(next);
  }

  Future<void> _setMpvProperty(String key, String value) async {
    try {
      final platform = _player.platform;
      if (platform is NativePlayer) {
        await platform.setProperty(key, value);
      }
    } catch (e) {
      PrisvaLogger.log('Player', 'mpv property $key skipped: $e');
    }
  }

  Future<void> _loadMpvChapters() async {
    try {
      final platform = _player.platform;
      if (platform is! NativePlayer) return;
      final raw = await platform.getProperty('chapter-list');
      if (raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final parsed = <PlayerChapter>[];
      for (var i = 0; i < decoded.length; i++) {
        final item = decoded[i];
        if (item is! Map) continue;
        final timeNum = item['time'];
        final sec = timeNum is num
            ? timeNum.toDouble()
            : double.tryParse('$timeNum');
        if (sec == null || !sec.isFinite || sec < 0) continue;
        final title = (item['title'] ?? '').toString().trim();
        parsed.add(
          PlayerChapter(
            title: title.isEmpty ? 'Chapter ${i + 1}' : title,
            timestamp: Duration(milliseconds: (sec * 1000).round()),
          ),
        );
      }
      if (parsed.isNotEmpty) {
        _emit(_state.copyWith(chapters: parsed));
      }
    } catch (_) {}
  }

  void _applyPendingSeekIfReady(Duration dur) {
    final target = _pendingInitialPosition;
    if (target == null) return;
    _pendingInitialPosition = null;
    if (target > const Duration(seconds: 5) &&
        target < dur - const Duration(seconds: 15)) {
      unawaited(_player.seek(target));
    }
  }

  void _handleTracksChanged(Tracks tracks) {
    _rawAudioTracks = tracks.audio
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();
    _rawSubtitleTracks = tracks.subtitle
        .where((t) => t.id != 'auto' && t.id != 'no')
        .toList();

    final mappedAudio = _rawAudioTracks.map((t) {
      final parts = <String>[
        if ((t.title ?? '').trim().isNotEmpty) t.title!.trim(),
        if ((t.language ?? '').trim().isNotEmpty)
          t.language!.trim().toUpperCase(),
        if ((t.channels ?? '').trim().isNotEmpty) t.channels!.trim(),
        if ((t.codec ?? '').trim().isNotEmpty) t.codec!.trim().toUpperCase(),
      ];
      return PlayerAudioTrackInfo(
        id: t.id,
        label: parts.isEmpty ? 'Audio Track ${t.id}' : parts.join(' · '),
        language: t.language,
        channels: t.channels,
      );
    }).toList();

    final mappedSubs = _rawSubtitleTracks.map((t) {
      final parts = <String>[
        if ((t.title ?? '').trim().isNotEmpty) t.title!.trim(),
        if ((t.language ?? '').trim().isNotEmpty)
          t.language!.trim().toUpperCase(),
        if ((t.codec ?? '').trim().isNotEmpty) t.codec!.trim().toUpperCase(),
      ];
      return PlayerSubtitleTrackInfo(
        id: t.id,
        label: parts.isEmpty ? 'Subtitle ${t.id}' : parts.join(' · '),
        language: t.language,
        isExternal: t.uri,
      );
    }).toList();

    _emit(
      _state.copyWith(audioTracks: mappedAudio, subtitleTracks: mappedSubs),
    );

    if (!_appliedPreferredTracks &&
        (_rawAudioTracks.isNotEmpty || _rawSubtitleTracks.isNotEmpty)) {
      _appliedPreferredTracks = true;
      _autoSelectPreferredTracks();
    }
  }

  void _handleActiveTrackChanged(Track track) {
    _emit(
      _state.copyWith(
        activeAudioTrackId: track.audio.id,
        activeSubtitleTrackId: track.subtitle.id == 'no'
            ? 'sub-off'
            : track.subtitle.id,
      ),
    );
  }

  void _autoSelectPreferredTracks() {
    final prefs = _prefs;
    if (prefs == null) return;
    final audioNeedle = prefs.preferredAudio.toLowerCase();
    for (final t in _rawAudioTracks) {
      final hay = '${t.title ?? ''} ${t.language ?? ''}'.toLowerCase();
      if ((audioNeedle.contains('japanese') &&
              (hay.contains('jpn') ||
                  hay.contains('ja') ||
                  hay.contains('jap'))) ||
          (audioNeedle.contains('english') &&
              (hay.contains('eng') || hay.contains('en'))) ||
          (audioNeedle.contains('hindi') &&
              (hay.contains('hin') || hay.contains('hi')))) {
        unawaited(_player.setAudioTrack(t));
        break;
      }
    }

    final subNeedle = prefs.preferredSubtitle.toLowerCase();
    if (subNeedle == 'off' || subNeedle == 'none') {
      unawaited(_player.setSubtitleTrack(SubtitleTrack.no()));
      return;
    }
    for (final t in _rawSubtitleTracks) {
      final hay = '${t.title ?? ''} ${t.language ?? ''}'.toLowerCase();
      if ((subNeedle.contains('english') &&
              (hay.contains('eng') || hay.contains('en'))) ||
          (subNeedle.contains('spanish') &&
              (hay.contains('spa') || hay.contains('es')))) {
        unawaited(_player.setSubtitleTrack(t));
        break;
      }
    }
  }

  @override
  PlayerPlaybackState get currentState => _state;

  @override
  Stream<PlayerPlaybackState> get stateStream => _broadcast.stream;

  @override
  Future<void> applyPreferences(PlayerPreferencesState prefs) async {
    _prefs = prefs;
    await _setMpvProperty('hwdec', prefs.hardwareDecoding ? 'auto-safe' : 'no');
    await _setMpvProperty('sub-font-size', '${prefs.subtitleFontSize.round()}');
    await _setMpvProperty(
      'sub-border-size',
      prefs.subtitleOutline ? '2.4' : '0',
    );
    final alpha = (prefs.subtitleBgOpacity.clamp(0.0, 1.0) * 255)
        .round()
        .toRadixString(16)
        .padLeft(2, '0');
    await _setMpvProperty('sub-back-color', '#${alpha}000000');
  }

  @override
  Future<void> open(
    Uri sourceUri, {
    Map<String, String> headers = const {},
    List<SubtitleOption> externalSubtitles = const [],
    Duration? initialPosition,
  }) async {
    _pendingInitialPosition = initialPosition;
    _chaptersLoaded = false;
    _appliedPreferredTracks = false;
    _emit(
      _state.copyWith(
        isBuffering: true,
        hasError: false,
        audioTracks: const [],
        subtitleTracks: const [],
        chapters: const [],
      ),
    );
    try {
      final target = sourceUri.scheme.toLowerCase() == 'file'
          ? sourceUri.toFilePath()
          : sourceUri.toString();
      await _player.open(
        Media(target, httpHeaders: headers.isEmpty ? null : headers),
      );
      if (externalSubtitles.isNotEmpty) {
        for (var i = 0; i < externalSubtitles.length; i++) {
          final sub = externalSubtitles[i];
          final subUrl = sub.url?.trim() ?? '';
          if (subUrl.isEmpty) continue;
          if (i == 0) {
            await _player.setSubtitleTrack(
              SubtitleTrack.uri(
                subUrl,
                title: sub.label,
                language: sub.languageCode,
              ),
            );
          }
        }
      }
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
  Future<void> seek(Duration position) {
    final maxDur = _state.duration;
    final clamped = position < Duration.zero
        ? Duration.zero
        : (maxDur > Duration.zero && position > maxDur ? maxDur : position);
    return _player.seek(clamped);
  }

  @override
  Future<void> setRate(double rate) async {
    await _player.setRate(rate);
    _emit(_state.copyWith(rate: rate));
  }

  @override
  Future<void> setVolumeBoost(int percent) async {
    final clamped = percent.clamp(0, 200);
    await _setMpvProperty('volume-max', '200');
    await _player.setVolume(clamped.toDouble());
    _emit(_state.copyWith(volumeBoostPercent: clamped));
  }

  @override
  void setAspectMode(String mode) {
    _emit(_state.copyWith(aspectMode: mode));
    unawaited(
      _setMpvProperty('video-aspect-override', mode == '16:9' ? '16:9' : '-1'),
    );
  }

  @override
  void setAudioDelay(double seconds) {
    _emit(_state.copyWith(audioDelaySec: seconds));
    unawaited(_setMpvProperty('audio-delay', seconds.toStringAsFixed(2)));
  }

  @override
  void setSubtitleDelay(double seconds) {
    _emit(_state.copyWith(subtitleDelaySec: seconds));
    unawaited(_setMpvProperty('sub-delay', seconds.toStringAsFixed(2)));
  }

  @override
  Future<void> setSharpenMode(String mode) async {
    final val = switch (mode) {
      'Fast' => '0.35',
      'High' => '0.75',
      _ => '0',
    };
    await _setMpvProperty('sharpen', val);
  }

  @override
  Future<void> selectAudioTrack(String trackId) async {
    final match = _rawAudioTracks.where((t) => t.id == trackId).firstOrNull;
    if (match != null) {
      await _player.setAudioTrack(match);
    }
    _emit(_state.copyWith(activeAudioTrackId: trackId));
  }

  @override
  Future<void> selectSubtitleTrack(String trackId) async {
    if (trackId == 'sub-off' || trackId == 'no') {
      await _player.setSubtitleTrack(SubtitleTrack.no());
      _emit(_state.copyWith(activeSubtitleTrackId: 'sub-off'));
      return;
    }
    final match = _rawSubtitleTracks.where((t) => t.id == trackId).firstOrNull;
    if (match != null) {
      await _player.setSubtitleTrack(match);
    }
    _emit(_state.copyWith(activeSubtitleTrackId: trackId));
  }

  @override
  Future<void> loadExternalSubtitle(String pathOrUri, {String? title}) async {
    final trimmed = pathOrUri.trim();
    if (trimmed.isEmpty) return;
    final track = SubtitleTrack.uri(
      trimmed,
      title: title ?? 'External Subtitle',
    );
    await _player.setSubtitleTrack(track);
    _emit(
      _state.copyWith(
        activeSubtitleTrackId: track.id,
        subtitleTracks: [
          ..._state.subtitleTracks.where((s) => s.id != track.id),
          PlayerSubtitleTrackInfo(
            id: track.id,
            label: title ?? 'External Subtitle',
            isExternal: true,
          ),
        ],
      ),
    );
  }

  @override
  Widget buildVideoSurface({required BoxFit fit}) {
    return Video(
      controller: _videoController,
      controls: (_) => const SizedBox.shrink(),
      fit: fit,
      wakelock: true,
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
  FakeVideoPlayerEngine({
    this.initialPlaying = true,
    List<PlayerAudioTrackInfo> audioTracks = const [
      PlayerAudioTrackInfo(
        id: 'sub-ja',
        label: 'Japanese (SUB)',
        language: 'ja',
      ),
      PlayerAudioTrackInfo(
        id: 'dub-en',
        label: 'English (DUB)',
        language: 'en',
      ),
    ],
    List<PlayerSubtitleTrackInfo> subtitleTracks = const [
      PlayerSubtitleTrackInfo(id: '1', label: 'English (.ASS)', language: 'en'),
    ],
    List<PlayerChapter> chapters = const [],
  }) : _state = PlayerPlaybackState(
         position: const Duration(minutes: 14, seconds: 20),
         duration: const Duration(minutes: 48, seconds: 10),
         isPlaying: initialPlaying,
         activeAudioTrackId: audioTracks.isNotEmpty
             ? audioTracks.first.id
             : 'auto',
         activeSubtitleTrackId: subtitleTracks.isNotEmpty
             ? subtitleTracks.first.id
             : 'sub-off',
         audioTracks: audioTracks,
         subtitleTracks: subtitleTracks,
         chapters: chapters,
       );

  final bool initialPlaying;
  final _broadcast = StreamController<PlayerPlaybackState>.broadcast();
  PlayerPlaybackState _state;
  Uri? lastOpenedUri;
  String? lastExternalSubtitleUri;
  String? lastSharpenMode;
  PlayerPreferencesState? lastAppliedPreferences;

  void _emit(PlayerPlaybackState next) {
    _state = next;
    if (!_broadcast.isClosed) _broadcast.add(next);
  }

  @override
  PlayerPlaybackState get currentState => _state;

  @override
  Stream<PlayerPlaybackState> get stateStream => _broadcast.stream;

  @override
  Future<void> applyPreferences(PlayerPreferencesState prefs) async {
    lastAppliedPreferences = prefs;
  }

  @override
  Future<void> open(
    Uri sourceUri, {
    Map<String, String> headers = const {},
    List<SubtitleOption> externalSubtitles = const [],
    Duration? initialPosition,
  }) async {
    lastOpenedUri = sourceUri;
    _emit(
      _state.copyWith(
        isPlaying: true,
        isBuffering: false,
        position: initialPosition ?? _state.position,
      ),
    );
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
  Future<void> setSharpenMode(String mode) async {
    lastSharpenMode = mode;
  }

  @override
  Future<void> selectAudioTrack(String trackId) async =>
      _emit(_state.copyWith(activeAudioTrackId: trackId));

  @override
  Future<void> selectSubtitleTrack(String trackId) async =>
      _emit(_state.copyWith(activeSubtitleTrackId: trackId));

  @override
  Future<void> loadExternalSubtitle(String pathOrUri, {String? title}) async {
    lastExternalSubtitleUri = pathOrUri;
    const extId = 'ext-sub-1';
    _emit(
      _state.copyWith(
        activeSubtitleTrackId: extId,
        subtitleTracks: [
          ..._state.subtitleTracks.where((s) => s.id != extId),
          PlayerSubtitleTrackInfo(
            id: extId,
            label: title ?? 'External Subtitle',
            isExternal: true,
          ),
        ],
      ),
    );
  }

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
