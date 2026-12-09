import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/ip_cidr_guard.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/sources/external_source_resolver.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/offline/download_engine.dart';
import 'package:prisva_app/features/offline/loopback_header_proxy.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/player/embed_webview_player.dart';

typedef _MockAdapterHandler = FutureOr<ResponseBody> Function(
  RequestOptions options,
);

class _StreamMockAdapter implements HttpClientAdapter {
  _StreamMockAdapter(this._handler);

  final _MockAdapterHandler _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

class _NoopDownloadEngine implements PrisvaDownloadEngine {
  int enqueueCalls = 0;

  @override
  Future<String> appSupportPath() async => Directory.systemTemp.path;

  @override
  Future<bool> cancel(String taskId) async => true;

  @override
  Future<void> dispose() async {}

  @override
  Future<bool> enqueueSubtitle({
    required String taskId,
    required String url,
    required String relativeDirectory,
    required String filename,
    required Map<String, String> headers,
  }) async => true;

  @override
  Future<bool> enqueueVideo({
    required String taskId,
    required String title,
    required String url,
    required String format,
    required String relativeDirectory,
    required String filename,
    required Map<String, String> headers,
    required bool requiresWiFi,
  }) async {
    enqueueCalls += 1;
    return true;
  }

  @override
  Future<void> initialize({
    required void Function(DownloadStatusUpdateEvent event) onStatus,
    required void Function(DownloadProgressUpdateEvent event) onProgress,
  }) async {}

  @override
  Future<bool> isOnWifi() async => true;

  @override
  Future<bool> pause(String taskId) async => true;

