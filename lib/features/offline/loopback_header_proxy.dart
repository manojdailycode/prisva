import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/security/ip_cidr_guard.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';

/// Session-scoped loopback (`127.0.0.1`) HTTP header relay for external video
/// players (VLC / MX Player) that drop `Referer` and `User-Agent` on Android
/// `ACTION_VIEW` intents. Enforces manual redirect validation, cross-origin header
/// stripping, DNS CIDR checks, and a 2MB playlist cap.
class LoopbackHeaderProxy {
  LoopbackHeaderProxy._({
    required this._server,
    required this._token,
    required Uri targetUri,
    required Map<String, String> headers,
    required this._idleTimeout,
    required this._allowLocalNetwork,
    this._hostLookup,
    this._allowLoopbackForTest = false,
  }) : _baseTargetUri = targetUri,
       _headers = Map<String, String>.unmodifiable(headers) {
    _server.listen(_handleRequest, cancelOnError: false);
    _resetIdleTimer();
  }

  static const int maxRedirects = 5;
  static const int maxPlaylistBytes = 2 * 1024 * 1024;
  static final RegExp _hlsUriAttrRegex = RegExp(
    r'URI="([^"]+)"',
    caseSensitive: false,
  );

  static LoopbackHeaderProxy? _activeInstance;

