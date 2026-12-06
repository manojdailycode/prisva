import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/doh_resolver.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';

/// Builds a hardened Dio client with built-in DoH DNS-poisoning bypass,
/// strict timeouts, backoff retries, response caps, and secret redaction.
class ResilientDioClient {
  ResilientDioClient({Dio? dio}) : _dio = dio ?? _createDefaultDio();

  static const int maxJsonBytes = 2 * 1024 * 1024; // 2 MB cap against OOM
  final Dio _dio;

  static Dio _createDefaultDio() {
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 7),
        receiveTimeout: const Duration(seconds: 12),
        sendTimeout: const Duration(seconds: 7),
        responseType: ResponseType.json,
        headers: const {
          'Accept': 'application/json',
          'User-Agent': 'Prisva-Android/1.0',
        },
        validateStatus: (status) => status != null && status < 500,
      ),
    );

    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () => DohResolver.configureHttpClient(HttpClient()),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers.remove('Cookie');
          options.headers.remove('cookie');
          handler.next(options);
        },
        onError: (err, handler) {
          PrisvaLogger.log(
            'Net',
            'Request error: ${PrisvaSecurityGuard.redactSecrets(err.message ?? err.type.name)}',
          );
          handler.next(err);
        },
      ),
    );
    return dio;
  }

  Future<Response<dynamic>> getJson(
    Uri url, {
    Map<String, String>? headers,
    int maxRetries = 1,
    CancelToken? cancelToken,
  }) async {
    int attempt = 0;
    while (true) {
      try {
        final response = await _dio.getUri<dynamic>(
          url,
          cancelToken: cancelToken,
          options: Options(headers: headers),
        );
        final lengthHeader = response.headers.value('content-length');
        final contentLength = int.tryParse(lengthHeader ?? '');
        if (contentLength != null && contentLength > maxJsonBytes) {
          throw DioException(
            requestOptions: response.requestOptions,
            error: 'Payload exceeds 2MB safety cap',
          );
        }
        return response;
      } on DioException catch (e) {
        if (attempt >= maxRetries || !_shouldRetry(e)) rethrow;
        attempt += 1;
        await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
      }
    }
  }

  Future<Response<dynamic>> postJson(
    Uri url, {
    required Map<String, dynamic> body,
    Map<String, String>? headers,
    CancelToken? cancelToken,
  }) {
    return _dio.postUri<dynamic>(
      url,
      data: body,
      cancelToken: cancelToken,
      options: Options(
        headers: {'Content-Type': 'application/json', ...?headers},
      ),
    );
  }

  /// Sends a lightweight binary/HEAD probe for image CDNs and endpoint checks.
  Future<Response<List<int>>> probeBytes(
    Uri url, {
    Map<String, String>? headers,
  }) {
    return _dio.getUri<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        headers: headers,
      ),
    );
  }

  /// Fetches plain text payloads (.m3u8, .js) with the same 2MB safety cap.
  Future<Response<String>> getText(
    Uri url, {
    Map<String, String>? headers,
    int maxRetries = 1,
    CancelToken? cancelToken,
  }) async {
    int attempt = 0;
    while (true) {
      try {
        final response = await _dio.getUri<String>(
          url,
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.plain,
            headers: {
              'Accept': 'text/plain, application/javascript, */*',
              ...?headers,
            },
          ),
        );
        final bodyLength = response.data?.length ?? 0;
        if (bodyLength > maxJsonBytes) {
          throw DioException(
            requestOptions: response.requestOptions,
            error: 'Text payload exceeds 2MB safety cap',
          );
        }
        return response;
      } on DioException catch (e) {
        if (attempt >= maxRetries || !_shouldRetry(e)) rethrow;
        attempt += 1;
        await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
      }
    }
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
