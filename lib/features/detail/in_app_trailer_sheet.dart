import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

/// Opens a draggable In-App Trailer / Official PV Sheet (`I4`) with live
/// embedded YouTube IFrame playback (`origin=https://com.prisva.cinema` +
/// `referrerpolicy="strict-origin-when-cross-origin"`), high-contrast dark
/// HUD controls, and one-tap YouTube app fallback if the studio blocks embeds.
Future<void> showInAppTrailerSheet(
  BuildContext context, {
  required MediaItem item,
  String? youtubeId,
  String? trailerTitle,
  VoidCallback? onWatchFull,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: tokens.surfaceElevated,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(tokens.radiusSheet),
      ),
    ),
    builder: (ctx) => _InAppTrailerSheet(
      item: item,
      youtubeId: youtubeId,
      trailerTitle: trailerTitle,
      onWatchFull: onWatchFull,
    ),
  );
}

class _InAppTrailerSheet extends StatefulWidget {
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
  State<_InAppTrailerSheet> createState() => _InAppTrailerSheetState();
}

class _InAppTrailerSheetState extends State<_InAppTrailerSheet> {
  static const Color _hudDarkFill = Color(0xBA141418);
  static const String _appOriginHost = 'https://com.prisva.cinema';

  bool _isPlaying = true;
  bool _isMuted = false;
  bool _embedFailed = false;
  bool _useLiveEmbed = false;
  WebViewController? _webController;

  String? get _safeYoutubeId => PrisvaSecurityGuard.sanitizeYouTubeId(
    widget.youtubeId ?? widget.item.trailerKey,
  );

