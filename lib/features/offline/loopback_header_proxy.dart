import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';

/// Session-scoped loopback (`127.0.0.1`) HTTP header relay for external video
/// players (VLC / MX Player) that drop `Referer` and `User-Agent` on Android
/// `ACTION_VIEW` intents.
class LoopbackHeaderProxy {
  LoopbackHeaderProxy._({
    required HttpServer server,
    required String token,
    required Uri targetUri,
    required Map<String, String> headers,
    required Duration idleTimeout,
  }) : _server = server,
       _token = token,
       _baseTargetUri = targetUri,
       _headers = Map<String, String>.unmodifiable(headers),
       _idleTimeout = idleTimeout {
    _server.listen(_handleRequest, cancelOnError: false);
    _resetIdleTimer();
  }

  static LoopbackHeaderProxy? _activeInstance;

  final HttpServer _server;
  final String _token;
  final Uri _baseTargetUri;
  final Map<String, String> _headers;
  final Duration _idleTimeout;
  final HttpClient _httpClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);
  Timer? _idleTimer;
  bool _closed = false;

  Uri get entryUri => Uri.parse(
    'http://127.0.0.1:${_server.port}/s/$_token/stream?url=${Uri.encodeQueryComponent(_baseTargetUri.toString())}',
  );

  bool get isClosed => _closed;

  /// Spins up a silent session-scoped loopback relay for [targetUri] with
  /// custom [headers], replacing any older idle relay cleanly.
  static Future<LoopbackHeaderProxy?> start({
    required Uri targetUri,
    required Map<String, String> headers,
    Duration idleTimeout = const Duration(seconds: 60),
  }) async {
    await stopActive();
    final safeUri = PrisvaSecurityGuard.validateMediaUri(
      targetUri.toString(),
      allowHttpStream: true,
    );
    if (safeUri == null) return null;

    final cleanHeaders = <String, String>{};
    for (final entry in headers.entries) {
      final k = entry.key.trim();
      final lower = k.toLowerCase();
      final v = entry.value.trim();
      if (k.isEmpty ||
          v.isEmpty ||
          lower == 'host' ||
          lower == 'cookie' ||
          lower == 'set-cookie') {
        continue;
      }
      cleanHeaders[k] = PrisvaSecurityGuard.sanitizeText(v, maxLength: 512);
    }

    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final token = _randomToken();
      final proxy = LoopbackHeaderProxy._(
        server: server,
        token: token,
        targetUri: safeUri,
        headers: cleanHeaders,
        idleTimeout: idleTimeout,
      );
      _activeInstance = proxy;
      return proxy;
    } catch (e) {
      PrisvaLogger.error('VLCProxy', 'Loopback proxy bind failed', e);
      return null;
    }
  }

  static Future<void> stopActive() async {
    final prev = _activeInstance;
    _activeInstance = null;
    if (prev != null) {
      await prev.dispose();
    }
  }

  static String _randomToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  void _resetIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(_idleTimeout, () {
      unawaited(dispose());
    });
  }

  Future<void> _handleRequest(HttpRequest request) async {
    if (_closed) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
      return;
    }
    _resetIdleTimer();

    if (request.method != 'GET' && request.method != 'HEAD') {
      request.response.statusCode = HttpStatus.methodNotAllowed;
      await request.response.close();
      return;
    }

    final expectedPrefix = '/s/$_token/';
    if (!request.uri.path.startsWith(expectedPrefix)) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }

    final rawTarget = request.uri.queryParameters['url'];
    final targetUri = rawTarget != null
        ? PrisvaSecurityGuard.validateMediaUri(rawTarget, allowHttpStream: true)
        : _baseTargetUri;
    if (targetUri == null) {
      request.response.statusCode = HttpStatus.badRequest;
      await request.response.close();
      return;
    }

    try {
      final upstreamReq = await _httpClient.openUrl(request.method, targetUri);
      for (final h in _headers.entries) {
        upstreamReq.headers.set(h.key, h.value);
      }
      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      if (rangeHeader != null && rangeHeader.isNotEmpty) {
        upstreamReq.headers.set(HttpHeaders.rangeHeader, rangeHeader);
      }

      final upstreamRes = await upstreamReq.close();
      request.response.statusCode = upstreamRes.statusCode;

      final contentType = upstreamRes.headers.value(
        HttpHeaders.contentTypeHeader,
      );
      if (contentType != null) {
        request.response.headers.set(
          HttpHeaders.contentTypeHeader,
          contentType,
        );
      }
      final acceptRanges = upstreamRes.headers.value(
        HttpHeaders.acceptRangesHeader,
      );
      if (acceptRanges != null) {
        request.response.headers.set(
          HttpHeaders.acceptRangesHeader,
          acceptRanges,
        );
      }
      final contentRange = upstreamRes.headers.value(
        HttpHeaders.contentRangeHeader,
      );
      if (contentRange != null) {
        request.response.headers.set(
          HttpHeaders.contentRangeHeader,
          contentRange,
        );
      }

      final isPlaylist =
          targetUri.path.toLowerCase().endsWith('.m3u8') ||
          (contentType?.toLowerCase().contains('mpegurl') ?? false);

      if (isPlaylist && request.method == 'GET') {
        final rawText = await utf8.decodeStream(upstreamRes);
        final rewritten = _rewritePlaylist(rawText, targetUri);
        final outBytes = utf8.encode(rewritten);
        request.response.headers.contentLength = outBytes.length;
        request.response.add(outBytes);
        await request.response.close();
        return;
      }

      if (upstreamRes.headers.contentLength >= 0) {
        request.response.headers.contentLength =
            upstreamRes.headers.contentLength;
      }
      await upstreamRes.pipe(request.response);
    } catch (e) {
      PrisvaLogger.error('VLCProxy', 'Upstream relay failed', e);
      try {
        request.response.statusCode = HttpStatus.badGateway;
        await request.response.close();
      } catch (_) {}
    }
  }

  String _rewritePlaylist(String rawText, Uri playlistUri) {
    final lines = rawText.split('\n');
    final rewritten = <String>[];
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) {
        rewritten.add(rawLine);
        continue;
      }
      final resolved = playlistUri.resolve(line);
      final safe = PrisvaSecurityGuard.validateMediaUri(
        resolved.toString(),
        allowHttpStream: true,
      );
      if (safe == null) {
        rewritten.add(rawLine);
        continue;
      }
      rewritten.add(
        'http://127.0.0.1:${_server.port}/s/$_token/seg?url=${Uri.encodeQueryComponent(safe.toString())}',
      );
    }
    return rewritten.join('\n');
  }

  Future<void> dispose() async {
    if (_closed) return;
    _closed = true;
    _idleTimer?.cancel();
    _idleTimer = null;
    if (identical(_activeInstance, this)) {
      _activeInstance = null;
    }
    try {
      _httpClient.close(force: true);
    } catch (_) {}
    try {
      await _server.close(force: true);
    } catch (_) {}
  }
}
