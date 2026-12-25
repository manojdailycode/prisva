import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';

typedef EmbedProgressCallback = void Function(
  Duration position,
  Duration duration,
);
typedef EmbedPlayerWidgetBuilder = Widget Function(
  BuildContext context, {
  required Uri embedUri,
  required EmbedProgressCallback onProgress,
  required VoidCallback onEnded,
  required ValueChanged<String> onError,
});

/// Overridable builder so unit/widget tests run cleanly without native WebView channels.
final embedWebViewBuilderProvider = Provider<EmbedPlayerWidgetBuilder>((ref) {
  return (
    context, {
    required embedUri,
    required onProgress,
    required onEnded,
    required onError,
  }) {
    return EmbedWebViewPlayer(
      embedUri: embedUri,
      onProgress: onProgress,
      onEnded: onEnded,
      onError: onError,
    );
  };
});

/// Sandboxed in-app WebView embed player with PSL-aware origin isolation,
/// subframe validation, popup blocking, generic HTML5 `<video>` hooks, and
/// origin-verified `postMessage` progress/completion/error bridge.
class EmbedWebViewPlayer extends StatefulWidget {
  const EmbedWebViewPlayer({
    super.key,
    required this.embedUri,
    required this.onProgress,
    required this.onEnded,
    required this.onError,
    this.allowLocalNetwork = false,
  });

  final Uri embedUri;
  final EmbedProgressCallback onProgress;
  final VoidCallback onEnded;
  final ValueChanged<String> onError;
  final bool allowLocalNetwork;

  static ({bool ended, String? error, Duration? position, Duration? duration})?
  parseBridgePayload(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final type = (decoded['type'] ?? '').toString().trim().toLowerCase();
      if (type == 'ended' || type.endsWith(':ended')) {
        return (ended: true, error: null, position: null, duration: null);
      }
      if (type == 'wont-play' ||
          type.endsWith(':wont-play') ||
          type == 'error' ||
          type.endsWith(':error') ||
          type == 'playback-error') {
        return (
          ended: false,
          error: 'No playable stream returned by embed provider.',
          position: null,
          duration: null,
        );
      }
      final isProgressType =
          type.isEmpty ||
          type == 'progress' ||
          type.endsWith(':progress') ||
          type == 'state' ||
          type.endsWith(':state') ||
          type == 'timeupdate' ||
          type.endsWith(':timeupdate');
      if (!isProgressType) return null;

      final currentSec =
          _asDouble(decoded['currentTime']) ??
          _asDouble(decoded['position']) ??
          _asDouble((decoded['data'] as Map?)?['currentTime']);
      final durationSec =
          _asDouble(decoded['duration']) ??
          _asDouble((decoded['data'] as Map?)?['duration']);
      if (currentSec != null &&
          durationSec != null &&
          currentSec >= 0 &&
          durationSec > 0 &&
          durationSec <= 86400 &&
          currentSec <= durationSec + 60) {
        return (
          ended: false,
          error: null,
          position: Duration(milliseconds: (currentSec * 1000).round()),
          duration: Duration(milliseconds: (durationSec * 1000).round()),
        );
      }
    } catch (_) {}
    return null;
  }

  static double? _asDouble(dynamic v) {
    if (v is num && v.isFinite) return v.toDouble();
    if (v is String) {
      final parsed = double.tryParse(v);
      return (parsed != null && parsed.isFinite) ? parsed : null;
    }
    return null;
  }

  @override
  State<EmbedWebViewPlayer> createState() => _EmbedWebViewPlayerState();
}

class _EmbedWebViewPlayerState extends State<EmbedWebViewPlayer> {
  WebViewController? _controller;
  bool _isLoading = true;
  bool _platformUnavailable = false;
  bool _bridgeDetached = false;
  int _blockedRedirects = 0;

  bool get _effectiveAllowLan =>
      widget.allowLocalNetwork ||
      (PrisvaSecurityGuard.validateMediaUri(
                widget.embedUri.toString(),
                allowLocalNetwork: false,
              ) ==
              null &&
          PrisvaSecurityGuard.validateMediaUri(
                widget.embedUri.toString(),
                allowLocalNetwork: true,
              ) !=
              null);

  @override
  void initState() {
    super.initState();
    _initController();
  }

