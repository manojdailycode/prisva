import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/data/sources/external_source_resolver.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/detail_action_sheets.dart';
import 'package:prisva_app/features/detail/in_app_trailer_sheet.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/offline/local_player_launcher.dart';
import 'package:prisva_app/features/offline/loopback_header_proxy.dart';
import 'package:prisva_app/features/player/embed_webview_player.dart';
import 'package:prisva_app/features/player/player_device_controller.dart';
import 'package:prisva_app/features/player/player_side_panels.dart';
import 'package:prisva_app/features/player/video_player_engine.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

part 'widgets/player_stage_overlay.dart';
part 'widgets/player_hud_bars.dart';

/// Adaptive Universal Landscape Video Player supporting Movie, Series, Anime,
/// and Local `.MKV` modes with all gestures and `PS1`–`PS8` side drawers.
class AdaptivePlayerScreen extends ConsumerStatefulWidget {
  const AdaptivePlayerScreen({super.key, required this.request});

  final PlayerLaunchRequest request;

  @override
  ConsumerState<AdaptivePlayerScreen> createState() =>
      _AdaptivePlayerScreenState();
}

class _AdaptivePlayerScreenState extends ConsumerState<AdaptivePlayerScreen>
    with WidgetsBindingObserver {
  late final VideoPlayerEngine _engine;
  late final PlayerDeviceController _device;
  late final LibraryController _libraryNotifier;
  StreamSubscription<PlayerPlaybackState>? _sub;
  StreamSubscription<List<StreamCandidate>>? _progressiveStreamsSub;
  StreamSubscription<double>? _volumeSub;
  PlayerPlaybackState _state = const PlayerPlaybackState();

  Timer? _hideHudTimer;
  Timer? _sleepCountdownTimer;
  Timer? _bufferingDelayTimer;
  Timer? _bufferingRecoveryTimer;
  bool _showBufferingIndicator = false;
  bool _showBufferingRecovery = false;
  bool _hudVisible = true;
  bool _screenLocked = false;
  PlayerPanelType? _openPanel;
  double _brightnessLevel = 0.72;
  double _volumeLevel = 0.80;
  Duration? _horizontalSeekTarget;
  Duration? _horizontalSeekStart;
  String? _gestureFeedback;
  String _animeSharpen = 'Off';
  String _sleepTimer = 'Off';
  bool _showNextEpisodeCard = false;
  late List<StreamCandidate> _liveStreams;
  StreamCandidate? _activeStream;
  Uri? _activeEmbedUri;
  Duration _embedPosition = Duration.zero;
  Duration _embedDuration = Duration.zero;
  String? _embedError;
  bool _noStreamFound = false;
  bool _isExiting = false;
  bool _playbackRecorded = false;
  double _videoZoomScale = 1.0;
  final Map<int, Offset> _activePointers = <int, Offset>{};
  double? _pinchStartDistance;
  double _pinchStartScale = 1.0;
  final Set<String> _failedStreamIds = <String>{};
  int _failoverHops = 0;
  DateTime _streamOpenedAt = DateTime.now();
  bool _hasManualStreamSwitch = false;
  late int _currentSeason;
  late int _currentEpisode;
  late bool _currentIsDub;
  String? _currentEpisodeLabel;

  static const int _maxFailoverHops = 3;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _enterLandscape();
    _libraryNotifier = ref.read(libraryControllerProvider.notifier);
    _device = ref.read(playerDeviceControllerProvider);
    _engine = ref.read(videoPlayerEngineFactoryProvider)();
    _state = _engine.currentState;
    _liveStreams = List<StreamCandidate>.from(widget.request.bundle.streams);
    _currentSeason = widget.request.seasonNumber;
    _currentEpisode = widget.request.episodeNumber;
    _currentIsDub = widget.request.isDub;
    _currentEpisodeLabel = widget.request.episodeLabel;

    final prefs = ref.read(playerPreferencesProvider);
    unawaited(_engine.applyPreferences(prefs));
    unawaited(_initDeviceSensors());

    _sub = _engine.stateStream.listen((s) {
      if (!mounted) return;
      final wasBuffering = _state.isBuffering;
      final nearEnd =
          (widget.request.mode == PlayerMode.series ||
              widget.request.mode == PlayerMode.anime) &&
          s.duration > const Duration(seconds: 60) &&
          (s.duration - s.position) <= const Duration(seconds: 30);
      final atEnd =
          s.duration > const Duration(seconds: 30) &&
          (s.duration - s.position) <= const Duration(seconds: 1);
      setState(() {
        _state = s;
        if (atEnd && _sleepTimer == 'End of Ep') {
          _sleepTimer = 'Off';
          _showNextEpisodeCard = false;
          unawaited(_engine.pause());
        } else if (nearEnd && _sleepTimer != 'End of Ep') {
          _showNextEpisodeCard = true;
        }
      });
      if (s.isBuffering != wasBuffering || s.hasError) {
        _updateBufferingFeedback(s.isBuffering && !s.hasError);
      }
      if (s.hasError) {
        _maybeAttemptAutoFailover();
      }
    });

    final initialCandidate =
        widget.request.initialStream ??
        _liveStreams.where((s) => !s.isMagnet).firstOrNull ??
        (_liveStreams.isNotEmpty ? _liveStreams.first : null);
    _openInitialOrFallback(initialCandidate);
    if (_state.isBuffering) _updateBufferingFeedback(true);
    _startProgressiveMirrorSync();
    _resetAutoHideTimer();
  }

  void _updateBufferingFeedback(bool isBuffering) {
    _bufferingDelayTimer?.cancel();
    _bufferingRecoveryTimer?.cancel();

    if (!isBuffering) {
      if (_showBufferingIndicator || _showBufferingRecovery) {
        setState(() {
          _showBufferingIndicator = false;
          _showBufferingRecovery = false;
        });
      }
      return;
    }

    _showBufferingIndicator = false;
    _showBufferingRecovery = false;
    _bufferingDelayTimer = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _showBufferingIndicator = true);
    });
    _bufferingRecoveryTimer = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _showBufferingRecovery = true);
    });
  }

  Future<void> _initDeviceSensors() async {
    final b = await _device.getBrightness();
    final v = await _device.getVolume();
    if (!mounted) return;
    setState(() {
      _brightnessLevel = b;
      _volumeLevel = v;
    });
    _volumeSub = _device.listenVolume((vol) {
      if (mounted) setState(() => _volumeLevel = vol);
    });
  }

  void _openInitialOrFallback(StreamCandidate? candidate) {
    _activeStream = candidate;
    _streamOpenedAt = DateTime.now();
    if (widget.request.localFileUri == null &&
        candidate != null &&
        candidate.isMagnet) {
      _noStreamFound = true;
      return;
    }
    if (widget.request.localFileUri == null && candidate?.isEmbed == true) {
      _activeEmbedUri = PrisvaSecurityGuard.validateMediaUri(
        candidate!.url,
        allowLocalNetwork: candidate.allowLocalNetwork,
      );
      if (_activeEmbedUri == null) _noStreamFound = true;
    } else {
      final candidateUri =
          widget.request.localFileUri ??
          PrisvaSecurityGuard.validateMediaUri(
            candidate?.url ?? '',
            allowLocalNetwork: candidate?.allowLocalNetwork ?? false,
          );
      final isManifestOrScript =
          widget.request.localFileUri == null &&
          candidateUri != null &&
          _isNonMediaManifestUri(candidateUri);
      if (candidateUri != null && !isManifestOrScript) {
        final subs = widget.request.externalSubtitles.isNotEmpty
            ? widget.request.externalSubtitles
            : (candidate?.subtitles ?? const <SubtitleOption>[]);
        unawaited(
          _openResolvedEngineUri(
            candidateUri,
            headers: candidate?.headers ?? const {},
            externalSubtitles: subs,
            initialPosition: widget.request.initialPosition,
          ),
        );
      } else {
        _noStreamFound = true;
      }
    }
  }

  Future<void> _openResolvedEngineUri(
    Uri rawUri, {
    Map<String, String> headers = const {},
    List<SubtitleOption> externalSubtitles = const [],
    Duration? initialPosition,
  }) async {
    final resolved = await _device.resolveLocalMediaUri(rawUri);
    if (!mounted) return;
    await _engine.open(
      resolved,
      headers: headers,
      externalSubtitles: externalSubtitles,
      initialPosition: initialPosition,
    );
  }

  void _startProgressiveMirrorSync() {
    if (widget.request.localFileUri != null) return;
    final enabledSources = ref
        .read(sourcesControllerProvider)
        .where((s) => s.isEnabled)
        .toList();
    if (enabledSources.isEmpty) return;

    final priorityMode = ref.read(featureFlagsProvider).sourcePriorityMode;
    final query = StreamResolutionQuery(
      item: widget.request.item,
      season: _currentSeason,
      episode: _currentEpisode,
      isDub: _currentIsDub,
    );
    _progressiveStreamsSub?.cancel();
    _progressiveStreamsSub = ref
        .read(externalSourceResolverProvider)
        .resolveStreamsProgressively(
          sources: enabledSources,
          query: query,
          priorityMode: priorityMode,
        )
        .listen((batch) {
          if (!mounted || batch.isEmpty) return;
          final merged = <StreamCandidate>[];
          final seen = <String>{};
          for (final s in [...batch, ..._liveStreams]) {
            if (seen.add('${s.sourceName}|${s.url}')) {
              merged.add(s);
            }
          }
          final ranked = ExternalSourceResolver.rankStreams(
            merged,
            mode: priorityMode,
            preferDub: _currentIsDub,
          );
          setState(() {
            _liveStreams = ranked;
          });
          if (_noStreamFound && _activeStream == null) {
            final firstReady = ranked.where((s) => !s.isMagnet).firstOrNull;
            if (firstReady != null) {
              setState(() => _noStreamFound = false);
              _switchToStreamCandidate(firstReady, isAutoFailover: false);
            }
          }
        });
  }

  Future<void> _switchEpisode(EpisodeItem ep, {bool? isDub}) async {
    _flushPlaybackProgress(markFinal: false);
    final nextDub = isDub ?? _currentIsDub;
    final label = widget.request.mode == PlayerMode.series
        ? 'S${ep.seasonNumber} · E${ep.episodeNumber}'
        : 'Ep ${ep.episodeNumber} (${nextDub ? "DUB" : "SUB"})';
    setState(() {
      _currentSeason = ep.seasonNumber;
      _currentEpisode = ep.episodeNumber;
      _currentIsDub = nextDub;
      _currentEpisodeLabel = label;
      _showNextEpisodeCard = false;
      _openPanel = null;
      _liveStreams = const [];
      _activeStream = null;
      _activeEmbedUri = null;
      _noStreamFound = true;
      _failedStreamIds.clear();
      _failoverHops = 0;
      _hasManualStreamSwitch = false;
    });
    _startProgressiveMirrorSync();
    if (mounted) {
      PrisvaToast.show(
        context,
        'Loading $label…',
        icon: Icons.play_arrow_rounded,
      );
    }
  }

  void _setSleepTimer(String option) {
    _sleepCountdownTimer?.cancel();
    setState(() => _sleepTimer = option);
    final mins = switch (option) {
      '15m' => 15,
      '30m' => 30,
      _ => 0,
    };
    if (mins > 0) {
      _sleepCountdownTimer = Timer(Duration(minutes: mins), () {
        if (!mounted) return;
        unawaited(_engine.pause());
        setState(() => _sleepTimer = 'Off');
        PrisvaToast.show(
          context,
          'Sleep timer paused playback.',
          icon: Icons.bedtime_outlined,
        );
      });
      PrisvaToast.show(
        context,
        'Sleep timer set for $option',
        icon: Icons.bedtime_outlined,
      );
    }
  }

  Future<void> _loadExternalSubtitle(String pathOrUri, String title) async {
    await _engine.loadExternalSubtitle(pathOrUri, title: title);
    if (mounted) {
      PrisvaToast.show(
        context,
        'Loaded subtitle: $title',
        icon: Icons.subtitles_outlined,
      );
    }
  }

  void _maybeAttemptAutoFailover() {
    if (widget.request.localFileUri != null ||
        _hasManualStreamSwitch ||
        _failoverHops >= _maxFailoverHops) {
      return;
    }
    if (DateTime.now().difference(_streamOpenedAt) >
            const Duration(seconds: 6) ||
        _state.position >= const Duration(seconds: 6)) {
      return;
    }
    final current = _activeStream;
    if (current == null) return;
    _failedStreamIds.add(current.id);
    final nextMirror = _liveStreams
        .where(
          (s) =>
              !s.isMagnet &&
              s.id != current.id &&
              !_failedStreamIds.contains(s.id),
        )
        .firstOrNull;
    if (nextMirror == null) return;

    _failoverHops += 1;
    PrisvaToast.show(
      context,
      '${current.sourceName} failed · Trying ${nextMirror.sourceName}',
      icon: Icons.swap_horiz_rounded,
    );
    _switchToStreamCandidate(nextMirror, isAutoFailover: true);
  }

  void _switchToStreamCandidate(
    StreamCandidate s, {
    required bool isAutoFailover,
  }) {
    if (!isAutoFailover) {
      _hasManualStreamSwitch = true;
    }
    if (s.isMagnet) {
      unawaited(LocalPlayerLauncher.openMagnetIntent(context, s.url));
      return;
    }
    final uri = PrisvaSecurityGuard.validateMediaUri(
      s.url,
      allowLocalNetwork: s.allowLocalNetwork,
    );
    if (uri == null) {
      if (mounted) setState(() => _openPanel = null);
      return;
    }
    _streamOpenedAt = DateTime.now();
    if (s.isEmbed) {
      _engine.pause();
      setState(() {
        _activeStream = s;
        _activeEmbedUri = uri;
        _noStreamFound = false;
        _embedError = null;
        _openPanel = null;
      });
    } else {
      setState(() {
        _activeStream = s;
        _activeEmbedUri = null;
        _noStreamFound = false;
        _embedError = null;
        _openPanel = null;
      });
      _engine.open(uri, headers: s.headers, externalSubtitles: s.subtitles);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _hideHudTimer?.cancel();
      if (_state.isPlaying) {
        _engine.pause();
      }
      _flushPlaybackProgress(markFinal: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hideHudTimer?.cancel();
    _sleepCountdownTimer?.cancel();
    _bufferingDelayTimer?.cancel();
    _bufferingRecoveryTimer?.cancel();
    _sub?.cancel();
    _progressiveStreamsSub?.cancel();
    _volumeSub?.cancel();
    unawaited(LoopbackHeaderProxy.stopActive());
    unawaited(_device.resetAppBrightness());
    unawaited(_device.releaseLocalMediaUri());
    _restorePortrait();
    _scheduleRecordPlayback();
    _engine.dispose();
    super.dispose();
  }

  void _recordPlaybackNow() => _flushPlaybackProgress(markFinal: true);

  void _flushPlaybackProgress({required bool markFinal}) {
    if (_playbackRecorded) return;
    final recordPos = _activeEmbedUri != null
        ? _embedPosition
        : _state.position;
    final recordDur = _activeEmbedUri != null && _embedDuration > Duration.zero
        ? _embedDuration
        : _state.duration;
    if (!markFinal && recordPos <= const Duration(seconds: 5)) return;
    if (markFinal) _playbackRecorded = true;
    _libraryNotifier.recordPlayback(
      item: widget.request.item,
      episodeLabel:
          _currentEpisodeLabel ?? widget.request.episodeLabel ?? 'Movie',
      position: recordPos,
      duration: recordDur,
    );
  }

  void _scheduleRecordPlayback() {
    if (_playbackRecorded) return;
    _playbackRecorded = true;
    final recordPos = _activeEmbedUri != null
        ? _embedPosition
        : _state.position;
    final recordDur = _activeEmbedUri != null && _embedDuration > Duration.zero
        ? _embedDuration
        : _state.duration;
    final item = widget.request.item;
    final epLabel =
        _currentEpisodeLabel ?? widget.request.episodeLabel ?? 'Movie';
    Future.microtask(() {
      try {
        _libraryNotifier.recordPlayback(
          item: item,
          episodeLabel: epLabel,
          position: recordPos,
          duration: recordDur,
        );
      } on StateError {
        // Container disposed cleanly during teardown.
      }
    });
  }

  Future<void> _enterLandscape() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  Future<void> _restorePortrait() {
    return Future.wait([
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
      SystemChrome.restoreSystemUIOverlays(),
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    ]);
  }

  static bool _isNonMediaManifestUri(Uri uri) {
    final p = uri.path.toLowerCase();
    return p.endsWith('.json') || p.endsWith('.js');
  }

  Future<void> _openExternalPlayer() async {
    final target =
        widget.request.localFileUri?.toString() ??
        (_activeStream != null
            ? PrisvaSecurityGuard.validateMediaUri(
                _activeStream!.url,
                allowLocalNetwork: _activeStream!.allowLocalNetwork,
              )?.toString()
            : null);
    await LocalPlayerLauncher.openExternalUriString(
      context,
      target ?? '',
      title: widget.request.title,
      headers: _activeStream?.headers ?? const {},
      allowLocalNetwork: _activeStream?.allowLocalNetwork ?? false,
    );
  }

  void _switchToWebViewStream(StreamCandidate stream) {
    final uri = PrisvaSecurityGuard.validateMediaUri(
      stream.url,
      allowLocalNetwork: stream.allowLocalNetwork,
    );
    if (uri == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Invalid or unsafe stream URL.')),
        );
      }
      return;
    }
    _engine.pause();
    setState(() {
      _activeStream = stream;
      _activeEmbedUri = uri;
      _noStreamFound = false;
      _embedError = null;
      _openPanel = null;
    });
  }

  Future<void> _exitPlayer() async {
    if (_isExiting) return;
    _isExiting = true;
    _recordPlaybackNow();
    unawaited(_device.resetAppBrightness());
    unawaited(_device.releaseLocalMediaUri());
    await _restorePortrait();
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _resetAutoHideTimer() {
    _hideHudTimer?.cancel();
    if (_openPanel != null || _screenLocked) return;
    _hideHudTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _state.isPlaying && _openPanel == null) {
        setState(() => _hudVisible = false);
      }
    });
  }

  @override
  Widget build(BuildContext outerContext) {
    final baseTokens = outerContext.tokens;
    // Video player HUD ALWAYS uses dark cinematic glass regardless of app Light/Dark mode.
    final darkTokens = PrisvaTokens.resolve(
      brightness: Brightness.dark,
      mood: baseTokens.mood,
    );
    final playerTheme = darkTokens.toThemeData();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _exitPlayer();
        }
      },
      child: Theme(
        data: playerTheme,
        child: Builder(
          builder: (context) {
            final tokens = context.tokens;
            final skipSec = ref.watch(
              playerPreferencesProvider.select((p) => p.skipSeconds),
            );
            final mode = widget.request.mode;
            final isSeriesOrAnime =
                mode == PlayerMode.series || mode == PlayerMode.anime;
            final isLocal = mode == PlayerMode.local;

            return _buildPlayerStage(
              context,
              tokens,
              skipSec,
              mode,
              isSeriesOrAnime,
              isLocal,
            );
          },
        ),
      ),
    );
  }

  Future<void> _cycleZoomOrReset() async {
    if (_videoZoomScale > 1.02) {
      _mutate(() {
        _videoZoomScale = 1.0;
        _gestureFeedback = 'Zoom: Fit';
      });
    } else {
      const order = ['Fit', 'Fill', 'Stretch'];
      final current = _state.aspectMode;
      final next = order[(order.indexOf(current) + 1) % order.length];
      _engine.setAspectMode(next);
      _mutate(() => _gestureFeedback = 'Aspect: $next');
    }
    _resetAutoHideTimer();
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (mounted && _gestureFeedback != null) {
        _mutate(() => _gestureFeedback = null);
      }
    });
  }

  void _mutate(VoidCallback fn) {
    if (mounted) setState(fn);
  }
}
