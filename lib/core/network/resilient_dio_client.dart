import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/doh_resolver.dart';
import 'package:prisva_app/core/security/ip_cidr_guard.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';

/// Builds a hardened Dio client with built-in DoH DNS-poisoning bypass,
/// manual hop-by-hop redirect SSRF validation, streamed 2MB payload caps,
/// strict timeouts, backoff retries, and secret redaction.
class ResilientDioClient {
  ResilientDioClient({Dio? dio, this._hostLookup})
    : _customDio = dio,
      _publicDio = dio ?? _createDefaultDio(allowLocalNetwork: false),
      _lanDio = dio ?? _createDefaultDio(allowLocalNetwork: true);

  static const int maxJsonBytes = 2 * 1024 * 1024; // 2 MB cap against OOM
  static const int maxRedirects = 5;

  static const Set<String> _sensitiveCrossOriginHeaders = {
    'authorization',
    'proxy-authorization',
    'cookie',
    'set-cookie',
    'x-api-key',
    'x-emby-token',
    'x-plex-token',
    'referer',
    'origin',
  };

  final Dio? _customDio;
  final Dio _publicDio;
  final Dio _lanDio;
  final HostLookupCallback? _hostLookup;

  Dio _clientFor({required bool allowLocalNetwork}) =>
      _customDio ?? (allowLocalNetwork ? _lanDio : _publicDio);