  @override
  void initState() {
    super.initState();
    final safeId = _safeYoutubeId;
    if (safeId != null && WebViewPlatform.instance != null) {
      try {
        final ctrl = WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(Colors.black)
          ..addJavaScriptChannel(
            'PrisvaTrailerBridge',
            onMessageReceived: (msg) {
              try {
                final data = jsonDecode(msg.message);
                if (data is Map && data['event'] == 'onError') {
                  if (mounted) setState(() => _embedFailed = true);
                }
              } catch (_) {}
            },
          )
          ..setNavigationDelegate(
            NavigationDelegate(
              onWebResourceError: (err) {
                if ((err.isForMainFrame ?? false) && mounted) {
                  setState(() => _embedFailed = true);
                }
              },
            ),
          )
          ..loadHtmlString(
            _buildYouTubeEmbedHtml(safeId),
            baseUrl: _appOriginHost,
          );
        _webController = ctrl;
        _useLiveEmbed = true;
      } catch (_) {
        _webController = null;
        _useLiveEmbed = false;
      }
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
    src="https://www.youtube.com/embed/$videoId?enablejsapi=1&autoplay=1&playsinline=1&rel=0&modestbranding=1&origin=$safeOrigin&widget_referrer=$safeOrigin"
    referrerpolicy="strict-origin-when-cross-origin"
    allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share"
    allowfullscreen>
  </iframe>
  <script>
    window.addEventListener('message', function(e) {
      try {
        var d = typeof e.data === 'string' ? JSON.parse(e.data) : e.data;
        if (d && (d.event === 'onError' || (d.info && typeof d.info.errorCode === 'number'))) {
          if (window.PrisvaTrailerBridge) {
            window.PrisvaTrailerBridge.postMessage(JSON.stringify({ event: 'onError', code: d.info }));
          }
        }
      } catch (_) {}
    });
    var frame = document.getElementById('ytplayer');
    frame.addEventListener('load', function() {
      try {
        frame.contentWindow.postMessage(JSON.stringify({ event: 'listening', id: 1 }), '*');
      } catch (_) {}
    });
  </script>
</body>
</html>
''';
  }

  Future<void> _openInYouTubeApp(String safeYtId) async {
    final ytUri = Uri.parse('https://www.youtube.com/watch?v=$safeYtId');
    await launchUrl(ytUri, mode: LaunchMode.externalApplication);
  }

  void _togglePlayPause() {
    setState(() => _isPlaying = !_isPlaying);
    final ctrl = _webController;
    if (ctrl != null) {
      final func = _isPlaying ? 'playVideo' : 'pauseVideo';
      ctrl.runJavaScript(
        "document.getElementById('ytplayer')?.contentWindow?.postMessage(JSON.stringify({event:'command',func:'$func',args:''}),'*');",
      );
    }
  }

  void _toggleMute() {
    setState(() => _isMuted = !_isMuted);
    final ctrl = _webController;
    if (ctrl != null) {
      final func = _isMuted ? 'mute' : 'unMute';
      ctrl.runJavaScript(
        "document.getElementById('ytplayer')?.contentWindow?.postMessage(JSON.stringify({event:'command',func:'$func',args:''}),'*');",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final upcoming = widget.item.isUpcoming();
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final safeYtId = _safeYoutubeId;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterMd,
          tokens.gutterLg,
          bottomInset + tokens.gutterLg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.borderHairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            SizedBox(height: tokens.gutterMd),
            Row(
              children: [
                Expanded(
                  child: Text(
                    upcoming
                        ? 'Teaser Trailer · ${widget.item.formattedReleaseBadge()}'
                        : 'Official Trailer',
                    style: tokens.titleSection,
                  ),
                ),
                GlassCircleButton(
                  size: 36,
                  icon: Icons.close_rounded,
                  semanticLabel: 'Close trailer',
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            SizedBox(height: tokens.gutterMd),
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(tokens.radiusCard),
                child: ColoredBox(
                  color: Colors.black,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_useLiveEmbed &&
                          _webController != null &&
                          !_embedFailed)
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
                      if (!_useLiveEmbed || _embedFailed)
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GlassCircleButton(
                                size: 56,
                                icon: _embedFailed && safeYtId != null
                                    ? Icons.open_in_new_rounded
                                    : (_isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded),
                                semanticLabel: _isPlaying
                                    ? 'Pause trailer'
                                    : 'Play trailer',
                                fillColor: _hudDarkFill,
                                iconColor: Colors.white,
                                onTap: () {
                                  if (_embedFailed && safeYtId != null) {
                                    _openInYouTubeApp(safeYtId);
                                  } else {
                                    _togglePlayPause();
                                  }
                                },
                              ),
                              if (_embedFailed && safeYtId != null) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _hudDarkFill,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    'Embed restricted · Tap to Watch in YouTube',
                                    style: tokens.badgeMicro.copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      if (safeYtId != null)
                        Positioned(
                          top: tokens.gutterSm,
                          right: tokens.gutterSm,
                          child: GestureDetector(
                            onTap: () => _openInYouTubeApp(safeYtId),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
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
                                  const Icon(
                                    Icons.open_in_new_rounded,
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'YouTube',
                                    style: tokens.badgeMicro.copyWith(
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (!_useLiveEmbed || _embedFailed)
                        Positioned(
                          left: tokens.gutterMd,
                          right: tokens.gutterMd,
                          bottom: tokens.gutterSm,
                          child: Row(
                            children: [
                              Expanded(
                                child: LinearProgressIndicator(
                                  value: _isPlaying ? 0.36 : 0.22,
                                  minHeight: 3,
                                  backgroundColor: tokens.borderHairline,
                                  color: tokens.accentPrimary,
                                ),
                              ),
                              SizedBox(width: tokens.gutterSm),
                              GlassCircleButton(
                                size: 36,
                                icon: _isMuted
                                    ? Icons.volume_off_rounded
                                    : Icons.volume_up_rounded,
                                semanticLabel: _isMuted ? 'Unmute' : 'Mute',
                                fillColor: _hudDarkFill,
                                iconColor: Colors.white,
                                onTap: _toggleMute,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(height: tokens.gutterMd),
            Text(
              widget.trailerTitle ?? '${widget.item.title} · Official Preview',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.titleSection,
            ),
            Text(
              '${widget.item.year} · ${widget.item.genres.join(' · ')} · ${safeYtId != null ? 'YouTube Official Stream' : 'Preview Mode'}',
              style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
            ),
            SizedBox(height: tokens.gutterMd),
            Row(
              children: [
                Expanded(
                  child: GlassPillButton(
                    label: upcoming
                        ? 'Notify Me · ${widget.item.formattedReleaseBadge()}'
                        : 'Watch Full Title',
                    icon: upcoming
                        ? Icons.notifications_active_outlined
                        : Icons.play_arrow_rounded,
                    isPrimary: true,
                    onTap: () {
                      Navigator.of(context).pop();
                      widget.onWatchFull?.call();
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