  @override
  void dispose() {
    final ctrl = _controller;
    _controller = null;
    if (ctrl != null) {
      try {
        ctrl.runJavaScript(
          "document.querySelectorAll('video,audio').forEach(function(m){try{m.pause();m.src='';}catch(_){}});",
        );
        ctrl.removeJavaScriptChannel('PrisvaEmbedBridge');
        ctrl.loadRequest(Uri.parse('about:blank'));
      } catch (_) {}
    }
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant EmbedWebViewPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.embedUri != widget.embedUri) {
      setState(() {
        _isLoading = true;
        _blockedRedirects = 0;
        _bridgeDetached = false;
      });
      if (oldWidget.embedUri.host.toLowerCase() !=
          widget.embedUri.host.toLowerCase()) {
        try {
          _controller?.removeJavaScriptChannel('PrisvaEmbedBridge');
        } catch (_) {}
        _controller = null;
        _initController();
      } else {
        _controller?.loadRequest(widget.embedUri);
      }
    }
  }

  void _initController() {
    if (WebViewPlatform.instance == null) {
      _platformUnavailable = true;
      _isLoading = false;
      return;
    }

    final initialSafe = PrisvaSecurityGuard.validateMediaUri(
      widget.embedUri.toString(),
      allowLocalNetwork: _effectiveAllowLan,
    );
    if (initialSafe == null) {
      _platformUnavailable = false;
      _isLoading = false;
      widget.onError('Blocked unsafe embed URL.');
      return;
    }

    final allowedHost = initialSafe.host.toLowerCase();
    final allowLan = _effectiveAllowLan;

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel(
        'PrisvaEmbedBridge',
        onMessageReceived: (message) => _handleBridgeMessage(message.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (finishedUrl) async {
            if (mounted) setState(() => _isLoading = false);
            final currentUri = Uri.tryParse(finishedUrl);
            final onAllowedPage =
                currentUri != null &&
                PrisvaSecurityGuard.validateMediaUri(
                      finishedUrl,
                      allowLocalNetwork: allowLan,
                    ) !=
                    null &&
                PrisvaSecurityGuard.isSameRegistrableDomainOrSubdomain(
                  currentUri.host,
                  allowedHost,
                );
            if (!onAllowedPage) {
              _bridgeDetached = true;
              try {
                await _controller?.removeJavaScriptChannel('PrisvaEmbedBridge');
              } catch (_) {}
              return;
            }
            await _injectPostMessageBridge(
              allowedHost: allowedHost,
              allowedOrigin: initialSafe.origin,
              allowLan: allowLan,
            );
          },
          onWebResourceError: (err) {
            if (err.isForMainFrame ?? false) {
              widget.onError(err.description);
            }
          },
          onNavigationRequest: (request) {
            if (request.url == 'about:blank') {
              return NavigationDecision.navigate;
            }
            final safe = PrisvaSecurityGuard.validateMediaUri(
              request.url,
              allowLocalNetwork: allowLan,
            );
            if (safe == null) {
              _recordBlocked(request.url);
              return NavigationDecision.prevent;
            }

            // Block main-frame navigation and non-media subframes outside the verified embed host.
            final sameSite =
                PrisvaSecurityGuard.isSameRegistrableDomainOrSubdomain(
                  safe.host,
                  allowedHost,
                );
            if (request.isMainFrame && !sameSite) {
              _recordBlocked(request.url);
              return NavigationDecision.prevent;
            }
            if (!request.isMainFrame && !sameSite) {
              final lowerPath = safe.path.toLowerCase();
              const allowedSubframeMediaExt = [
                '.m3u8',
                '.mpd',
                '.mp4',
                '.mkv',
                '.webm',
                '.vtt',
                '.srt',
                '.ts',
                '.m4s',
              ];
              final isDirectMediaSubresource = allowedSubframeMediaExt.any(
                lowerPath.endsWith,
              );
              if (!isDirectMediaSubresource) {
                _recordBlocked(request.url);
                return NavigationDecision.prevent;
              }
            }

            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(initialSafe);

    _controller = controller;
  }

  void _recordBlocked(String url) {
    PrisvaLogger.log('EmbedWebView', 'Blocked off-origin redirect: $url');
    if (mounted) {
      setState(() => _blockedRedirects += 1);
    }
  }

  Future<void> _injectPostMessageBridge({
    required String allowedHost,
    required String allowedOrigin,
    required bool allowLan,
  }) async {
    if (_bridgeDetached) return;
    final jsAllowedOrigin = jsonEncode(allowedOrigin.toLowerCase());
    final jsAllowedHost = jsonEncode(allowedHost.toLowerCase());
    final jsAllowLan = allowLan ? 'true' : 'false';

    final js =
        '''
      (function() {
        if (window.__prisvaBridgeInstalled) return;
        window.__prisvaBridgeInstalled = true;
        window.open = function() { return null; };
        window.alert = function() {};
        window.confirm = function() { return false; };
        window.prompt = function() { return null; };
        try {
          if (screen && screen.orientation && screen.orientation.lock) {
            screen.orientation.lock = function() { return Promise.resolve(); };
          }
        } catch (_) {}
        var expectedOrigin = $jsAllowedOrigin;
        var expectedHost = $jsAllowedHost;
        var allowLan = $jsAllowLan;
        function isTrustedHostUrl(rawUrl) {
          try {
            var u = new URL(rawUrl, window.location.href);
            if (u.protocol !== 'https:' && !(allowLan && u.protocol === 'http:')) return false;
            var h = (u.hostname || '').toLowerCase();
            return h === expectedHost || h.endsWith('.' + expectedHost);
          } catch (_) {
            return false;
          }
        }
        document.addEventListener('click', function(ev) {
          try {
            var a = ev.target && ev.target.closest ? ev.target.closest('a[href]') : null;
            if (!a) return;
            var tgt = (a.getAttribute('target') || '').toLowerCase();
            if (tgt === '_blank' || tgt === '_new' || !isTrustedHostUrl(a.href)) {
              ev.preventDefault();
              ev.stopPropagation();
            }
          } catch (_) {}
        }, true);
        function stripClickjackOverlays() {
          try {
            var vw = window.innerWidth || 0;
            var vh = window.innerHeight || 0;
            if (!vw || !vh) return;
            document.querySelectorAll('div,a').forEach(function(el) {
              if (el.closest && el.closest('video')) return;
              var st = window.getComputedStyle ? window.getComputedStyle(el) : null;
              if (!st) return;
              if ((st.position === 'fixed' || st.position === 'absolute') && Number(st.zIndex) >= 9999) {
                var r = el.getBoundingClientRect();
                var transparent = Number(st.opacity) === 0 || st.backgroundColor === 'rgba(0, 0, 0, 0)' || st.backgroundColor === 'transparent';
                if (transparent && r.width >= vw * 0.75 && r.height >= vh * 0.75 && !(el.textContent || '').trim()) {
                  el.style.pointerEvents = 'none';
                }
              }
            });
          } catch (_) {}
        }
        stripClickjackOverlays();
        function isTrustedOrigin(origin) {
          if (!origin || origin === 'null') return false;
          try {
            var u = new URL(origin);
            if (u.protocol !== 'https:' && !(allowLan && u.protocol === 'http:')) return false;
            var h = (u.hostname || '').toLowerCase();
            if (origin.toLowerCase() === expectedOrigin) return true;
            if (h === expectedHost || h.endsWith('.' + expectedHost)) return true;
            return false;
          } catch (_) {
            return false;
          }
        }
        window.addEventListener('message', function(event) {
          try {
            if (!event || !event.data || !event.source) return;
            if (!isTrustedOrigin(event.origin)) return;
            var payload = typeof event.data === 'string'
              ? JSON.parse(event.data)
              : event.data;
            if (payload && typeof payload === 'object' && window.PrisvaEmbedBridge) {
              window.PrisvaEmbedBridge.postMessage(JSON.stringify(payload));
            }
          } catch (_) {}
        });
        var lastTick = 0;
        function attachVideoHooks(v) {
          if (!v || v.__prisvaHooked) return;
          v.__prisvaHooked = true;
          v.addEventListener('timeupdate', function() {
            var now = Date.now();
            if (now - lastTick < 1000) return;
            lastTick = now;
            if (isFinite(v.duration) && v.duration > 0 && window.PrisvaEmbedBridge) {
              window.PrisvaEmbedBridge.postMessage(JSON.stringify({
                type: 'timeupdate',
                currentTime: v.currentTime || 0,
                duration: v.duration
              }));
            }
          });
          v.addEventListener('ended', function() {
            if (window.PrisvaEmbedBridge) {
              window.PrisvaEmbedBridge.postMessage(JSON.stringify({ type: 'ended' }));
            }
          });
          v.addEventListener('error', function() {
            if (window.PrisvaEmbedBridge && (!v.src && !v.currentSrc)) {
              window.PrisvaEmbedBridge.postMessage(JSON.stringify({ type: 'error' }));
            }
          });
        }
        document.querySelectorAll('video').forEach(attachVideoHooks);
        try {
          new MutationObserver(function(muts) {
            document.querySelectorAll('video').forEach(attachVideoHooks);
            stripClickjackOverlays();
          }).observe(document.documentElement || document.body, { childList: true, subtree: true });
        } catch (_) {}
      })();
    ''';
    try {
      await _controller?.runJavaScript(js);
    } catch (_) {}
  }

  void _handleBridgeMessage(String raw) {
    if (_bridgeDetached) return;
    final parsed = EmbedWebViewPlayer.parseBridgePayload(raw);
    if (parsed == null) return;
    if (parsed.ended) {
      widget.onEnded();
      return;
    }
    if (parsed.error != null) {
      widget.onError(parsed.error!);
      return;
    }
    if (parsed.position != null && parsed.duration != null) {
      widget.onProgress(parsed.position!, parsed.duration!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (_platformUnavailable || _controller == null) {
      return Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.ondemand_video_rounded,
              size: 48,
              color: tokens.accentPrimary,
            ),
            SizedBox(height: tokens.gutterSm),
            Text(
              'Embed Player Ready (${widget.embedUri.host})',
              style: tokens.titleCard.copyWith(color: tokens.heroTextPrimary),
            ),
          ],
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        WebViewWidget(controller: _controller!),
        if (_isLoading)
          PrisvaBrandedLoader(
            title: 'Loading Stream',
            subtitle: widget.embedUri.host,
          ),
        if (_blockedRedirects > 0)
          Positioned(
            bottom: 16,
            left: 16,
            child: Semantics(
              label: 'Blocked $_blockedRedirects popup redirects',
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.74),
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 14,
                      color: tokens.success,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Blocked $_blockedRedirects popup(s)',
                      style: tokens.badgeMicro.copyWith(
                        color: tokens.heroTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