  final HttpServer _server;
  final String _token;
  final Uri _baseTargetUri;
  final Map<String, String> _headers;
  final Duration _idleTimeout;
  final bool _allowLocalNetwork;
  final HostLookupCallback? _hostLookup;
  final bool _allowLoopbackForTest;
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
    bool allowLocalNetwork = false,
    HostLookupCallback? hostLookup,
    @visibleForTesting bool allowLoopbackForTest = false,
    Duration idleTimeout = const Duration(seconds: 60),
  }) async {
    await stopActive();
    final safeUri = allowLoopbackForTest
        ? _validateForTestOrPolicy(
            targetUri,
            allowLocalNetwork: allowLocalNetwork,
          )
        : PrisvaSecurityGuard.validateMediaUri(
            targetUri.toString(),
            allowLocalNetwork: allowLocalNetwork,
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
        allowLocalNetwork: allowLocalNetwork,
        hostLookup: hostLookup,
        allowLoopbackForTest: allowLoopbackForTest,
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

  static Uri? _validateForTestOrPolicy(
    Uri uri, {
    required bool allowLocalNetwork,
  }) {
    if ((uri.scheme == 'http' || uri.scheme == 'https') &&
        (uri.host == '127.0.0.1' || uri.host == 'localhost')) {
      return uri;
    }
    return PrisvaSecurityGuard.validateMediaUri(
      uri.toString(),
      allowLocalNetwork: allowLocalNetwork,
    );
  }

  Uri? _validateProxyUri(String rawUrl) {
    final parsed = Uri.tryParse(rawUrl.trim());
    if (parsed == null) return null;
    if (_allowLoopbackForTest) {
      return _validateForTestOrPolicy(
        parsed,
        allowLocalNetwork: _allowLocalNetwork,
      );
    }
    return PrisvaSecurityGuard.validateMediaUri(
      rawUrl,
      allowLocalNetwork: _allowLocalNetwork,
    );
  }

  Future<({HttpClientResponse response, Uri finalUri})?>
  _openWithSafeRedirects({
    required String method,
    required Uri initialUri,
    required String? rangeHeader,
  }) async {
    var currentUri = initialUri;
    var activeHeaders = Map<String, String>.from(_headers);

    for (var hop = 0; hop <= maxRedirects; hop++) {
      final safeUri = _validateProxyUri(currentUri.toString());
      if (safeUri == null) return null;

      if (!_allowLoopbackForTest) {
        final ipOk = await IpCidrGuard.verifyHostAddresses(
          safeUri.host,
          allowLocalNetwork: _allowLocalNetwork,
          lookup: _hostLookup,
        );
        if (!ipOk) return null;
      }

      final req = await _httpClient.openUrl(method, safeUri);
      req.followRedirects = false;
      for (final h in activeHeaders.entries) {
        req.headers.set(h.key, h.value);
      }
      if (rangeHeader != null && rangeHeader.isNotEmpty) {
        req.headers.set(HttpHeaders.rangeHeader, rangeHeader);
      }

      final res = await req.close();
      final code = res.statusCode;
      if (code == HttpStatus.movedPermanently ||
          code == HttpStatus.found ||
          code == HttpStatus.seeOther ||
          code == HttpStatus.temporaryRedirect ||
          code == 308) {
        await res.drain<void>().catchError((_) {});
        final location = res.headers.value(HttpHeaders.locationHeader)?.trim();
        if (location == null || location.isEmpty || hop >= maxRedirects) {
          return null;
        }
        final nextUri = safeUri.resolve(location);
        if (!PrisvaSecurityGuard.isSameOrigin(safeUri, nextUri)) {
          activeHeaders = const <String, String>{};
        }
        currentUri = nextUri;
        continue;
      }

      return (response: res, finalUri: safeUri);
    }
    return null;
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
        ? _validateProxyUri(rawTarget)
        : _baseTargetUri;
    if (targetUri == null) {
      request.response.statusCode = HttpStatus.badRequest;
      await request.response.close();
      return;
    }

    try {
      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      final opened = await _openWithSafeRedirects(
        method: request.method,
        initialUri: targetUri,
        rangeHeader: rangeHeader,
      );
      if (opened == null) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }

      final upstreamRes = opened.response;
      final finalUri = opened.finalUri;

      final contentType = upstreamRes.headers.value(
        HttpHeaders.contentTypeHeader,
      );
      final isPlaylist =
          finalUri.path.toLowerCase().endsWith('.m3u8') ||
          (contentType?.toLowerCase().contains('mpegurl') ?? false);

      if (isPlaylist && request.method == 'GET') {
        if (upstreamRes.headers.contentLength > maxPlaylistBytes) {
          await upstreamRes.drain<void>().catchError((_) {});
          request.response.statusCode = HttpStatus.requestEntityTooLarge;
          await request.response.close();
          return;
        }
        final rawBytes = await _readBoundedResponse(
          upstreamRes,
          maxPlaylistBytes,
        );
        if (rawBytes == null) {
          request.response.statusCode = HttpStatus.requestEntityTooLarge;
          await request.response.close();
          return;
        }
        request.response.statusCode = upstreamRes.statusCode;
        if (contentType != null) {
          request.response.headers.set(
            HttpHeaders.contentTypeHeader,
            contentType,
          );
        }
        final rawText = utf8.decode(rawBytes, allowMalformed: true);
        final rewritten = _rewritePlaylist(rawText, finalUri);
        final outBytes = utf8.encode(rewritten);
        request.response.headers.contentLength = outBytes.length;
        request.response.add(outBytes);
        await request.response.close();
        return;
      }

      request.response.statusCode = upstreamRes.statusCode;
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

  static Future<Uint8List?> _readBoundedResponse(
    HttpClientResponse response,
    int maxBytes,
  ) async {
    final builder = BytesBuilder(copy: false);
    final completer = Completer<Uint8List?>();
    late final StreamSubscription<List<int>> sub;

    sub = response.listen(
      (chunk) {
        if (builder.length + chunk.length > maxBytes) {
          sub.cancel();
          if (!completer.isCompleted) completer.complete(null);
          return;
        }
        builder.add(chunk);
      },
      onError: (_) {
        if (!completer.isCompleted) completer.complete(null);
      },
      onDone: () {
        if (!completer.isCompleted) completer.complete(builder.takeBytes());
      },
      cancelOnError: true,
    );
    return completer.future;
  }

  String rewritePlaylistForTest(String rawText, Uri playlistUri) =>
      _rewritePlaylist(rawText, playlistUri);

  String _rewritePlaylist(String rawText, Uri playlistUri) {
    final lines = rawText.split('\n');
    final rewritten = <String>[];
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        rewritten.add(rawLine);
        continue;
      }
      if (line.startsWith('#')) {
        if (line.contains('URI=')) {
          var droppedUnsafe = false;
          final replaced = rawLine.replaceAllMapped(_hlsUriAttrRegex, (match) {
            final resolved = playlistUri.resolve(match.group(1)!);
            final safe = _validateProxyUri(resolved.toString());
            if (safe == null) {
              droppedUnsafe = true;
              return 'URI=""';
            }
            return 'URI="http://127.0.0.1:${_server.port}/s/$_token/seg?url=${Uri.encodeQueryComponent(safe.toString())}"';
          });
          rewritten.add(droppedUnsafe ? '# blocked unsafe tag URI' : replaced);
        } else {
          rewritten.add(rawLine);
        }
        continue;
      }
      final resolved = playlistUri.resolve(line);
      final safe = _validateProxyUri(resolved.toString());
      if (safe == null) {
        rewritten.add('# blocked unsafe URI');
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