  @override
  Future<bool> resume(String taskId) async => true;
}

void main() {
  group('Unified IPv4/IPv6 CIDR & Media URL Policy', () {
    test('blocks private, loopback, metadata, obfuscated IPv4, and IPv6 special ranges by default', () {
      const blocked = [
        'http://cdn.example.invalid/movie.mp4',
        'https://10.0.0.5/stream.m3u8',
        'https://172.16.0.10/stream.m3u8',
        'http://192.168.1.50:8096/video.mkv',
        'https://100.64.0.1/internal',
        'https://127.0.0.1/admin',
        'https://0.0.0.0/local',
        'https://169.254.169.254/latest/meta-data/',
        'https://2130706433/loopback-dec',
        'https://0x7f000001/loopback-hex',
        'https://0177.0.0.1/loopback-octal',
        'https://[::1]/loopback',
        'https://[fe80::1]/link-local',
        'https://[fc00::1]/ula',
        'https://[fd12:3456:789a::1]/ula',
        'https://[::ffff:127.0.0.1]/mapped-loopback',
        'https://[::ffff:192.168.1.20]/mapped-lan',
        'https://[::ffff:169.254.169.254]/mapped-meta',
        'https://user:pass@cdn.example.invalid/v.mp4',
      ];
      for (final url in blocked) {
        expect(
          PrisvaSecurityGuard.validateMediaUri(url),
          isNull,
          reason: 'Expected default policy to block $url',
        );
        expect(
          PrisvaSecurityGuard.validateExternalUrl(url),
          isNull,
          reason: 'Expected validateExternalUrl to block $url',
        );
      }
      expect(
        PrisvaSecurityGuard.validateMediaUri(
          'https://cdn.example.invalid/movie.mp4',
        ),
        isNotNull,
      );
    });

    test('allows private LAN HTTP/HTTPS only on opt-in while still blocking loopback/metadata', () {
      expect(
        PrisvaSecurityGuard.validateMediaUri(
          'http://192.168.1.50:8096/Items/1/stream.mp4',
          allowLocalNetwork: true,
        ),
        isNotNull,
      );
      expect(
        PrisvaSecurityGuard.validateMediaUri(
          'https://[fd00::10]/media.mkv',
          allowLocalNetwork: true,
        ),
        isNotNull,
      );
      expect(
        PrisvaSecurityGuard.validateMediaUri(
          'http://169.254.169.254/latest',
          allowLocalNetwork: true,
        ),
        isNull,
      );
      expect(
        PrisvaSecurityGuard.validateMediaUri(
          'http://127.0.0.1:8080/local',
          allowLocalNetwork: true,
        ),
        isNull,
      );
      expect(
        PrisvaSecurityGuard.validateMediaUri(
          'http://cdn.example.invalid/public-cleartext.mp4',
          allowLocalNetwork: true,
        ),
        isNull,
      );
    });

    test('external parser enforces source allowLocalNetwork and propagates flag to candidates', () {
      const nonLanSource = SourcePluginConfig(
        id: 'pub',
        name: 'Public Source',
        url: 'https://gw.example.invalid/manifest.json',
        kind: SourceKind.json,
        allowLocalNetwork: false,
      );
      final nonLanParsed = ExternalSourceResolver.parseJsonStreamsResponse(
        data: {
          'streams': [
            {'url': 'http://192.168.1.50:8096/v.mp4', 'quality': '1080p'},
            {
              'url': 'http://public-cleartext.example.invalid/v.mp4',
              'quality': '1080p',
            },
            {
              'url': 'https://cdn.example.invalid/v.mp4',
              'quality': '1080p',
              'subtitles': [
                {'lang': 'en', 'url': 'http://10.0.0.5/sub.vtt'},
                {'lang': 'jp', 'url': 'https://cdn.example.invalid/sub.vtt'},
              ],
            },
          ],
        },
        source: nonLanSource,
        latencyMs: 12,
      );
      expect(nonLanParsed.length, 1);
      expect(nonLanParsed.single.allowLocalNetwork, isFalse);
      expect(nonLanParsed.single.subtitles.length, 1);
      expect(
        nonLanParsed.single.subtitles.single.url,
        'https://cdn.example.invalid/sub.vtt',
      );
    });
  });

  group('Redirect Validation, DNS Check & Streamed Size Cap', () {
    test('ResilientDioClient blocks 302 redirects to private/metadata IPs and strips cross-origin headers', () async {
      final seenHeadersByHost = <String, Map<String, dynamic>>{};
      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500));
      dio.httpClientAdapter = _StreamMockAdapter((options) {
        seenHeadersByHost[options.uri.host] = Map<String, dynamic>.from(
          options.headers,
        );
        if (options.uri.path == '/evil-redirect') {
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['http://169.254.169.254/latest/meta-data'],
            },
          );
        }
        if (options.uri.path == '/cross-origin') {
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['https://cdn2.example.invalid/final.json'],
            },
          );
        }
        return ResponseBody.fromString('{"ok":true}', 200);
      });

      final client = ResilientDioClient(dio: dio);

      await expectLater(
        client.getJson(
          Uri.parse('https://gw.example.invalid/evil-redirect'),
          maxRetries: 0,
        ),
        throwsA(isA<DioException>()),
      );

      final res = await client.getJson(
        Uri.parse('https://gw.example.invalid/cross-origin'),
        headers: {
          'Authorization': 'Bearer super-secret',
          'X-Api-Key': 'key-123',
          'Referer': 'https://gw.example.invalid/secret',
          'X-Public-Flag': '1',
        },
        maxRetries: 0,
      );
      expect(res.statusCode, 200);
      expect(
        seenHeadersByHost['gw.example.invalid']?['Authorization'],
        'Bearer super-secret',
      );
      final hop2Headers = seenHeadersByHost['cdn2.example.invalid'] ?? const {};
      expect(hop2Headers.containsKey('Authorization'), isFalse);
      expect(hop2Headers.containsKey('X-Api-Key'), isFalse);
      expect(hop2Headers.containsKey('Referer'), isFalse);
      expect(hop2Headers['X-Public-Flag'], '1');
    });

    test('ResilientDioClient blocks hostname resolving via DNS to loopback/private IP', () async {
      final dio = Dio();
      dio.httpClientAdapter = _StreamMockAdapter(
        (_) => ResponseBody.fromString('{"ok":true}', 200),
      );
      final client = ResilientDioClient(
        dio: dio,
        hostLookup: (_) async => [InternetAddress('127.0.0.1')],
      );

      await expectLater(
        client.getJson(
          Uri.parse('https://rebind.example.invalid/api'),
          maxRetries: 0,
        ),
        throwsA(isA<DioException>()),
      );
    });

    test(
      'ResilientDioClient aborts oversized chunked streams past 2MB cap',
      () async {
        final dio = Dio();
        dio.httpClientAdapter = _StreamMockAdapter((_) {
          final chunk = Uint8List(512 * 1024); // 512 KB per chunk
          return ResponseBody(
            Stream<Uint8List>.fromIterable([chunk, chunk, chunk, chunk, chunk]),
            200,
          );
        });
        final client = ResilientDioClient(dio: dio);

        await expectLater(
          client.getText(
            Uri.parse('https://cdn.example.invalid/huge.m3u8'),
            maxRetries: 0,
          ),
          throwsA(
            isA<DioException>().having(
              (e) => e.error.toString(),
              'error',
              contains('2MB safety cap'),
            ),
          ),
        );
      },
    );

    test(
      'OfflineController blocks download if URL redirects to private LAN IP',
      () async {
        SharedPreferences.setMockInitialValues(const {});
        final prefs = await SharedPreferences.getInstance();
        final engine = _NoopDownloadEngine();

        final dio = Dio();
        dio.httpClientAdapter = _StreamMockAdapter((options) {
          return ResponseBody.fromString(
            '',
            302,
            headers: {
              'location': ['http://192.168.1.1/admin'],
            },
          );
        });

        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            useDemoCatalogSeedProvider.overrideWithValue(false),
            prisvaDownloadEngineProvider.overrideWithValue(engine),
            resilientDioClientProvider.overrideWithValue(
              ResilientDioClient(dio: dio),
            ),
          ],
        );
        addTearDown(container.dispose);

        final result = await container
            .read(offlineControllerProvider.notifier)
            .enqueueStreamDownload(
              item: const MediaItem(
                id: 'tmdb-550',
                title: 'Fight Club',
                type: MediaType.movie,
                year: 1999,
                rating: 8.8,
                genres: ['Drama'],
                qualityBadge: '1080p',
                accentColors: MediaItem.defaultArtworkColors,
              ),
              stream: const StreamCandidate(
                id: 's1',
                sourceName: 'Bad Redirector',
                label: 'MP4',
                url: 'https://cdn.example.invalid/redir.mp4',
                quality: '1080p',
                format: 'mp4',
                latencyMs: 20,
                allowLocalNetwork: false,
              ),
            );

        expect(result.ok, isFalse);
        expect(engine.enqueueCalls, 0);
      },
    );
  });

  group('PSL WebView Domain Check, Proxy Playlist, Redaction & Backup Import', () {
    test('PSL-aware domain helper prevents .co.uk and .workers.dev subdomain spoofing', () {
      expect(
        PrisvaSecurityGuard.isSameRegistrableDomainOrSubdomain(
          'cdn.example.co.uk',
          'video.example.co.uk',
        ),
        isTrue,
      );
      expect(
        PrisvaSecurityGuard.isSameRegistrableDomainOrSubdomain(
          'evil.co.uk',
          'video.example.co.uk',
        ),
        isFalse,
      );
      expect(
        PrisvaSecurityGuard.isSameRegistrableDomainOrSubdomain(
          'attacker.workers.dev',
          'prisva-external-gateway.cinedrop-api.workers.dev',
        ),
        isFalse,
      );
      expect(PrisvaSecurityGuard.registrableDomain('co.uk'), isNull);
      expect(PrisvaSecurityGuard.registrableDomain('workers.dev'), isNull);
    });

    test('LoopbackHeaderProxy drops unsafe playlist segments and rewrites safe HTTPS ones', () async {
      final proxy = await LoopbackHeaderProxy.start(
        targetUri: Uri.parse('https://cdn.example.invalid/master.m3u8'),
        headers: const {'Referer': 'https://cdn.example.invalid/'},
      );
      expect(proxy, isNotNull);
      addTearDown(() => proxy!.dispose());

      const m3u8 = '''#EXTM3U
#EXT-X-KEY:METHOD=AES-128,URI="http://169.254.169.254/key"
http://10.0.0.5/seg1.ts
https://cdn.example.invalid/seg2.ts
''';
      final rewritten = proxy!.rewritePlaylistForTest(
        m3u8,
        Uri.parse('https://cdn.example.invalid/master.m3u8'),
      );
      expect(rewritten.contains('169.254.169.254'), isFalse);
      expect(rewritten.contains('10.0.0.5'), isFalse);
      expect(rewritten.contains('# blocked unsafe'), isTrue);
      expect(rewritten.contains('http://127.0.0.1:'), isTrue);
      expect(
        rewritten.contains(
          Uri.encodeQueryComponent('https://cdn.example.invalid/seg2.ts'),
        ),
        isTrue,
      );
    });

    test('redactSecrets masks apikey, auth, signature, headers, and JWTs', () {
      const sample =
          'GET https://api.example.invalid/v1?apikey=abc&auth=secret1&signature=sig99 | Authorization: Bearer my.jwt.tok | Cookie: sid=xyz | eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjMifQ.sig123456';
      final cleaned = PrisvaSecurityGuard.redactSecrets(sample);
      expect(cleaned.contains('abc'), isFalse);
      expect(cleaned.contains('secret1'), isFalse);
      expect(cleaned.contains('sig99'), isFalse);
      expect(cleaned.contains('sid=xyz'), isFalse);
      expect(cleaned.contains('eyJhbGci'), isFalse);
      expect(cleaned.contains('[REDACTED]'), isTrue);
    });

    test('importFullBackupJson rejects tampered javascript and unauthorized LAN sources', () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          useDemoCatalogSeedProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      final backupJson = jsonEncode({
        'app': 'Prisva',
        'schemaVersion': 2,
        'library': const <dynamic>[],
        'sources': [
          {
            'id': 'xss',
            'name': 'XSS',
            'url': 'javascript:alert(1)',
            'kind': 'js',
          },
          {
            'id': 'lan-no-optin',
            'name': 'LAN Unapproved',
            'url': 'http://192.168.1.50:8096/manifest.json',
            'kind': 'json',
            'allowLocalNetwork': false,
          },
          {
            'id': 'safe-https',
            'name': 'Trusted Gateway',
            'url': 'https://gw.example.invalid/manifest.json',
            'kind': 'json',
          },
        ],
      });

      final result = container
          .read(libraryControllerProvider.notifier)
          .importFullBackupJson(backupJson);
      expect(result.ok, isTrue);
      expect(result.sources.length, 1);
      expect(result.sources.single.id, 'safe-https');
    });

    test('IpCidrGuard classifies CGNAT and IPv4-mapped IPv6 cleanly', () {
      expect(
        IpCidrGuard.classifyAddress(InternetAddress('100.64.0.5')),
        IpNetworkClass.alwaysBlocked,
      );
      expect(
        IpCidrGuard.classifyAddress(InternetAddress('::ffff:192.168.1.10')),
        IpNetworkClass.privateLan,
      );
      expect(
        IpCidrGuard.classifyAddress(InternetAddress('::ffff:127.0.0.1')),
        IpNetworkClass.alwaysBlocked,
      );
      expect(
        IpCidrGuard.classifyAddress(InternetAddress('8.8.8.8')),
        IpNetworkClass.publicNetwork,
      );
    });

    test('EmbedWebViewPlayer parses generic embed progress, ended, and error events without vendor names', () {
      final prog = EmbedWebViewPlayer.parseBridgePayload(
        '{"type":"player:progress","currentTime":120,"duration":3600}',
      );
      expect(prog?.position, const Duration(seconds: 120));
      expect(prog?.duration, const Duration(seconds: 3600));

      final timeUpdate = EmbedWebViewPlayer.parseBridgePayload(
        '{"type":"timeupdate","position":42.5,"duration":1000}',
      );
      expect(timeUpdate?.position, const Duration(milliseconds: 42500));

      final ended = EmbedWebViewPlayer.parseBridgePayload(
        '{"type":"player:ended"}',
      );
      expect(ended?.ended, isTrue);

      final err = EmbedWebViewPlayer.parseBridgePayload(
        '{"type":"embed:wont-play"}',
      );
      expect(err?.error, isNotNull);

      final invalidDuration = EmbedWebViewPlayer.parseBridgePayload(
        '{"type":"progress","currentTime":10,"duration":9999999}',
      );
      expect(invalidDuration, isNull);
    });

    test('EmbedWebViewPlayer parses generic embed progress, ended, and error events without vendor names', () {
      final prog = EmbedWebViewPlayer.parseBridgePayload(
        '{"type":"player:progress","currentTime":120,"duration":3600}',
      );
      expect(prog?.position, const Duration(seconds: 120));
      expect(prog?.duration, const Duration(seconds: 3600));

      final timeUpdate = EmbedWebViewPlayer.parseBridgePayload(
        '{"type":"timeupdate","position":42.5,"duration":1000}',
      );
      expect(timeUpdate?.position, const Duration(milliseconds: 42500));

      final ended = EmbedWebViewPlayer.parseBridgePayload(
        '{"type":"player:ended"}',
      );
      expect(ended?.ended, isTrue);

      final err = EmbedWebViewPlayer.parseBridgePayload(
        '{"type":"embed:wont-play"}',
      );
      expect(err?.error, isNotNull);

      final invalidDuration = EmbedWebViewPlayer.parseBridgePayload(
        '{"type":"progress","currentTime":10,"duration":9999999}',
      );
      expect(invalidDuration, isNull);
    });
  });
}
