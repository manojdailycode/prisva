import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/offline/local_player_launcher.dart';
import 'package:prisva_app/features/player/embed_webview_player.dart';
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
  late final LibraryController _libraryNotifier;
  StreamSubscription<PlayerPlaybackState>? _sub;
  PlayerPlaybackState _state = const PlayerPlaybackState();

  Timer? _hideHudTimer;
  bool _hudVisible = true;
  bool _screenLocked = false;
  PlayerPanelType? _openPanel;
  double _brightnessLevel = 0.72;
  double _volumeLevel = 0.80;
  String? _gestureFeedback;
  String _animeSharpen = 'Fast';
  String _sleepTimer = 'Off';
  bool _showNextEpisodeCard = false;
  StreamCandidate? _activeStream;
  Uri? _activeEmbedUri;
  Duration _embedPosition = Duration.zero;
  Duration _embedDuration = Duration.zero;
  String? _embedError;
  bool _noStreamFound = false;
  bool _isExiting = false;
  bool _playbackRecorded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _enterLandscape();
    _libraryNotifier = ref.read(libraryControllerProvider.notifier);
    _engine = ref.read(videoPlayerEngineFactoryProvider)();
    _state = _engine.currentState;
    _sub = _engine.stateStream.listen((s) {
      if (mounted) {
        final nearEnd =
            (widget.request.mode == PlayerMode.series ||
                widget.request.mode == PlayerMode.anime) &&
            s.duration > const Duration(seconds: 60) &&
            (s.duration - s.position) <= const Duration(seconds: 30);
        setState(() {
          _state = s;
          if (nearEnd) _showNextEpisodeCard = true;
        });
      }
    });

    _activeStream =
        widget.request.initialStream ??
        (widget.request.bundle.streams.isNotEmpty
            ? widget.request.bundle.streams.first
            : null);
    if (widget.request.localFileUri == null && _activeStream?.isEmbed == true) {
      _activeEmbedUri = PrisvaSecurityGuard.validateMediaUri(
        _activeStream!.url,
        allowHttpStream: true,
      );
      if (_activeEmbedUri == null) _noStreamFound = true;
    } else {
      final candidateUri =
          widget.request.localFileUri ??
          PrisvaSecurityGuard.validateMediaUri(
            _activeStream?.url ?? '',
            allowHttpStream: true,
          );
      final isManifestOrScript =
          widget.request.localFileUri == null &&
          candidateUri != null &&
          _isNonMediaManifestUri(candidateUri);
      if (candidateUri != null && !isManifestOrScript) {
        _engine.open(candidateUri, headers: _activeStream?.headers ?? const {});
      } else if (ref.read(useDemoCatalogSeedProvider)) {
        _engine.open(
          Uri.parse(
            'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
          ),
        );
      } else {
        _noStreamFound = true;
      }
    }
    _resetAutoHideTimer();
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
    _sub?.cancel();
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
      episodeLabel: widget.request.episodeLabel ?? 'Movie',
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
    final epLabel = widget.request.episodeLabel ?? 'Movie';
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

  Future<void> _restorePortrait() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.restoreSystemUIOverlays();
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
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
                allowHttpStream: true,
              )?.toString()
            : null);
    await LocalPlayerLauncher.openExternalUriString(
      context,
      target ?? '',
      title: widget.request.title,
    );
  }

  void _switchToWebViewStream(StreamCandidate stream) {
    final uri = PrisvaSecurityGuard.validateMediaUri(
      stream.url,
      allowHttpStream: true,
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

  void _mutate(VoidCallback fn) {
    if (mounted) setState(fn);
  }
}