  static Dio _createDefaultDio({required bool allowLocalNetwork}) {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 7),
        receiveTimeout: const Duration(seconds: 12),
        sendTimeout: const Duration(seconds: 7),
        followRedirects: false,
        maxRedirects: 0,
        responseType: ResponseType.stream,
        headers: const {
          'Accept': 'application/json',
          'User-Agent': 'Prisva-Android/1.0',
        },
        validateStatus: (status) => status != null && status < 500,
      ),
    );

    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () => DohResolver.configureHttpClient(
        HttpClient(),
        enforceSocketIpGuard: true,
        allowLocalNetwork: allowLocalNetwork,
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers.remove('Cookie');
          options.headers.remove('cookie');
          handler.next(options);
        },
        onError: (err, handler) {
          final redacted = PrisvaSecurityGuard.redactSecrets(
            err.message ?? err.type.name,
          );
          _logNetErrorThrottled(
            '${err.requestOptions.uri.host}:$redacted',
            redacted,
          );
          handler.next(err);
        },
      ),
    );
    return dio;
  }

  static final Map<String, DateTime> _lastNetLogAt = {};

  static void _logNetErrorThrottled(String key, String message) {
    final now = DateTime.now();
    final prev = _lastNetLogAt[key];
    if (prev != null && now.difference(prev) < const Duration(seconds: 8)) {
      return;
    }
    if (_lastNetLogAt.length > 40) {
      _lastNetLogAt.clear();
    }
    _lastNetLogAt[key] = now;
    PrisvaLogger.log('Net', 'Request error: $message');
  }

  Future<void> _assertSafeTarget(
    Uri uri, {
    required bool allowLocalNetwork,
    required RequestOptions requestOptions,
    bool allowUnresolvedDns = false,
  }) async {
    final valid = PrisvaSecurityGuard.validateExternalUrl(
      uri.toString(),
      allowLocalNetwork: allowLocalNetwork,
    );
    if (valid == null) {
      throw DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.badResponse,
        error: 'Blocked unsafe target or redirect URL',
      );
    }

    if (_hostLookup != null) {
      final dnsResult = await IpCidrGuard.verifyHostAddressesDetailed(
        uri.host,
        allowLocalNetwork: allowLocalNetwork,
        lookup: _hostLookup,
      );
      if (dnsResult == DnsVerifyResult.blockedRestrictedIp) {
        throw DioException(
          requestOptions: requestOptions,
          type: DioExceptionType.connectionError,
          error: 'Blocked private or reserved DNS target IP',
        );
      }
      if (dnsResult == DnsVerifyResult.lookupFailed && !allowUnresolvedDns) {
        throw DioException(
          requestOptions: requestOptions,
          type: DioExceptionType.connectionError,
          error: 'DNS resolution failed for ${uri.host}',
        );
      }
    }
  }

  static Map<String, String> _stripCrossOriginHeaders(
    Map<String, String> headers,
  ) {
    final next = <String, String>{};
    for (final entry in headers.entries) {
      if (!_sensitiveCrossOriginHeaders.contains(entry.key.toLowerCase())) {
        next[entry.key] = entry.value;
      }
    }
    return next;
  }

  Future<({Response<ResponseBody> response, Uint8List bytes})>
  _fetchStreamWithRedirects(
    Uri initialUrl, {
    required String method,
    Map<String, String>? headers,
    Object? body,
    required bool allowLocalNetwork,
    required int maxBytes,
    CancelToken? cancelToken,
  }) async {
    var currentUri = initialUrl;
    var activeHeaders = <String, String>{...?headers};
    activeHeaders.removeWhere((k, _) => k.toLowerCase() == 'cookie');

    for (var hop = 0; hop <= maxRedirects; hop++) {
      await _assertSafeTarget(
        currentUri,
        allowLocalNetwork: allowLocalNetwork,
        requestOptions: RequestOptions(path: currentUri.toString()),
        allowUnresolvedDns: true,
      );

      final hopCancel = cancelToken ?? CancelToken();
      final client = _clientFor(allowLocalNetwork: allowLocalNetwork);
      final response = await client.requestUri<ResponseBody>(
        currentUri,
        data: body,
        cancelToken: hopCancel,
        options: Options(
          method: method,
          headers: activeHeaders,
          followRedirects: false,
          maxRedirects: 0,
          responseType: ResponseType.stream,
          validateStatus: (status) => status != null && status < 500,
        ),
      );

      final code = response.statusCode ?? 0;
      if (code == 301 ||
          code == 302 ||
          code == 303 ||
          code == 307 ||
          code == 308) {
        // Close unused redirect body stream immediately without buffering.
        await response.data?.stream.listen((_) {}).cancel();

        final location = response.headers.value('location')?.trim();
        if (location == null || location.isEmpty) {
          throw DioException(
            requestOptions: response.requestOptions,
            type: DioExceptionType.badResponse,
            error: 'Redirect response missing Location header',
          );
        }
        if (hop >= maxRedirects) {
          throw DioException(
            requestOptions: response.requestOptions,
            type: DioExceptionType.badResponse,
            error: 'Maximum redirect hops exceeded',
          );
        }

        final nextUri = currentUri.resolve(location);
        if (!PrisvaSecurityGuard.isSameOrigin(currentUri, nextUri)) {
          activeHeaders = _stripCrossOriginHeaders(activeHeaders);
        }
        currentUri = nextUri;
        continue;
      }

      final lengthHeader = response.headers.value('content-length');
      final declaredLen = int.tryParse(lengthHeader ?? '');
      if (declaredLen != null && declaredLen > maxBytes) {
        await response.data?.stream.listen((_) {}).cancel();
        throw DioException(
          requestOptions: response.requestOptions,
          type: DioExceptionType.badResponse,
          error: 'Payload exceeds 2MB safety cap',
        );
      }

      final payload = await _readStreamBounded(
        response.data,
        maxBytes: maxBytes,
        requestOptions: response.requestOptions,
        cancelToken: hopCancel,
      );
      return (response: response, bytes: payload);
    }

    throw DioException(
      requestOptions: RequestOptions(path: currentUri.toString()),
      type: DioExceptionType.badResponse,
      error: 'Maximum redirect hops exceeded',
    );
  }

  static Future<Uint8List> _readStreamBounded(
    ResponseBody? body, {
    required int maxBytes,
    required RequestOptions requestOptions,
    required CancelToken cancelToken,
  }) async {
    if (body == null) return Uint8List(0);
    final builder = BytesBuilder(copy: false);
    final subCompleter = Completer<Uint8List>();
    late final StreamSubscription<Uint8List> sub;

    sub = body.stream.listen(
      (chunk) {
        if (builder.length + chunk.length > maxBytes) {
          sub.cancel();
          if (!cancelToken.isCancelled) {
            cancelToken.cancel('Payload exceeds 2MB safety cap');
          }
          if (!subCompleter.isCompleted) {
            subCompleter.completeError(
              DioException(
                requestOptions: requestOptions,
                type: DioExceptionType.badResponse,
                error: 'Payload exceeds 2MB safety cap',
              ),
            );
          }
          return;
        }
        builder.add(chunk);
      },
      onError: (Object err, StackTrace st) {
        if (!subCompleter.isCompleted) {
          subCompleter.completeError(err, st);
        }
      },
      onDone: () {
        if (!subCompleter.isCompleted) {
          subCompleter.complete(builder.takeBytes());
        }
      },
      cancelOnError: true,
    );

    return subCompleter.future;
  }

  Future<Response<dynamic>> getJson(
    Uri url, {
    Map<String, String>? headers,
    int maxRetries = 2,
    bool allowLocalNetwork = false,
    CancelToken? cancelToken,
  }) async {
    int attempt = 0;
    while (true) {
      try {
        final result = await _fetchStreamWithRedirects(
          url,
          method: 'GET',
          headers: headers,
          allowLocalNetwork: allowLocalNetwork,
          maxBytes: maxJsonBytes,
          cancelToken: cancelToken,
        );
        final text = utf8.decode(result.bytes, allowMalformed: true);
        dynamic parsed;
        if (text.trim().isNotEmpty) {
          try {
            parsed = jsonDecode(text);
          } on FormatException {
            parsed = text;
          }
        }
        return Response<dynamic>(
          data: parsed,
          headers: result.response.headers,
          requestOptions: result.response.requestOptions,
          statusCode: result.response.statusCode,
          statusMessage: result.response.statusMessage,
          redirects: result.response.redirects,
          extra: result.response.extra,
        );
      } on DioException catch (e) {
        if (attempt >= maxRetries || !_shouldRetry(e)) rethrow;
        if (e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout) {
          DohResolver.rotateOrInvalidate(url.host);
        }
        attempt += 1;
        await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
      }
    }
  }

  Future<Response<dynamic>> postJson(
    Uri url, {
    required Map<String, dynamic> body,
    Map<String, String>? headers,
    int maxRetries = 2,
    bool allowLocalNetwork = false,
    CancelToken? cancelToken,
  }) async {
    int attempt = 0;
    while (true) {
      try {
        await _assertSafeTarget(
          url,
          allowLocalNetwork: allowLocalNetwork,
          requestOptions: RequestOptions(path: url.toString()),
          allowUnresolvedDns: true,
        );
        final client = _clientFor(allowLocalNetwork: allowLocalNetwork);
        final cleanHeaders = <String, String>{
          'Content-Type': 'application/json',
          ...?headers,
        }..removeWhere((k, _) => k.toLowerCase() == 'cookie');
        final response = await client.postUri<ResponseBody>(
          url,
          data: jsonEncode(body),
          cancelToken: cancelToken,
          options: Options(
            followRedirects: false,
            maxRedirects: 0,
            responseType: ResponseType.stream,
            headers: cleanHeaders,
          ),
        );
        final status = response.statusCode ?? 0;
        if (status == 429 && attempt < maxRetries) {
          await response.data?.stream.listen((_) {}).cancel();
          attempt += 1;
          await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
          continue;
        }
        final lengthHeader = response.headers.value('content-length');
        final declaredLen = int.tryParse(lengthHeader ?? '');
        if (declaredLen != null && declaredLen > maxJsonBytes) {
          await response.data?.stream.listen((_) {}).cancel();
          throw DioException(
            requestOptions: response.requestOptions,
            type: DioExceptionType.badResponse,
            error: 'Payload exceeds 2MB safety cap',
          );
        }
        final payload = await _readStreamBounded(
          response.data,
          maxBytes: maxJsonBytes,
          requestOptions: response.requestOptions,
          cancelToken: cancelToken ?? CancelToken(),
        );
        final text = utf8.decode(payload, allowMalformed: true);
        dynamic parsed;
        if (text.trim().isNotEmpty) {
          try {
            parsed = jsonDecode(text);
          } on FormatException {
            parsed = text;
          }
        }
        return Response<dynamic>(
          data: parsed,
          headers: response.headers,
          requestOptions: response.requestOptions,
          statusCode: response.statusCode,
          statusMessage: response.statusMessage,
          extra: response.extra,
        );
      } on DioException catch (e) {
        if (attempt >= maxRetries || !_shouldRetry(e)) rethrow;
        if (e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout) {
          DohResolver.rotateOrInvalidate(url.host);
        }
        attempt += 1;
        await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
      }
    }
  }

  /// Sends a lightweight binary/HEAD probe for image CDNs and endpoint checks.
  Future<Response<List<int>>> probeBytes(
    Uri url, {
    Map<String, String>? headers,
    bool allowLocalNetwork = false,
  }) async {
    final result = await _fetchStreamWithRedirects(
      url,
      method: 'GET',
      headers: headers,
      allowLocalNetwork: allowLocalNetwork,
      maxBytes: maxJsonBytes,
    );
    return Response<List<int>>(
      data: result.bytes,
      headers: result.response.headers,
      requestOptions: result.response.requestOptions,
      statusCode: result.response.statusCode,
      statusMessage: result.response.statusMessage,
    );
  }

  /// Fetches plain text payloads (.m3u8, .js) with redirect checks and streamed 2MB cap.
  Future<Response<String>> getText(
    Uri url, {
    Map<String, String>? headers,
    int maxRetries = 2,
    bool allowLocalNetwork = false,
    CancelToken? cancelToken,
  }) async {
    int attempt = 0;
    while (true) {
      try {
        final result = await _fetchStreamWithRedirects(
          url,
          method: 'GET',
          headers: {
            'Accept': 'text/plain, application/javascript, */*',
            ...?headers,
          },
          allowLocalNetwork: allowLocalNetwork,
          maxBytes: maxJsonBytes,
          cancelToken: cancelToken,
        );
        final text = utf8.decode(result.bytes, allowMalformed: true);
        return Response<String>(
          data: text,
          headers: result.response.headers,
          requestOptions: result.response.requestOptions,
          statusCode: result.response.statusCode,
          statusMessage: result.response.statusMessage,
        );
      } on DioException catch (e) {
        if (attempt >= maxRetries || !_shouldRetry(e)) rethrow;
        if (e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout) {
          DohResolver.rotateOrInvalidate(url.host);
        }
        attempt += 1;
        await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
      }
    }
  }

  /// Validates any 3xx redirect chain for download targets before handing off to WorkManager.
  Future<Uri> resolveSafeDownloadUri(
    Uri initialUrl, {
    Map<String, String>? headers,
    bool allowLocalNetwork = false,
  }) async {
    var currentUri = initialUrl;
    var activeHeaders = <String, String>{...?headers};
    activeHeaders.removeWhere((k, _) => k.toLowerCase() == 'cookie');

    for (var hop = 0; hop <= maxRedirects; hop++) {
      await _assertSafeTarget(
        currentUri,
        allowLocalNetwork: allowLocalNetwork,
        requestOptions: RequestOptions(path: currentUri.toString()),
        allowUnresolvedDns: true,
      );
      try {
        final client = _clientFor(allowLocalNetwork: allowLocalNetwork);
        final res = await client.requestUri<List<int>>(
          currentUri,
          options: Options(
            method: 'HEAD',
            headers: activeHeaders,
            followRedirects: false,
            maxRedirects: 0,
            responseType: ResponseType.bytes,
            validateStatus: (s) => s != null && s < 500,
          ),
        );
        final code = res.statusCode ?? 0;
        if (code == 301 ||
            code == 302 ||
            code == 303 ||
            code == 307 ||
            code == 308) {
          final loc = res.headers.value('location')?.trim();
          if (loc == null || loc.isEmpty || hop >= maxRedirects) {
            throw DioException(
              requestOptions: res.requestOptions,
              type: DioExceptionType.badResponse,
              error: 'Unsafe or invalid download redirect',
            );
          }
          final nextUri = currentUri.resolve(loc);
          if (!PrisvaSecurityGuard.isSameOrigin(currentUri, nextUri)) {
            activeHeaders = _stripCrossOriginHeaders(activeHeaders);
          }
          currentUri = nextUri;
          continue;
        }
        return currentUri;
      } catch (e) {
        if (e is DioException &&
            (e.type == DioExceptionType.badResponse ||
                e.type == DioExceptionType.connectionError)) {
          final msg = e.error?.toString() ?? '';
          if (msg.contains('Blocked') ||
              msg.contains('Unsafe') ||
              msg.contains('redirect')) {
            rethrow;
          }
        }
        // If HEAD is unsupported or mocked offline, keep the validated target URI.
        return currentUri;
      }
    }
    return currentUri;
  }

  static bool _shouldRetry(DioException e) {
    return e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError ||
        e.response?.statusCode == 429;
  }
}

final resilientDioClientProvider = Provider<ResilientDioClient>((ref) {
  return ResilientDioClient();
});
