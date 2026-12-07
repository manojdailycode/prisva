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

class PlayerLaunchRequest {
  const PlayerLaunchRequest({
    required this.mode,
    required this.item,
    required this.title,
    required this.bundle,
    this.episodeLabel,
    this.initialStream,
    this.localFileUri,
    this.skipToEndPreview = false,
  });

  final PlayerMode mode;
  final MediaItem item;
  final String title;
  final MediaDetailBundle bundle;
  final String? episodeLabel;
  final StreamCandidate? initialStream;
  final Uri? localFileUri;
  final bool skipToEndPreview;
}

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
    final recordPos = _activeEmbedUri != null ? _embedPosition : _state.position;
    final recordDur =
        _activeEmbedUri != null && _embedDuration > Duration.zero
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
    final recordPos = _activeEmbedUri != null ? _embedPosition : _state.position;
    final recordDur =
        _activeEmbedUri != null && _embedDuration > Duration.zero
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
    final target = widget.request.localFileUri?.toString() ??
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

            return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_activeEmbedUri != null)
            ref.watch(embedWebViewBuilderProvider)(
              context,
              embedUri: _activeEmbedUri!,
              onProgress: (pos, dur) {
                _embedPosition = pos;
                _embedDuration = dur;
              },
              onEnded: () {
                if (mounted && isSeriesOrAnime) {
                  setState(() => _showNextEpisodeCard = true);
                }
              },
              onError: (msg) {
                if (mounted) setState(() => _embedError = msg);
              },
            )
          else
            _engine.buildVideoSurface(fit: _mapBoxFit(_state.aspectMode)),

          if (_activeEmbedUri != null && _embedError != null)
            Center(
              child: GlassContainer(
                borderRadius: BorderRadius.circular(tokens.radiusSheet),
                padding: EdgeInsets.all(tokens.gutterLg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _embedError!,
                      textAlign: TextAlign.center,
                      style: tokens.metaLabel.copyWith(color: tokens.heroTextPrimary),
                    ),
                    SizedBox(height: tokens.gutterSm),
                    Wrap(
                      spacing: tokens.gutterSm,
                      runSpacing: tokens.gutterXs,
                      alignment: WrapAlignment.center,
                      children: [
                        GlassPillButton(
                          label: 'Switch Mirror',
                          isPrimary: true,
                          minHeight: 38,
                          onTap: () => setState(() {
                            _embedError = null;
                            _openPanel = PlayerPanelType.sources;
                          }),
                        ),
                        GlassPillButton(
                          label: 'Open in VLC',
                          minHeight: 38,
                          onTap: _openExternalPlayer,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          if (_activeEmbedUri != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.gutterMd,
                    vertical: tokens.gutterSm,
                  ),
                  child: Row(
                    children: [
                      GlassCircleButton(
                        size: 40,
                        icon: Icons.arrow_back_ios_new_rounded,
                        semanticLabel: 'Exit player',
                        iconColor: tokens.heroTextPrimary,
                        fillColor: _playerHudFill,
                        onTap: _exitPlayer,
                      ),
                      SizedBox(width: tokens.gutterSm),
                      Expanded(
                        child: Text(
                          widget.request.episodeLabel != null
                              ? '${widget.request.title} · ${widget.request.episodeLabel}'
                              : widget.request.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.titleCard.copyWith(
                            color: tokens.heroTextPrimary,
                          ),
                        ),
                      ),
                      GlassPillButton(
                        label: _activeStream?.sourceName ?? 'Sources',
                        icon: Icons.dns_outlined,
                        minHeight: 36,
                        horizontalPadding: 12,
                        onTap: () => setState(
                          () => _openPanel = PlayerPanelType.sources,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Gesture Layer (Tap to toggle HUD, Double-tap skip, Drag Brightness/Vol/Seek)
          if (_activeEmbedUri == null)
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () {
              setState(() {
                if (_screenLocked) {
                  _hudVisible = !_hudVisible;
                } else if (_openPanel != null) {
                  _openPanel = null;
                } else {
                  _hudVisible = !_hudVisible;
                  _resetAutoHideTimer();
                }
              });
            },
            onDoubleTapDown: (details) {
              if (_screenLocked) return;
              final width = MediaQuery.sizeOf(context).width;
              final isLeft = details.localPosition.dx < width * 0.5;
              final delta = Duration(seconds: isLeft ? -skipSec : skipSec);
              _engine.seek(_state.position + delta);
              setState(() {
                _gestureFeedback = isLeft ? '-${skipSec}s' : '+${skipSec}s';
              });
              _resetAutoHideTimer();
            },
            onVerticalDragUpdate: (details) {
              if (_screenLocked) return;
              final width = MediaQuery.sizeOf(context).width;
              final delta = -details.delta.dy / 220;
              setState(() {
                if (details.localPosition.dx < width * 0.5) {
                  _brightnessLevel = (_brightnessLevel + delta).clamp(0.0, 1.0);
                  _gestureFeedback =
                      'Brightness ${(_brightnessLevel * 100).round()}%';
                } else {
                  _volumeLevel = (_volumeLevel + delta).clamp(0.0, 1.0);
                  _gestureFeedback = 'Volume ${(_volumeLevel * 100).round()}%';
                }
              });
            },
            onVerticalDragEnd: (_) => setState(() => _gestureFeedback = null),
          ),

          if (_gestureFeedback != null)
            Center(
              child: GlassContainer(
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.gutterLg,
                  vertical: tokens.gutterSm,
                ),
                child: Text(
                  _gestureFeedback!,
                  style: tokens.titleSection.copyWith(
                    color: tokens.heroTextPrimary,
                  ),
                ),
              ),
            ),

          if (_activeEmbedUri == null &&
              (_noStreamFound || _state.hasError) &&
              !isLocal)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: GlassContainer(
                  borderRadius: BorderRadius.circular(tokens.radiusSheet),
                  padding: EdgeInsets.all(tokens.gutterLg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.wifi_off_rounded,
                        color: tokens.danger,
                        size: 36,
                      ),
                      SizedBox(height: tokens.gutterSm),
                      Text(
                        _noStreamFound
                            ? 'No direct stream returned by your active sources.\nConfigure a resolved stream addon (Sources → Manage Sources) or try another mirror.'
                            : ((_state.errorMessage ?? '')
                                      .toLowerCase()
                                      .contains('format')
                                  ? 'Failed to recognize media format (this URL may be an HTML player page or an unplayable manifest). Try WebView Mode, Switch Mirror, or Open in VLC.'
                                  : (_state.errorMessage ??
                                        'Unable to play this media stream.')),
                        textAlign: TextAlign.center,
                        style: tokens.metaLabel.copyWith(
                          color: tokens.heroTextPrimary,
                        ),
                      ),
                      SizedBox(height: tokens.gutterMd),
                      Wrap(
                        spacing: tokens.gutterSm,
                        runSpacing: tokens.gutterXs,
                        alignment: WrapAlignment.center,
                        children: [
                          GlassPillButton(
                            label: 'Switch Mirror',
                            isPrimary: true,
                            minHeight: 38,
                            onTap: () => setState(
                              () => _openPanel = PlayerPanelType.sources,
                            ),
                          ),
                          if (_activeStream != null)
                            GlassPillButton(
                              label: 'WebView Mode',
                              minHeight: 38,
                              onTap: () =>
                                  _switchToWebViewStream(_activeStream!),
                            ),
                          if (_activeStream != null)
                            GlassPillButton(
                              label: 'Open in VLC',
                              minHeight: 38,
                              onTap: _openExternalPlayer,
                            ),
                          GlassPillButton(
                            label: 'Go Back',
                            minHeight: 38,
                            onTap: _exitPlayer,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (_activeEmbedUri == null && _state.isBuffering && !isLocal)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GlassContainer(
                    borderRadius: BorderRadius.circular(tokens.radiusSheet),
                    padding: EdgeInsets.all(tokens.gutterLg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: tokens.accentPrimary),
                        SizedBox(height: tokens.gutterSm),
                        Text(
                          'Buffering · ${widget.request.initialStream?.quality ?? '1080p'}',
                          style: tokens.metaLabel.copyWith(
                            color: tokens.heroTextPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: tokens.gutterMd),
                  GlassPillButton(
                    label: 'Slow source? Switch Mirror ›',
                    minHeight: 40,
                    onTap: () => setState(() => _openPanel = PlayerPanelType.sources),
                  ),
                ],
              ),
            ),

          // Screen Locked Minimal Pill
          if (_screenLocked && _hudVisible)
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: EdgeInsets.only(bottom: tokens.gutterXl),
                child: GlassPillButton(
                  icon: Icons.lock_open_rounded,
                  label: 'Screen Locked · Tap to Unlock',
                  onTap: () => setState(() {
                    _screenLocked = false;
                    _hudVisible = true;
                    _resetAutoHideTimer();
                  }),
                ),
              ),
            ),

          // Main Minimal iOS 26 Liquid Glass HUD
          if (_activeEmbedUri == null && !_screenLocked && _hudVisible)
            SafeArea(
              child: Padding(
                padding: EdgeInsets.all(tokens.gutterMd),
                child: Column(
                  children: [
                    _buildTopBar(context, mode, isLocal),
                    const Spacer(),
                    if (_openPanel == null)
                      _buildCenterCluster(context, skipSec, isSeriesOrAnime),
                    const Spacer(),
                    if (isSeriesOrAnime && _openPanel == null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: EdgeInsets.only(bottom: tokens.gutterSm),
                          child: GlassPillButton(
                            label: mode == PlayerMode.anime
                                ? 'Skip OP (+85s) ›'
                                : 'Skip Intro ›',
                            isPrimary: true,
                            minHeight: 40,
                            horizontalPadding: 14,
                            onTap: () {
                              _engine.seek(
                                _state.position + const Duration(seconds: 85),
                              );
                            },
                          ),
                        ),
                      ),
                    _buildBottomBar(context, mode, isSeriesOrAnime, isLocal),
                  ],
                ),
              ),
            ),

          // Right-Anchored Slide-Over Glass Side Panel (`PS1`–`PS8`)
          if (_openPanel != null && !_screenLocked)
            Positioned(
              top: tokens.gutterMd,
              bottom: tokens.gutterMd,
              right: tokens.gutterMd,
              child: SafeArea(
                child: PlayerSidePanel(
                  panel: _openPanel!,
                  state: _state,
                  mode: mode,
                  bundle: widget.request.bundle,
                  onClose: () => setState(() => _openPanel = null),
                  onSeek: (pos) => _engine.seek(pos),
                  onRateChanged: (r) => _engine.setRate(r),
                  onAspectChanged: (a) => _engine.setAspectMode(a),
                  onStreamSelected: (s) {
                    final uri = PrisvaSecurityGuard.validateMediaUri(
                      s.url,
                      allowHttpStream: true,
                    );
                    if (uri != null) {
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
                        _engine.open(uri, headers: s.headers);
                      }
                    } else {
                      setState(() => _openPanel = null);
                    }
                  },
                  onVolumeBoostChanged: (p) => _engine.setVolumeBoost(p),
                  onAudioDelayChanged: (d) => _engine.setAudioDelay(d),
                  onSubtitleDelayChanged: (d) => _engine.setSubtitleDelay(d),
                  onAudioTrackChanged: (id) => _engine.selectAudioTrack(id),
                  onSubtitleTrackChanged: (id) =>
                      _engine.selectSubtitleTrack(id),
                  animeSharpenMode: _animeSharpen,
                  onAnimeSharpenChanged: (m) =>
                      setState(() => _animeSharpen = m),
                  sleepTimerLabel: _sleepTimer,
                  onSleepTimerChanged: (t) => setState(() => _sleepTimer = t),
                  activeStream: _activeStream,
                  localFileUri: widget.request.localFileUri,
                  onToggleWebView: _switchToWebViewStream,
                  onOpenExternal: _openExternalPlayer,
                ),
              ),
            ),

          // Next Episode Auto-Play Card
          if (_showNextEpisodeCard && isSeriesOrAnime && _openPanel == null)
            Positioned(
              right: tokens.gutterLg,
              bottom: 92,
              child: GlassContainer(
                width: 260,
                borderRadius: BorderRadius.circular(tokens.radiusSheet),
                padding: EdgeInsets.all(tokens.gutterMd),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Up Next · Next Episode',
                      style: tokens.titleCard.copyWith(
                        color: tokens.heroTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: GlassPillButton(
                            label: 'Play Now',
                            icon: Icons.play_arrow_rounded,
                            isPrimary: true,
                            minHeight: 38,
                            horizontalPadding: 10,
                            onTap: () {
                              _engine.seek(Duration.zero);
                              setState(() => _showNextEpisodeCard = false);
                            },
                          ),
                        ),
                        SizedBox(width: tokens.gutterXs),
                        TextButton(
                          onPressed: () =>
                              setState(() => _showNextEpisodeCard = false),
                          child: Text(
                            'Cancel',
                            style: tokens.metaLabel.copyWith(
                              color: tokens.heroTextSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
          },
        ),
      ),
    );
  }

  static const _playerHudFill = Color(0xBD141418);

  Widget _buildTopBar(
    BuildContext context,
    PlayerMode mode,
    bool isLocal,
  ) {
    final tokens = context.tokens;
    final badge = isLocal
        ? 'LOCAL · MKV · HEVC'
        : (mode == PlayerMode.anime ? 'SUB · 1080p' : '4K HDR');

    return Row(
      children: [
        GlassCircleButton(
          size: 44,
          icon: Icons.arrow_back_ios_new_rounded,
          semanticLabel: 'Exit player',
          iconColor: tokens.heroTextPrimary,
          fillColor: _playerHudFill,
          onTap: _exitPlayer,
        ),
        SizedBox(width: tokens.gutterSm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.request.episodeLabel != null
                    ? '${widget.request.title} · ${widget.request.episodeLabel}'
                    : widget.request.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.titleCard.copyWith(color: tokens.heroTextPrimary),
              ),
              Text(
                badge,
                style: tokens.badgeMicro.copyWith(
                  color: tokens.heroTextSecondary,
                ),
              ),
            ],
          ),
        ),
        GlassCircleButton(
          size: 42,
          icon: Icons.lock_outline_rounded,
          semanticLabel: 'Lock controls',
          iconColor: tokens.heroTextPrimary,
          fillColor: _playerHudFill,
          onTap: () => setState(() {
            _screenLocked = true;
            _openPanel = null;
          }),
        ),
        if (!isLocal) ...[
          SizedBox(width: tokens.gutterXs),
          GlassCircleButton(
            size: 42,
            icon: Icons.dns_outlined,
            semanticLabel: 'Sources',
            iconColor: tokens.heroTextPrimary,
            fillColor: _playerHudFill,
            onTap: () => setState(() => _openPanel = PlayerPanelType.sources),
          ),
        ],
        if (mode == PlayerMode.anime) ...[
          SizedBox(width: tokens.gutterXs),
          GlassCircleButton(
            size: 42,
            icon: Icons.auto_fix_high_outlined,
            semanticLabel: 'Anime4K Sharpen',
            iconColor: tokens.heroTextPrimary,
            fillColor: _playerHudFill,
            onTap: () =>
                setState(() => _openPanel = PlayerPanelType.animeAudioSubs),
          ),
        ],
      ],
    );
  }

  Widget _buildCenterCluster(
    BuildContext context,
    int skipSec,
    bool isSeriesOrAnime,
  ) {
    final tokens = context.tokens;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        GlassCircleButton(
          size: 50,
          icon: Icons.replay_10_rounded,
          semanticLabel: 'Rewind $skipSec seconds',
          iconColor: tokens.heroTextPrimary,
          fillColor: _playerHudFill,
          onTap: () {
            _engine.seek(_state.position - Duration(seconds: skipSec));
            _resetAutoHideTimer();
          },
        ),
        SizedBox(width: tokens.gutterXl),
        GlassCircleButton(
          size: 62,
          icon: _state.isPlaying
              ? Icons.pause_rounded
              : Icons.play_arrow_rounded,
          semanticLabel: _state.isPlaying ? 'Pause' : 'Play',
          iconColor: tokens.heroTextPrimary,
          fillColor: _playerHudFill,
          onTap: () {
            _engine.playOrPause();
            _resetAutoHideTimer();
          },
        ),
        SizedBox(width: tokens.gutterXl),
        GlassCircleButton(
          size: 50,
          icon: Icons.forward_10_rounded,
          semanticLabel: 'Forward $skipSec seconds',
          iconColor: tokens.heroTextPrimary,
          fillColor: _playerHudFill,
          onTap: () {
            _engine.seek(_state.position + Duration(seconds: skipSec));
            _resetAutoHideTimer();
          },
        ),
      ],
    );
  }

  Widget _buildBottomBar(
    BuildContext context,
    PlayerMode mode,
    bool isSeriesOrAnime,
    bool isLocal,
  ) {
    final tokens = context.tokens;
    final totalMs = _state.duration.inMilliseconds.clamp(1, 100000000);
    final curMs = _state.position.inMilliseconds.clamp(0, totalMs);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(
              _fmtDuration(_state.position),
              style: tokens.badgeMicro.copyWith(color: tokens.heroTextPrimary),
            ),
            Expanded(
              child: Slider(
                value: curMs.toDouble(),
                max: totalMs.toDouble(),
                activeColor: tokens.accentPrimary,
                inactiveColor: tokens.heroTextSecondary.withValues(alpha: 0.35),
                onChanged: (v) =>
                    _engine.seek(Duration(milliseconds: v.round())),
              ),
            ),
            Text(
              _fmtDuration(_state.duration),
              style: tokens.badgeMicro.copyWith(
                color: tokens.heroTextSecondary,
              ),
            ),
          ],
        ),
        MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: PrisvaLayout.clampedChromeTextScaler(context),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (isSeriesOrAnime) ...[
                  _hudPill(
                    context,
                    label: 'Episodes',
                    onTap: () => setState(
                      () => _openPanel = mode == PlayerMode.anime
                          ? PlayerPanelType.animeEpisodes
                          : PlayerPanelType.seriesEpisodes,
                    ),
                  ),
                  _hudPill(
                    context,
                    label: 'Next Ep ⏭',
                    onTap: () => setState(() => _showNextEpisodeCard = true),
                  ),
                ],
                _hudPill(
                  context,
                  label: isLocal
                      ? 'Audio & Subs (+ .SRT)'
                      : 'Audio & Subtitles',
                  onTap: () => setState(
                    () => _openPanel = mode == PlayerMode.anime
                        ? PlayerPanelType.animeAudioSubs
                        : (isLocal
                              ? PlayerPanelType.localBoostSync
                              : PlayerPanelType.audioSubsScript),
                  ),
                ),
                if (isLocal)
                  _hudPill(
                    context,
                    label: 'Boost ${_state.volumeBoostPercent}%',
                    onTap: () => setState(
                      () => _openPanel = PlayerPanelType.localBoostSync,
                    ),
                  ),
                if (mode == PlayerMode.movie)
                  _hudPill(
                    context,
                    label: 'Chapters',
                    onTap: () =>
                        setState(() => _openPanel = PlayerPanelType.chapters),
                  ),
                _hudPill(
                  context,
                  label: 'Speed ${_state.rate}x',
                  onTap: () => setState(
                    () => _openPanel = PlayerPanelType.speedAspectSleep,
                  ),
                ),
                _hudPill(
                  context,
                  label: 'Aspect: ${_state.aspectMode}',
                  onTap: () => setState(
                    () => _openPanel = PlayerPanelType.speedAspectSleep,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _hudPill(
    BuildContext context, {
    required String label,
    required VoidCallback onTap,
  }) {
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.only(right: tokens.gutterSm),
      child: GestureDetector(
        onTap: () {
          setState(() => _hideHudTimer?.cancel());
          onTap();
        },
        child: GlassContainer(
          fillColor: _playerHudFill,
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          padding: EdgeInsets.symmetric(
            horizontal: tokens.gutterMd,
            vertical: 8,
          ),
          child: Text(
            label,
            style: tokens.metaLabel.copyWith(color: tokens.heroTextPrimary),
          ),
        ),
      ),
    );
  }

  static BoxFit _mapBoxFit(String mode) {
    switch (mode) {
      case 'Fill':
        return BoxFit.cover;
      case 'Stretch':
        return BoxFit.fill;
      default:
        return BoxFit.contain;
    }
  }

  static String _fmtDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }
}
