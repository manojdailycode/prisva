import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/security/ip_cidr_guard.dart';

/// Built-in DNS-over-HTTPS (`cloudflare-dns.com` -> `dns.google` fallback)
/// to bypass ISP DNS poisoning (e.g. Jio 49.44.79.236 sinkhole on api.themoviedb.org)
/// while keeping full TLS hostname certificate verification intact.
class DohResolver {
  DohResolver._();

  static const Set<String> _dohProtectedHosts = {
    'api.themoviedb.org',
    'image.tmdb.org',
    'api.jikan.moe',
  };

  static final Map<String, ({String ip, DateTime expiresAt})> _cache = {};

  static bool shouldUseDoh(String host) =>
      _dohProtectedHosts.contains(host.toLowerCase());

  static bool hasCachedResolution(String host) {
    final cached = _cache[host.toLowerCase()];
    return cached != null && cached.expiresAt.isAfter(DateTime.now());
  }

  /// Attaches IPv4 DoH socket resolution with strict SNI + TLS cert validation
  /// onto any [HttpClient] (used by both [ResilientDioClient] and image caches).
  /// When [enforceSocketIpGuard] is true, every non-DoH DNS lookup is verified
  /// against [IpCidrGuard] and connected directly to the validated IP (defeating
  /// DNS rebinding).
  static HttpClient configureHttpClient(
    HttpClient client, {
    bool enforceSocketIpGuard = false,
    bool allowLocalNetwork = false,
  }) {
    client.connectionTimeout = const Duration(seconds: 7);
    client.connectionFactory =
        (Uri uri, String? proxyHost, int? proxyPort) async {
          final host = uri.host;
          dynamic targetHost = host;
          if (proxyHost == null &&
              uri.scheme == 'https' &&
              shouldUseDoh(host)) {
            final dohIp = await resolveIpv4(host);
            if (dohIp != null) targetHost = dohIp;
          } else if (enforceSocketIpGuard && proxyHost == null) {
            final staticClass = IpCidrGuard.classifyHost(host);
            if (staticClass == IpNetworkClass.alwaysBlocked ||
                (staticClass == IpNetworkClass.privateLan &&
                    !allowLocalNetwork)) {
              throw SocketException('Blocked restricted host: $host');
            }
            if (InternetAddress.tryParse(host) == null) {
              final resolved = await InternetAddress.lookup(host);
              InternetAddress? chosen;
              for (final addr in resolved) {
                final cls = IpCidrGuard.classifyAddress(addr);
                if (cls == IpNetworkClass.alwaysBlocked) {
                  throw SocketException(
                    'Blocked restricted resolved IP for $host',
                  );
                }
                if (cls == IpNetworkClass.privateLan && !allowLocalNetwork) {
                  throw SocketException('Blocked private LAN IP for $host');
                }
                chosen ??= addr;
              }
              if (chosen != null) targetHost = chosen;
            }
          }

          final port = uri.hasPort
              ? uri.port
              : (uri.scheme == 'https' ? 443 : 80);

          Future<Socket> connectSocket() async {
            final raw = await Socket.connect(
              targetHost,
              port,
              timeout: const Duration(seconds: 6),
            );
            if (uri.scheme == 'https') {
              // Explicitly supply real `host` so TLS 1.3 SNI & cert verification run strictly.
              return SecureSocket.secure(raw, host: host);
            }
            return raw;
          }

          return ConnectionTask.fromSocket(connectSocket(), () {});
        };
    return client;
  }

  static Future<String?> resolveIpv4(String host) async {
    final key = host.toLowerCase();
    final cached = _cache[key];
    if (cached != null && cached.expiresAt.isAfter(DateTime.now())) {
      return cached.ip;
    }

    final cfIp = await _queryDoH(
      'https://cloudflare-dns.com/dns-query?name=$key&type=A',
    );
    if (cfIp != null) {
      _cache[key] = (
        ip: cfIp,
        expiresAt: DateTime.now().add(const Duration(minutes: 15)),
      );
      PrisvaLogger.log('DoH', 'Resolved $key via 1.1.1.1 -> $cfIp');
      return cfIp;
    }

    final googleIp = await _queryDoH(
      'https://dns.google/resolve?name=$key&type=A',
    );
    if (googleIp != null) {
      _cache[key] = (
        ip: googleIp,
        expiresAt: DateTime.now().add(const Duration(minutes: 15)),
      );
      PrisvaLogger.log('DoH', 'Resolved $key via dns.google -> $googleIp');
      return googleIp;
    }
    return null;
  }

  static Future<String?> _queryDoH(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set('Accept', 'application/dns-json');
      final res = await req.close().timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;
      final body = await res.transform(utf8.decoder).join();
      final json = jsonDecode(body);
      if (json is! Map<String, dynamic>) return null;
      final answers = json['Answer'];
      if (answers is! List) return null;
      final ipv4Regex = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');
      for (final a in answers.whereType<Map<String, dynamic>>()) {
        final data = a['data']?.toString().trim() ?? '';
        if (a['type'] == 1 &&
            ipv4Regex.hasMatch(data) &&
            IpCidrGuard.classifyHost(data) == IpNetworkClass.publicNetwork) {
          return data;
        }
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

/// Global [HttpOverrides] so `CachedNetworkImage` / poster fetches automatically
/// share the same IPv4 DoH bypass as [ResilientDioClient].
class PrisvaHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return DohResolver.configureHttpClient(super.createHttpClient(context));
  }
}
