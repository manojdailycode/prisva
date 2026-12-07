import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';

typedef EmbedProgressCallback =
    void Function(Duration position, Duration duration);
typedef EmbedPlayerWidgetBuilder =
    Widget Function(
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

/// Sandboxed in-app WebView embed player with popup/off-origin redirect blocking
/// and `postMessage` progress bridge (`vidrift:progress`, `vidrift:state`, `vidrift:ended`).
class EmbedWebViewPlayer extends StatefulWidget {
  const EmbedWebViewPlayer({
    super.key,
    required this.embedUri,
    required this.onProgress,
    required this.onEnded,
    required this.onError,
  });

  final Uri embedUri;
  final EmbedProgressCallback onProgress;
  final VoidCallback onEnded;
  final ValueChanged<String> onError;

  @override
  State<EmbedWebViewPlayer> createState() => _EmbedWebViewPlayerState();
}

class _EmbedWebViewPlayerState extends State<EmbedWebViewPlayer> {
  WebViewController? _controller;
  bool _isLoading = true;
  bool _platformUnavailable = false;
  int _blockedRedirects = 0;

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
      });
      _controller?.loadRequest(widget.embedUri);
    }
  }

  void _initController() {
    if (WebViewPlatform.instance == null) {
      _platformUnavailable = true;
      _isLoading = false;
      return;
    }

    final allowedHost = widget.embedUri.host.toLowerCase();
    final allowedRoot = _registrableSuffix(allowedHost);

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
          onPageFinished: (_) async {
            if (mounted) setState(() => _isLoading = false);
            await _injectPostMessageBridge();
          },
          onWebResourceError: (err) {
            if (err.isForMainFrame ?? false) {
              widget.onError(err.description);
            }
          },
          onNavigationRequest: (request) {
            final target = Uri.tryParse(request.url);
            if (target == null) return NavigationDecision.prevent;
            if (!request.isMainFrame) return NavigationDecision.navigate;

            final safe = PrisvaSecurityGuard.validateMediaUri(
              request.url,
              allowHttpStream: true,
            );
            if (safe == null) {
              _recordBlocked(request.url);
              return NavigationDecision.prevent;
            }
            final targetHost = safe.host.toLowerCase();
            final sameDomain =
                targetHost == allowedHost ||
                targetHost.endsWith('.$allowedRoot') ||
                targetHost == allowedRoot;
            if (!sameDomain) {
              _recordBlocked(request.url);
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(widget.embedUri);

    _controller = controller;
  }

  void _recordBlocked(String url) {
    PrisvaLogger.log('EmbedWebView', 'Blocked off-origin redirect: $url');
    if (mounted) {
      setState(() => _blockedRedirects += 1);
    }
  }

  Future<void> _injectPostMessageBridge() async {
    const js = '''
      (function() {
        if (window.__prisvaBridgeInstalled) return;
        window.__prisvaBridgeInstalled = true;
        window.open = function() { return null; };
        try {
          if (screen && screen.orientation && screen.orientation.lock) {
            screen.orientation.lock = function() { return Promise.resolve(); };
          }
        } catch (_) {}
        window.addEventListener('message', function(event) {
          try {
            if (!event || !event.data) return;
            var payload = typeof event.data === 'string'
              ? JSON.parse(event.data)
              : event.data;
            if (payload && window.PrisvaEmbedBridge) {
              window.PrisvaEmbedBridge.postMessage(JSON.stringify(payload));
            }
          } catch (_) {}
        });
      })();
    ''';
    try {
      await _controller?.runJavaScript(js);
    } catch (_) {}
  }

  void _handleBridgeMessage(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      final type = (decoded['type'] ?? '').toString();
      if (type == 'vidrift:ended' || type == 'ended') {
        widget.onEnded();
        return;
      }
      if (type == 'vidrift:wont-play') {
        widget.onError('No playable stream returned by embed provider.');
        return;
      }
      final currentSec =
          _asDouble(decoded['currentTime']) ??
          _asDouble(decoded['position']) ??
          _asDouble((decoded['data'] as Map?)?['currentTime']);
      final durationSec =
          _asDouble(decoded['duration']) ??
          _asDouble((decoded['data'] as Map?)?['duration']);
      if (currentSec != null && durationSec != null && durationSec > 0) {
        widget.onProgress(
          Duration(milliseconds: (currentSec * 1000).round()),
          Duration(milliseconds: (durationSec * 1000).round()),
        );
      }
    } catch (_) {}
  }

  static double? _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  static String _registrableSuffix(String host) {
    final parts = host.split('.');
    if (parts.length <= 2) return host;
    return parts.sublist(parts.length - 2).join('.');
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
          Center(child: CircularProgressIndicator(color: tokens.accentPrimary)),
        if (_blockedRedirects > 0)
          Positioned(
            bottom: 16,
            left: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                border: Border.all(color: tokens.borderHairline),
              ),
              child: Text(
                'Blocked $_blockedRedirects popup(s)',
                style: tokens.badgeMicro.copyWith(
                  color: tokens.heroTextSecondary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
