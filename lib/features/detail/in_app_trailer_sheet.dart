import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/data/metadata/trailer_resolver_service.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/player/video_player_engine.dart';

/// Opens a centered floating minimal Liquid Glass Trailer Popup with a blurred
/// cinema backdrop, floating top-right close/external pills, inside-video
/// fullscreen & zoom controls, and landscape fullscreen playback.
Future<void> showInAppTrailerSheet(
  BuildContext context, {
  required MediaItem item,
  String? youtubeId,
  String? trailerTitle,
  VoidCallback? onWatchFull,
}) {
  final tokens = context.tokens;
  return showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Dismiss trailer',
    barrierColor: const Color(0x99040508),
    transitionDuration: PrisvaMotion.resolveDuration(
      context,
      PrisvaMotion.dockTransition,
    ),
    transitionBuilder: (ctx, animation, _, child) {
      final curved = animation.drive(
        CurveTween(curve: PrisvaMotion.standardCurve),
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.93, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (ctx, _, _) => Consumer(
      builder: (ctx, ref, _) {
        final reduceTransparency =
            MediaQuery.highContrastOf(ctx) ||
            ref.watch(
              themeControllerProvider.select((s) => s.reduceTransparency),
            );
        return Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(ctx).pop(),
              child: reduceTransparency
                  ? const ColoredBox(color: Color(0xCC050609))
                  : BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                      child: const ColoredBox(color: Color(0xB3050609)),
                    ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final horizMax = (constraints.maxWidth - tokens.gutterMd * 2)
                      .clamp(220.0, 520.0);
                  final maxVideoH =
                      (constraints.maxHeight - tokens.gutterLg * 2 - 54.0)
                          .clamp(120.0, 400.0);
                  final boxMaxWidth = math.min(horizMax, maxVideoH * 16 / 9);
                  return Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.gutterMd,
                        vertical: tokens.gutterLg,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: boxMaxWidth),
                        child: GestureDetector(
                          onTap: () {},
                          onVerticalDragEnd: (details) {
                            if ((details.primaryVelocity ?? 0) > 380) {
                              Navigator.of(ctx).pop();
                            }
                          },
                          child: Material(
                            type: MaterialType.transparency,
                            child: _InAppTrailerSheet(
                              item: item,
                              youtubeId: youtubeId,
                              trailerTitle: trailerTitle,
                              onWatchFull: onWatchFull,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _InAppTrailerSheet extends ConsumerStatefulWidget {
  const _InAppTrailerSheet({
    required this.item,
    this.youtubeId,
    this.trailerTitle,
    this.onWatchFull,
  });

  final MediaItem item;
  final String? youtubeId;
  final String? trailerTitle;
  final VoidCallback? onWatchFull;

  @override
  ConsumerState<_InAppTrailerSheet> createState() => _InAppTrailerSheetState();
}

class _InAppTrailerSheetState extends ConsumerState<_InAppTrailerSheet>
    with WidgetsBindingObserver {
  static const Color _hudDarkFill = Color(0xBA141418);
  static const String _appOriginHost = 'https://com.prisva.cinema';

  bool _resolving = true;
  bool _isMuted = false;
  bool _embedFailed = false;
  bool _useLiveEmbed = false;
  bool _fillZoom = false;
  bool _nativeHudVisible = true;
  double _popupZoomScale = 1.0;
  String? _resolvedYoutubeId;
  String? _resolvedTitle;
  Uri? _resolvedStreamUri;

  VideoPlayerEngine? _nativeEngine;
  StreamSubscription<PlayerPlaybackState>? _engineSub;
  PlayerPlaybackState _playbackState = const PlayerPlaybackState();
  WebViewController? _webController;
  final TransformationController _popupZoomController =
      TransformationController();
  Timer? _nativeHudTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resolvedYoutubeId = PrisvaSecurityGuard.sanitizeYouTubeId(
      widget.youtubeId ?? widget.item.trailerKey,
    );
    _resolvedTitle = widget.trailerTitle;
    unawaited(_resolveAndStartTrailer());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      if (_nativeEngine != null && _playbackState.isPlaying) {
        unawaited(_nativeEngine!.pause());
      } else if (_useLiveEmbed) {
        _sendYouTubeCommand('pauseVideo');
      }
    }
  }

  Future<void> _resolveAndStartTrailer() async {
    try {
      final result = await ref
          .read(trailerResolverProvider)
          .resolveForItem(
            widget.item,
            preferredYoutubeId: _resolvedYoutubeId,
            preferredTitle: _resolvedTitle,
          );
      if (!mounted) return;

      _resolvedYoutubeId = result.youtubeId ?? _resolvedYoutubeId;
      _resolvedTitle = result.title ?? _resolvedTitle;
      _resolvedStreamUri = result.muxedStreamUri;

      if (result.muxedStreamUri != null) {
        final started = await _startNativePlayer(result.muxedStreamUri!);
        if (started) {
          if (mounted) setState(() => _resolving = false);
          return;
        }
      }

      if (_resolvedYoutubeId != null) {
        _initWebEmbed(_resolvedYoutubeId!);
      }
      if (mounted) {
        setState(() => _resolving = false);
      }
    } catch (_) {
      if (!mounted) return;
      if (_resolvedYoutubeId != null) {
        _initWebEmbed(_resolvedYoutubeId!);
      }
      setState(() => _resolving = false);
    }
  }

  Future<bool> _startNativePlayer(Uri streamUri) async {
    try {
      final engine = ref.read(videoPlayerEngineFactoryProvider)();
      _nativeEngine = engine;
      _playbackState = engine.currentState;
      _engineSub = engine.stateStream.listen((s) {
        if (!mounted) return;
        setState(() => _playbackState = s);
        if (s.hasError && _resolvedYoutubeId != null && !_useLiveEmbed) {
          unawaited(_fallbackFromNativeToWebView());
        }
      });
      await engine.open(streamUri);
      await engine.setVolumeBoost(_isMuted ? 0 : 100);
      _scheduleNativeHudHide();
      return true;
    } catch (_) {
      await _disposeNativeEngine();
      return false;
    }
  }

  Future<void> _fallbackFromNativeToWebView() async {
    await _disposeNativeEngine();
    if (!mounted || _resolvedYoutubeId == null) return;
    _initWebEmbed(_resolvedYoutubeId!);
    setState(() {});
  }

  void _initWebEmbed(String ytId) {
    final ctrl = _createYouTubeWebController(
      videoId: ytId,
      onError: () {
        if (mounted) setState(() => _embedFailed = true);
      },
    );
    _webController = ctrl;
    _useLiveEmbed = ctrl != null;
  }

  Future<void> _disposeNativeEngine() async {
    await _engineSub?.cancel();
    _engineSub = null;
    final engine = _nativeEngine;
    _nativeEngine = null;
    if (engine != null) {
      await engine.dispose();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nativeHudTimer?.cancel();
    _popupZoomController.dispose();
    unawaited(_disposeNativeEngine());
    super.dispose();
  }

  void _scheduleNativeHudHide() {
    _nativeHudTimer?.cancel();
    _nativeHudTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _playbackState.isPlaying) {
        setState(() => _nativeHudVisible = false);
      }
    });
  }

  void _togglePopupZoom() {
    setState(() {
      _fillZoom = !_fillZoom;
      _popupZoomScale = 1.0;
      _popupZoomController.value = Matrix4.identity();
    });
    _scheduleNativeHudHide();
  }

  static WebViewController? _createYouTubeWebController({
    required String videoId,
    required VoidCallback onError,
  }) {
    if (WebViewPlatform.instance == null) return null;
    try {
      return WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..addJavaScriptChannel(
          'PrisvaTrailerBridge',
          onMessageReceived: (msg) {
            try {
              final data = jsonDecode(msg.message);
              if (data is Map && data['event'] == 'onError') {
                onError();
              }
            } catch (_) {}
          },
        )
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (request) {
              if (request.url == 'about:blank' ||
                  request.url.startsWith(_appOriginHost)) {
                return NavigationDecision.navigate;
              }
              final safeUri = PrisvaSecurityGuard.validateMediaUri(request.url);
              if (safeUri == null) return NavigationDecision.prevent;
              final host = safeUri.host.toLowerCase();
              const allowedMainHosts = {
                'www.youtube.com',
                'youtube.com',
                'm.youtube.com',
                'www.youtube-nocookie.com',
                'youtube-nocookie.com',
              };
              const allowedSubframeRoots = {
                'youtube.com',
                'youtube-nocookie.com',
                'googlevideo.com',
                'ytimg.com',
              };
              if (request.isMainFrame) {
                return allowedMainHosts.contains(host)
                    ? NavigationDecision.navigate
                    : NavigationDecision.prevent;
              }
              final trustedSubframe = allowedSubframeRoots.any(
                (root) => host == root || host.endsWith('.$root'),
              );
              return trustedSubframe
                  ? NavigationDecision.navigate
                  : NavigationDecision.prevent;
            },
            onWebResourceError: (err) {
              if (err.isForMainFrame ?? false) {
                onError();
              }
            },
          ),
        )
        ..loadHtmlString(
          _buildYouTubeEmbedHtml(videoId),
          baseUrl: _appOriginHost,
        );
    } catch (_) {
      return null;
    }
  }

  static String _buildYouTubeEmbedHtml(String videoId) {
    final safeOrigin = Uri.encodeComponent(_appOriginHost);
    return '''
<!DOCTYPE html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
  <meta name="referrer" content="strict-origin-when-cross-origin">
  <style>
    html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #000; overflow: hidden; }
    iframe { width: 100%; height: 100%; border: 0; display: block; }
  </style>
</head>
<body>
  <iframe
    id="ytplayer"
    src="https://www.youtube-nocookie.com/embed/$videoId?enablejsapi=1&autoplay=1&playsinline=1&rel=0&modestbranding=1&fs=0&origin=$safeOrigin&widget_referrer=$safeOrigin"
    referrerpolicy="strict-origin-when-cross-origin"
    allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share">
  </iframe>
  <script>
    var frame = document.getElementById('ytplayer');
    window.addEventListener('message', function(e) {
      try {
        if (e.origin !== 'https://www.youtube.com' &&
            e.origin !== 'https://www.youtube-nocookie.com') {
          return;
        }
        if (!frame || e.source !== frame.contentWindow) return;
        var d = typeof e.data === 'string' ? JSON.parse(e.data) : e.data;
        if (d && (d.event === 'onError' || (d.info && typeof d.info.errorCode === 'number'))) {
          if (window.PrisvaTrailerBridge) {
            window.PrisvaTrailerBridge.postMessage(JSON.stringify({ event: 'onError', code: d.info }));
          }
        }
      } catch (_) {}
    });
    frame.addEventListener('load', function() {
      try {
        frame.contentWindow.postMessage(
          JSON.stringify({ event: 'listening', id: 1 }),
          'https://www.youtube-nocookie.com'
        );
      } catch (_) {}
    });
  </script>
</body>
</html>
''';
  }

  Future<void> _openInYouTubeApp(String? safeYtId) async {
    final uri = safeYtId != null
        ? Uri.parse('https://www.youtube.com/watch?v=$safeYtId')
        : Uri.https('www.youtube.com', '/results', {
            'search_query':
                '${widget.item.title} ${widget.item.year} official trailer',
          });
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openLandscapeFullscreen() async {
    final ytId = _resolvedYoutubeId;
    final streamUri = _resolvedStreamUri;
    if (ytId == null && streamUri == null) return;

    final resumePos = _playbackState.position;
    if (_nativeEngine != null && _playbackState.isPlaying) {
      await _nativeEngine!.pause();
    } else if (_useLiveEmbed) {
      _sendYouTubeCommand('pauseVideo');
    }

    if (!mounted) return;
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _FullscreenTrailerScreen(
          youtubeId: ytId,
          streamUri: streamUri,
          initialPosition: resumePos,
          title:
              _resolvedTitle ??
              widget.trailerTitle ??
              '${widget.item.title} · Official Preview',
          onOpenInYouTube: () => _openInYouTubeApp(ytId),
        ),
      ),
    );
  }

  void _sendYouTubeCommand(String func) {
    _webController?.runJavaScript(
      "document.getElementById('ytplayer')?.contentWindow?.postMessage(JSON.stringify({event:'command',func:'$func',args:''}),'https://www.youtube-nocookie.com');",
    );
  }

  Future<void> _toggleNativePlayPause() async {
    final engine = _nativeEngine;
    if (engine == null) return;
    await engine.playOrPause();
  }

  Future<void> _toggleNativeMute() async {
    final nextMuted = !_isMuted;
    setState(() => _isMuted = nextMuted);
    await _nativeEngine?.setVolumeBoost(nextMuted ? 0 : 100);
  }

  static String _formatDuration(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final mins = total ~/ 60;
    final secs = (total % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final safeYtId = _resolvedYoutubeId;
    final hasNative = _nativeEngine != null;
    final hasWebEmbed = !hasNative && _useLiveEmbed && !_embedFailed;

    final durMs = _playbackState.duration.inMilliseconds;
    final posMs = _playbackState.position.inMilliseconds.clamp(
      0,
      durMs > 0 ? durMs : 1,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(bottom: tokens.gutterSm),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _FloatingPopupCircleBtn(
                icon: Icons.close_rounded,
                semanticLabel: 'Close trailer',
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.55),
                blurRadius: 32,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              color: Colors.black,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(17),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasNative)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(
                            () => _nativeHudVisible = !_nativeHudVisible,
                          );
                          if (_nativeHudVisible) _scheduleNativeHudHide();
                        },
                        onDoubleTap: _togglePopupZoom,
                        child: InteractiveViewer(
                          transformationController: _popupZoomController,
                          minScale: 1.0,
                          maxScale: 3.0,
                          panEnabled: _popupZoomScale > 1.04,
                          onInteractionEnd: (_) {
                            final s = _popupZoomController.value
                                .getMaxScaleOnAxis();
                            if (mounted) {
                              setState(() => _popupZoomScale = s);
                            }
                          },
                          child: _nativeEngine!.buildVideoSurface(
                            fit: _fillZoom ? BoxFit.cover : BoxFit.contain,
                          ),
                        ),
                      )
                    else if (hasWebEmbed && _webController != null)
                      WebViewWidget(controller: _webController!)
                    else
                      PrisvaArtworkSurface(
                        colors: widget.item.accentColors,
                        title: widget.item.title,
                        imageUrl:
                            widget.item.backdropUrl ?? widget.item.posterUrl,
                        memCacheWidth: 960,
                        showVignette: true,
                      ),
                    if (hasWebEmbed &&
                        (safeYtId != null || _resolvedStreamUri != null))
                      Positioned(
                        bottom: 50,
                        right: 10,
                        child: Semantics(
                          button: true,
                          label: 'Fullscreen landscape trailer',
                          excludeSemantics: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              _openLandscapeFullscreen();
                            },
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: _hudDarkFill,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.24),
                                ),
                              ),
                              child: const Icon(
                                Icons.open_in_full_rounded,
                                size: 17,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_resolving || (hasNative && _playbackState.isBuffering))
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: _hudDarkFill,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusPill,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Loading trailer…',
                                style: tokens.badgeMicro.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (hasNative)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: IgnorePointer(
                          ignoring: !_nativeHudVisible,
                          child: AnimatedOpacity(
                            opacity: _nativeHudVisible ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 180),
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(6, 18, 6, 4),
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Color(0xD9000000),
                                  ],
                                ),
                              ),
                              child: Row(
                                children: [
                                  _InlineVideoIconBtn(
                                    icon: _playbackState.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    semanticLabel: _playbackState.isPlaying
                                        ? 'Pause trailer'
                                        : 'Play trailer',
                                    onTap: () {
                                      _toggleNativePlayPause();
                                      _scheduleNativeHudHide();
                                    },
                                  ),
                                  Text(
                                    _formatDuration(_playbackState.position),
                                    style: tokens.badgeMicro.copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                  Expanded(
                                    child: SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 2.5,
                                        thumbShape: const RoundSliderThumbShape(
                                          enabledThumbRadius: 6,
                                        ),
                                      ),
                                      child: Slider(
                                        value: durMs > 0
                                            ? (posMs / durMs).clamp(0.0, 1.0)
                                            : 0.0,
                                        activeColor: tokens.accentPrimary,
                                        inactiveColor: Colors.white24,
                                        onChanged: durMs > 0
                                            ? (v) {
                                                _nativeEngine?.seek(
                                                  Duration(
                                                    milliseconds: (durMs * v)
                                                        .round(),
                                                  ),
                                                );
                                                _scheduleNativeHudHide();
                                              }
                                            : null,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _formatDuration(_playbackState.duration),
                                    style: tokens.badgeMicro.copyWith(
                                      color: Colors.white70,
                                    ),
                                  ),
                                  _InlineVideoIconBtn(
                                    icon: _isMuted
                                        ? Icons.volume_off_rounded
                                        : Icons.volume_up_rounded,
                                    semanticLabel: _isMuted ? 'Unmute' : 'Mute',
                                    onTap: () {
                                      _toggleNativeMute();
                                      _scheduleNativeHudHide();
                                    },
                                  ),
                                  _InlineVideoIconBtn(
                                    icon: _fillZoom
                                        ? Icons.fit_screen_rounded
                                        : Icons.zoom_out_map_rounded,
                                    semanticLabel: 'Toggle video zoom',
                                    onTap: _togglePopupZoom,
                                  ),
                                  _InlineVideoIconBtn(
                                    icon: Icons.fullscreen_rounded,
                                    semanticLabel:
                                        'Fullscreen landscape trailer',
                                    onTap: _openLandscapeFullscreen,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (!_resolving && !hasNative && !hasWebEmbed)
                      Center(
                        child: Container(
                          padding: EdgeInsets.all(tokens.gutterMd),
                          margin: EdgeInsets.symmetric(
                            horizontal: tokens.gutterLg,
                          ),
                          decoration: BoxDecoration(
                            color: _hudDarkFill,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusCard,
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _embedFailed && safeYtId != null
                                    ? 'Studio disabled in-app embed'
                                    : 'No direct trailer stream available',
                                textAlign: TextAlign.center,
                                style: tokens.titleCard.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(height: tokens.gutterSm),
                              GlassPillButton(
                                label: safeYtId != null
                                    ? 'Watch in YouTube'
                                    : 'Search Trailer on YouTube',
                                icon: Icons.open_in_new_rounded,
                                isPrimary: true,
                                minHeight: 40,
                                horizontalPadding: 14,
                                onTap: () => _openInYouTubeApp(safeYtId),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FloatingPopupCircleBtn extends StatelessWidget {
  const _FloatingPopupCircleBtn({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xCC12141A),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
              ),
              child: Icon(icon, size: 19, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineVideoIconBtn extends StatelessWidget {
  const _InlineVideoIconBtn({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkResponse(
        radius: 20,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(icon, size: 18, color: Colors.white),
        ),
      ),
    );
  }
}

class _FullscreenTrailerScreen extends ConsumerStatefulWidget {
  const _FullscreenTrailerScreen({
    this.youtubeId,
    this.streamUri,
    required this.initialPosition,
    required this.title,
    required this.onOpenInYouTube,
  });

  final String? youtubeId;
  final Uri? streamUri;
  final Duration initialPosition;
  final String title;
  final VoidCallback onOpenInYouTube;

  @override
  ConsumerState<_FullscreenTrailerScreen> createState() =>
      _FullscreenTrailerScreenState();
}

class _FullscreenTrailerScreenState
    extends ConsumerState<_FullscreenTrailerScreen>
    with WidgetsBindingObserver {
  VideoPlayerEngine? _nativeEngine;
  StreamSubscription<PlayerPlaybackState>? _engineSub;
  PlayerPlaybackState _playbackState = const PlayerPlaybackState();
  WebViewController? _webController;
  bool _embedFailed = false;
  bool _fillZoom = false;
  bool _isMuted = false;
  bool _hudVisible = true;
  double _zoomScale = 1.0;
  final TransformationController _zoomController = TransformationController();
  Timer? _hudTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    unawaited(_initFullscreenPlayer());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      if (_nativeEngine != null && _playbackState.isPlaying) {
        unawaited(_nativeEngine!.pause());
      }
    }
  }

  void _scheduleHudHide() {
    _hudTimer?.cancel();
    _hudTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _nativeEngine != null && _playbackState.isPlaying) {
        setState(() => _hudVisible = false);
      }
    });
  }

  void _toggleZoom() {
    setState(() {
      _fillZoom = !_fillZoom;
      _zoomScale = 1.0;
      _zoomController.value = Matrix4.identity();
    });
    _scheduleHudHide();
  }

  Future<void> _initFullscreenPlayer() async {
    if (widget.streamUri != null) {
      try {
        final engine = ref.read(videoPlayerEngineFactoryProvider)();
        _nativeEngine = engine;
        _playbackState = engine.currentState;
        _engineSub = engine.stateStream.listen((s) {
          if (mounted) setState(() => _playbackState = s);
        });
        await engine.open(
          widget.streamUri!,
          initialPosition: widget.initialPosition,
        );
        _scheduleHudHide();
        if (mounted) setState(() {});
        return;
      } catch (_) {
        await _engineSub?.cancel();
        await _nativeEngine?.dispose();
        _nativeEngine = null;
      }
    }
    if (widget.youtubeId != null && mounted) {
      setState(() {
        _webController = _InAppTrailerSheetState._createYouTubeWebController(
          videoId: widget.youtubeId!,
          onError: () {
            if (mounted) setState(() => _embedFailed = true);
          },
        );
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hudTimer?.cancel();
    _zoomController.dispose();
    unawaited(_engineSub?.cancel());
    unawaited(_nativeEngine?.dispose());
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final hasNative = _nativeEngine != null;
    final durMs = _playbackState.duration.inMilliseconds;
    final posMs = _playbackState.position.inMilliseconds.clamp(
      0,
      durMs > 0 ? durMs : 1,
    );

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (hasNative)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                setState(() => _hudVisible = !_hudVisible);
                if (_hudVisible) _scheduleHudHide();
              },
              onDoubleTap: _toggleZoom,
              child: InteractiveViewer(
                transformationController: _zoomController,
                minScale: 1.0,
                maxScale: 3.0,
                panEnabled: _zoomScale > 1.04,
                onInteractionEnd: (_) {
                  final s = _zoomController.value.getMaxScaleOnAxis();
                  if (mounted) setState(() => _zoomScale = s);
                },
                child: _nativeEngine!.buildVideoSurface(
                  fit: _fillZoom ? BoxFit.cover : BoxFit.contain,
                ),
              ),
            )
          else if (_webController != null && !_embedFailed)
            Transform.scale(
              scale: _fillZoom ? 1.25 : 1.0,
              alignment: Alignment.center,
              child: WebViewWidget(controller: _webController!),
            )
          else
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.titleSection.copyWith(color: Colors.white),
                  ),
                  SizedBox(height: tokens.gutterMd),
                  GlassPillButton(
                    label: 'Watch in YouTube',
                    icon: Icons.open_in_new_rounded,
                    isPrimary: true,
                    onTap: widget.onOpenInYouTube,
                  ),
                ],
              ),
            ),
          if (!hasNative || _hudVisible)
            SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.gutterMd,
                    vertical: tokens.gutterXs,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _InAppTrailerSheetState._hudDarkFill,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusPill,
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _InlineVideoIconBtn(
                                icon: Icons.fullscreen_exit_rounded,
                                semanticLabel: 'Exit fullscreen trailer',
                                onTap: () => Navigator.of(context).pop(),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: Text(
                                    widget.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tokens.badgeMicro.copyWith(
                                      color: Colors.white.withValues(
                                        alpha: 0.92,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(width: tokens.gutterSm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _InAppTrailerSheetState._hudDarkFill,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _InlineVideoIconBtn(
                              icon: _fillZoom
                                  ? Icons.fit_screen_rounded
                                  : Icons.zoom_out_map_rounded,
                              semanticLabel: 'Toggle video zoom',
                              onTap: _toggleZoom,
                            ),
                            _InlineVideoIconBtn(
                              icon: Icons.open_in_new_rounded,
                              semanticLabel: 'Watch in YouTube',
                              onTap: widget.onOpenInYouTube,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (hasNative)
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: IgnorePointer(
                  ignoring: !_hudVisible,
                  child: AnimatedOpacity(
                    opacity: _hudVisible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 180),
                    child: Container(
                      margin: EdgeInsets.all(tokens.gutterMd),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _InAppTrailerSheetState._hudDarkFill,
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: Row(
                        children: [
                          _InlineVideoIconBtn(
                            icon: Icons.replay_10_rounded,
                            semanticLabel: 'Rewind 10 seconds',
                            onTap: () {
                              _nativeEngine?.seek(
                                _playbackState.position -
                                    const Duration(seconds: 10),
                              );
                              _scheduleHudHide();
                            },
                          ),
                          _InlineVideoIconBtn(
                            icon: _playbackState.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            semanticLabel: _playbackState.isPlaying
                                ? 'Pause trailer'
                                : 'Play trailer',
                            onTap: () {
                              _nativeEngine?.playOrPause();
                              _scheduleHudHide();
                            },
                          ),
                          _InlineVideoIconBtn(
                            icon: Icons.forward_10_rounded,
                            semanticLabel: 'Forward 10 seconds',
                            onTap: () {
                              _nativeEngine?.seek(
                                _playbackState.position +
                                    const Duration(seconds: 10),
                              );
                              _scheduleHudHide();
                            },
                          ),
                          Text(
                            _InAppTrailerSheetState._formatDuration(
                              _playbackState.position,
                            ),
                            style: tokens.badgeMicro.copyWith(
                              color: Colors.white,
                            ),
                          ),
                          Expanded(
                            child: Slider(
                              value: durMs > 0
                                  ? (posMs / durMs).clamp(0.0, 1.0)
                                  : 0.0,
                              activeColor: tokens.accentPrimary,
                              inactiveColor: Colors.white24,
                              onChanged: durMs > 0
                                  ? (v) {
                                      _nativeEngine?.seek(
                                        Duration(
                                          milliseconds: (durMs * v).round(),
                                        ),
                                      );
                                      _scheduleHudHide();
                                    }
                                  : null,
                            ),
                          ),
                          Text(
                            _InAppTrailerSheetState._formatDuration(
                              _playbackState.duration,
                            ),
                            style: tokens.badgeMicro.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                          _InlineVideoIconBtn(
                            icon: _isMuted
                                ? Icons.volume_off_rounded
                                : Icons.volume_up_rounded,
                            semanticLabel: _isMuted ? 'Unmute' : 'Mute',
                            onTap: () async {
                              final next = !_isMuted;
                              setState(() => _isMuted = next);
                              await _nativeEngine?.setVolumeBoost(
                                next ? 0 : 100,
                              );
                              _scheduleHudHide();
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
