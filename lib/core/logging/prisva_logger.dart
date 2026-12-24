import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'package:prisva_app/core/security/prisva_security_guard.dart';

@immutable
class PrisvaLogEntry {
  const PrisvaLogEntry({
    required this.timestamp,
    required this.tag,
    required this.level,
    required this.message,
  });

  final String timestamp;
  final String tag;
  final String level; // INFO | ERROR
  final String message;

  String formatLine() => '[$timestamp] [Prisva][$level][$tag] $message';
}

/// Structured, secret-redacted logger with bounded ring buffer for `adb logcat`
/// and in-app AI/developer diagnostics.
class PrisvaLogger {
  PrisvaLogger._();

  static const int _maxEntries = 120;
  static final ListQueue<PrisvaLogEntry> _buffer = ListQueue<PrisvaLogEntry>();

  static List<PrisvaLogEntry> get recentLogs =>
      List.unmodifiable(_buffer.toList().reversed);

  static List<PrisvaLogEntry> get errorLogs => List.unmodifiable(
    _buffer.where((e) => e.level == 'ERROR').toList().reversed,
  );

  static void clear() => _buffer.clear();

  static String exportDiagnosticsText({int limit = 40}) {
    final entries = recentLogs.take(limit).toList();
    if (entries.isEmpty) return 'No runtime logs recorded yet.';
    return entries.map((e) => e.formatLine()).join('\n');
  }

  static void log(String tag, String message) {
    _append('INFO', tag, message);
  }

  static void error(String tag, String message, [Object? err, StackTrace? st]) {
    final safeErr = err != null
        ? PrisvaSecurityGuard.redactSecrets(err.toString())
        : null;
    _append('ERROR', tag, '$message${safeErr != null ? ' | $safeErr' : ''}');
    if (st != null && kDebugMode) {
      debugPrint(st.toString());
    }
  }

  static void _append(String level, String tag, String rawMessage) {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    final ms = now.millisecond.toString().padLeft(3, '0');
    final ts = '$hh:$mm:$ss.$ms';
    final safe = PrisvaSecurityGuard.redactSecrets(rawMessage);
    final entry = PrisvaLogEntry(
      timestamp: ts,
      tag: tag,
      level: level,
      message: safe,
    );
    if (_buffer.length >= _maxEntries) {
      _buffer.removeFirst();
    }
    _buffer.addLast(entry);
    debugPrint(entry.formatLine());
  }
}
