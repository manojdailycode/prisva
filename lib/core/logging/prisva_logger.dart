import 'package:flutter/foundation.dart';

import 'package:prisva_app/core/security/prisva_security_guard.dart';

/// Timestamped logger formatted for clear `adb logcat` filtering with secret redaction.
class PrisvaLogger {
  PrisvaLogger._();

  static void log(String tag, String message) {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    final ms = now.millisecond.toString().padLeft(3, '0');
    final safe = PrisvaSecurityGuard.redactSecrets(message);
    debugPrint('[$hh:$mm:$ss.$ms] [Prisva/$tag] $safe');
  }

  static void error(String tag, String message, [Object? err, StackTrace? st]) {
    final safeErr = err != null
        ? PrisvaSecurityGuard.redactSecrets(err.toString())
        : null;
    log(tag, 'ERROR: $message${safeErr != null ? ' | $safeErr' : ''}');
    if (st != null && kDebugMode) {
      debugPrint(st.toString());
    }
  }
}
