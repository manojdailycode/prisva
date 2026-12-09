import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

enum PrisvaNetworkFailureKind {
  noInternet,
  timeoutOrBlocked,
  serverUnavailable,
}

/// Lightweight connectivity and error-classification helper for honest user recovery.
class PrisvaNetworkCheck {
  PrisvaNetworkCheck._();

  /// Checks whether external DNS / internet resolution works right now.
  /// Returns `false` quickly on Airplane Mode, Wi-Fi loss, or captive portals.
  static Future<bool> hasInternet({
    Duration timeout = const Duration(seconds: 2),
  }) async {
    try {
      final results = await InternetAddress.lookup('one.one.one.one')
          .timeout(timeout);
      if (results.isNotEmpty && results.first.rawAddress.isNotEmpty) {
        return true;
      }
    } catch (_) {
      // Try secondary lookup before reporting offline.
    }
    try {
      final results = await InternetAddress.lookup('dns.google')
          .timeout(timeout);
      return results.isNotEmpty && results.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static PrisvaNetworkFailureKind classifyError(
    Object? error, {
    required bool internetReachable,
  }) {
    if (!internetReachable) return PrisvaNetworkFailureKind.noInternet;
    if (error is SocketException) {
      return PrisvaNetworkFailureKind.noInternet;
    }
    if (error is TimeoutException) {
      return PrisvaNetworkFailureKind.timeoutOrBlocked;
    }
    if (error is DioException) {
      switch (error.type) {
        case DioExceptionType.connectionError:
          return PrisvaNetworkFailureKind.noInternet;
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.transformTimeout:
          return PrisvaNetworkFailureKind.timeoutOrBlocked;
        case DioExceptionType.badCertificate:
        case DioExceptionType.badResponse:
        case DioExceptionType.cancel:
        case DioExceptionType.unknown:
          return PrisvaNetworkFailureKind.serverUnavailable;
      }
    }
    return PrisvaNetworkFailureKind.serverUnavailable;
  }
}
