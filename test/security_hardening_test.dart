import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/firebase/prisva_firebase_service.dart';
import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/ip_cidr_guard.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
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
import 'package:prisva_app/features/search/search_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_settings_screen.dart';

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

class _FakeSyncUser implements User {
  @override
  String get uid => 'test-uid-1';

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _CoalescingFakeFirebaseService extends PrisvaFirebaseService {
  final Completer<void> syncGate = Completer<void>();
  int syncAllCalls = 0;
  Map<String, int> lastTombstonesMs = const {};

  @override
  bool get isReady => true;

  @override
  User? get currentUser => _FakeSyncUser();

  @override
  Future<void> signOut() async {}

  @override
  Future<void> upsertUserProfile(UserAccountSession session) async {}

  @override
  Future<void> upsertLibraryEntry(LibraryEntry entry) async {}

  @override
  Future<void> deleteLibraryEntry(String mediaId) async {}

  @override
  Future<void> upsertHistoryEntry(
    WatchHistoryEntry entry, {
    int positionMs = 0,
    int durationMs = 0,
  }) async {}

  @override
  Future<void> deleteHistoryByMediaId(String mediaId) async {}

  @override
  Future<void> clearAllHistory() async {}

  @override
  Future<void> upsertSource(SourcePluginConfig source) async {}

  @override
  Future<void> deleteSource(String id) async {}

  @override
  Future<void> upsertAlert(PrisvaNotificationItem alert) async {}

  @override
  Future<void> deleteAlert(String alertId) async {}

  @override
  Future<PrisvaCloudSnapshot?> syncAll({
    required UserAccountSession session,
    required List<LibraryEntry> localLibrary,
    required List<WatchHistoryEntry> localHistory,
    required List<SourcePluginConfig> localSources,
    required List<PrisvaNotificationItem> localAlerts,
    Map<String, int> localTombstonesMs = const {},
  }) async {
    syncAllCalls += 1;
    lastTombstonesMs = localTombstonesMs;
    await syncGate.future;
    return const PrisvaCloudSnapshot();
  }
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

  group('Security & Sync Hardening Follow-Ups', () {
    test('PrisvaSecurityGuard redacts X-Emby-Token and X-Plex-Token, and postJson enforces 429 retry and 2MB cap', () async {
      final redacted = PrisvaSecurityGuard.redactSecrets(
        'X-Emby-Token: emby_secret_123 X-Plex-Token=plex_secret_456',
      );
      expect(redacted.contains('emby_secret_123'), isFalse);
      expect(redacted.contains('plex_secret_456'), isFalse);
      expect(redacted.contains('[REDACTED]'), isTrue);

      var attempts = 0;
      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500));
      dio.httpClientAdapter = _StreamMockAdapter((options) {
        if (options.uri.path == '/oversized') {
          return ResponseBody.fromString(
            '{"ok":true}',
            200,
            headers: {
              'content-length': ['${3 * 1024 * 1024}'],
            },
          );
        }
        attempts += 1;
        if (attempts == 1) {
          return ResponseBody.fromString('{"err":"rate"}', 429);
        }
        return ResponseBody.fromString('{"ok":true}', 200);
      });
      final client = ResilientDioClient(dio: dio);

      final retried = await client.postJson(
        Uri.parse('https://api.example.invalid/retry'),
        body: const {'a': 1},
        maxRetries: 1,
      );
      expect(retried.statusCode, 200);
      expect(attempts, 2);

      await expectLater(
        client.postJson(
          Uri.parse('https://api.example.invalid/oversized'),
          body: const {'a': 1},
          maxRetries: 0,
        ),
        throwsA(isA<DioException>()),
      );
    });

    test('mergeByTimestamp honors local deletion tombstones without resurrecting stale remote items', () {
      const itemA = MediaItem(
        id: 'tmdb-10',
        title: 'Deleted Movie',
        type: MediaType.movie,
        year: 2024,
        rating: 7.5,
        genres: ['Action'],
        qualityBadge: '1080p',
        accentColors: MediaItem.defaultArtworkColors,
      );
      final remote = {
        'tmdb-10': LibraryEntry(
          mediaId: itemA.id,
          item: itemA,
          status: LibraryStatus.watching,
          updatedAtMs: 1000,
        ),
      };

      final deletedRes = PrisvaFirebaseService.mergeByTimestamp<LibraryEntry>(
        local: const [],
        remoteById: remote,
        idOf: (e) => e.item.id,
        updatedAtOf: (e) => e.updatedAtMs,
        localTombstonesMs: const {'library:tmdb-10': 2000, 'tmdb-10': 2000},
      );
      expect(deletedRes.merged, isEmpty);
      expect(deletedRes.toDeleteIds, contains('tmdb-10'));

      final recreatedRes = PrisvaFirebaseService.mergeByTimestamp<LibraryEntry>(
        local: [
          LibraryEntry(
            mediaId: itemA.id,
            item: itemA,
            status: LibraryStatus.completed,
            updatedAtMs: 3000,
          ),
        ],
        remoteById: remote,
        idOf: (e) => e.item.id,
        updatedAtOf: (e) => e.updatedAtMs,
        localTombstonesMs: const {'tmdb-10': 2000},
      );
      expect(recreatedRes.merged.length, 1);
      expect(recreatedRes.toPush.length, 1);
      expect(recreatedRes.toDeleteIds, isEmpty);
    });

    test('OfflineController persists filename + encrypted headers in SecureVault and clears them on cancel', () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();
      final engine = _NoopDownloadEngine();
      final vault = InMemorySecureVault();
      final dio = Dio();
      dio.httpClientAdapter = _StreamMockAdapter(
        (_) => ResponseBody.fromString('ok', 200),
      );

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          useDemoCatalogSeedProvider.overrideWithValue(false),
          prisvaDownloadEngineProvider.overrideWithValue(engine),
          secureVaultProvider.overrideWithValue(vault),
          resilientDioClientProvider.overrideWithValue(
            ResilientDioClient(dio: dio),
          ),
        ],
      );
      addTearDown(container.dispose);

      final res = await container
          .read(offlineControllerProvider.notifier)
          .enqueueStreamDownload(
            item: const MediaItem(
              id: 'tmdb-77',
              title: 'Header Guard',
              type: MediaType.movie,
              year: 2025,
              rating: 8.1,
              genres: ['Sci-Fi'],
              qualityBadge: '4K',
              accentColors: MediaItem.defaultArtworkColors,
            ),
            stream: const StreamCandidate(
              id: 's-hdr',
              sourceName: 'Private GW',
              label: 'MP4',
              url: 'https://cdn.example.invalid/header-guard.mp4',
              quality: '1080p',
              format: 'mp4',
              latencyMs: 10,
              headers: {'Authorization': 'Bearer top-secret'},
            ),
          );
      expect(res.ok, isTrue);

      final task = container.read(offlineControllerProvider).downloads.single;
      expect(task.filename, isNotNull);
      expect(task.filename, endsWith('.mp4'));
      expect(
        await vault.read('prisva_dl_headers_${task.id}'),
        contains('top-secret'),
      );

      await container
          .read(offlineControllerProvider.notifier)
          .cancelOrDeleteDownload(task.id);
      expect(container.read(offlineControllerProvider).downloads, isEmpty);
      expect(await vault.read('prisva_dl_headers_${task.id}'), isNull);
    });

    test('UniversalSearchController persists recent searches except in incognito mode', () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          useDemoCatalogSeedProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      final ctrl = container.read(universalSearchControllerProvider.notifier);
      ctrl.submitQuery('Dune Part Two');
      expect(prefs.getStringList('prisva_recent_searches_v1'), [
        'Dune Part Two',
      ]);

      await container.read(featureFlagsProvider.notifier).toggleIncognito(true);
      ctrl.submitQuery('Secret Query');
      expect(prefs.getStringList('prisva_recent_searches_v1'), [
        'Dune Part Two',
      ]);

      await ctrl.clearRecentsAndReset();
      expect(prefs.getStringList('prisva_recent_searches_v1'), isNull);
      expect(
        container.read(universalSearchControllerProvider).recentSearches,
        isEmpty,
      );
    });

    test('AccountSessionController coalesces concurrent syncNow() and signOut() wipes user state', () async {
      SharedPreferences.setMockInitialValues(const {
        'prisva_account_signed_in': true,
        'prisva_account_name': 'Tester',
        'prisva_account_email': 'tester@example.com',
      });
      final prefs = await SharedPreferences.getInstance();
      final fakeFirebase = _CoalescingFakeFirebaseService();

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          useDemoCatalogSeedProvider.overrideWithValue(false),
          firebaseSyncServiceProvider.overrideWithValue(fakeFirebase),
          secureVaultProvider.overrideWithValue(InMemorySecureVault()),
        ],
      );
      addTearDown(container.dispose);

      const sampleItem = MediaItem(
        id: 'tmdb-999',
        title: 'Sync Test Film',
        type: MediaType.movie,
        year: 2025,
        rating: 8.4,
        genres: ['Thriller'],
        qualityBadge: '4K',
        accentColors: MediaItem.defaultArtworkColors,
      );
      final libCtrl = container.read(libraryControllerProvider.notifier);
      libCtrl.setStatus(sampleItem, LibraryStatus.watching);
      libCtrl.removeEntry(sampleItem.id);

      container
          .read(universalSearchControllerProvider.notifier)
          .submitQuery('Inception');

      final sessionCtrl = container.read(accountSessionProvider.notifier);
      final f1 = sessionCtrl.syncNow();
      final f2 = sessionCtrl.syncNow();
      fakeFirebase.syncGate.complete();
      await Future.wait([f1, f2]);

      expect(fakeFirebase.syncAllCalls, 1);
      expect(fakeFirebase.lastTombstonesMs.keys, contains('tmdb-999'));

      await sessionCtrl.signOut();
      expect(container.read(accountSessionProvider).isSignedIn, isFalse);
      expect(container.read(libraryControllerProvider).entries, isEmpty);
      expect(container.read(sourcesControllerProvider), isEmpty);
      expect(
        container.read(universalSearchControllerProvider).recentSearches,
        isEmpty,
      );
    });

    test('SourcesController encrypts Gateway Bearer token in SecureVault, blocks 401 when missing, and deletes on remove', () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();
      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500));
      dio.httpClientAdapter = _StreamMockAdapter((options) {
        final auth = options.headers['Authorization']?.toString() ?? '';
        if (auth != 'Bearer gateway-secret-xyz') {
          return ResponseBody.fromString('{"error":"Unauthorized"}', 401);
        }
        if (options.uri.path.endsWith('/manifest.json')) {
          return ResponseBody.fromString(
            '{"id":"locked-gw","name":"Locked Gateway","version":"2.0.0","types":["movie","series"]}',
            200,
          );
        }
        return ResponseBody.fromString(
          '{"streams":[{"id":"s1","label":"Locked HD","url":"https://cdn.example.invalid/locked.mp4","quality":"1080p","format":"mp4","canDownload":true}]}',
          200,
        );
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          useDemoCatalogSeedProvider.overrideWithValue(false),
          secureVaultProvider.overrideWithValue(vault),
          resilientDioClientProvider.overrideWithValue(
            ResilientDioClient(dio: dio),
          ),
        ],
      );
      addTearDown(container.dispose);

      final srcCtrl = container.read(sourcesControllerProvider.notifier);
      final failMsg = await srcCtrl.addValidatedSource(
        name: 'Locked GW',
        rawUrl: 'https://gw.example.invalid/manifest.json',
        kind: SourceKind.json,
      );
      expect(failMsg, contains('401'));
      expect(container.read(sourcesControllerProvider), isEmpty);

      final okErr = await srcCtrl.addValidatedSource(
        name: '',
        rawUrl: 'https://gw.example.invalid/manifest.json',
        kind: SourceKind.json,
        authToken: 'gateway-secret-xyz',
      );
      expect(okErr, isNull);

      final added = container.read(sourcesControllerProvider).single;
      expect(added.name, 'Locked Gateway');
      expect(
        await vault.read('prisva_source_auth_${added.id}'),
        'gateway-secret-xyz',
      );
      expect(
        prefs
            .getString('prisva_user_sources_v1')
            ?.contains('gateway-secret-xyz'),
        isFalse,
      );

      final resolved = await container
          .read(externalSourceResolverProvider)
          .resolveStreams(
            sources: [added],
            query: const StreamResolutionQuery(
              item: MediaItem(
                id: 'tmdb-693134',
                title: 'Dune',
                type: MediaType.movie,
                year: 2024,
                rating: 8.6,
                genres: ['Sci-Fi'],
                qualityBadge: '4K',
                accentColors: MediaItem.defaultArtworkColors,
                tmdbId: 693134,
              ),
            ),
          );
      expect(resolved.length, 1);
      expect(resolved.single.url, 'https://cdn.example.invalid/locked.mp4');

      srcCtrl.removeSource(added.id);
      await Future<void>.delayed(Duration.zero);
      expect(await vault.read('prisva_source_auth_${added.id}'), isNull);
    });

    testWidgets(
      'showBackendTemplateSheet displays env-driven JSON v2, Worker, Node .env & Stremio tabs at 320px',
      (tester) async {
        SharedPreferences.setMockInitialValues(const {});
        final prefs = await SharedPreferences.getInstance();
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
            child: MaterialApp(
              theme: PrisvaTokens.resolve(
                brightness: Brightness.dark,
                mood: PrisvaMood.platinum,
              ).toThemeData(),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => showBackendTemplateSheet(context),
                      child: const Text('Open Templates'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open Templates'));
        await tester.pumpAndSettle();

        expect(find.text('JSON v2'), findsOneWidget);
        expect(find.text('Worker'), findsOneWidget);
        expect(find.text('Node .env'), findsOneWidget);
        expect(find.text('Stremio'), findsOneWidget);

        await tester.tap(find.text('Worker'));
        await tester.pumpAndSettle();
        expect(find.textContaining('WEBVIEW_SOURCES'), findsOneWidget);

        await tester.tap(find.text('Node .env'));
        await tester.pumpAndSettle();
        expect(find.textContaining('TORRENT_INDEXERS_JSON'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    test('SourcesController encrypts Gateway Bearer token in SecureVault, blocks 401 when missing, and deletes on remove', () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();
      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500));
      dio.httpClientAdapter = _StreamMockAdapter((options) {
        final auth = options.headers['Authorization']?.toString() ?? '';
        if (auth != 'Bearer gateway-secret-xyz') {
          return ResponseBody.fromString('{"error":"Unauthorized"}', 401);
        }
        if (options.uri.path.endsWith('/manifest.json')) {
          return ResponseBody.fromString(
            '{"id":"locked-gw","name":"Locked Gateway","version":"2.0.0","types":["movie","series"]}',
            200,
          );
        }
        return ResponseBody.fromString(
          '{"streams":[{"id":"s1","label":"Locked HD","url":"https://cdn.example.invalid/locked.mp4","quality":"1080p","format":"mp4","canDownload":true}]}',
          200,
        );
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          useDemoCatalogSeedProvider.overrideWithValue(false),
          secureVaultProvider.overrideWithValue(vault),
          resilientDioClientProvider.overrideWithValue(
            ResilientDioClient(dio: dio),
          ),
        ],
      );
      addTearDown(container.dispose);

      final srcCtrl = container.read(sourcesControllerProvider.notifier);
      final failMsg = await srcCtrl.addValidatedSource(
        name: 'Locked GW',
        rawUrl: 'https://gw.example.invalid/manifest.json',
        kind: SourceKind.json,
      );
      expect(failMsg, contains('401'));
      expect(container.read(sourcesControllerProvider), isEmpty);

      final okErr = await srcCtrl.addValidatedSource(
        name: '',
        rawUrl: 'https://gw.example.invalid/manifest.json',
        kind: SourceKind.json,
        authToken: 'gateway-secret-xyz',
      );
      expect(okErr, isNull);

      final added = container.read(sourcesControllerProvider).single;
      expect(added.name, 'Locked Gateway');
      expect(
        await vault.read('prisva_source_auth_${added.id}'),
        'gateway-secret-xyz',
      );
      expect(
        prefs
            .getString('prisva_user_sources_v1')
            ?.contains('gateway-secret-xyz'),
        isFalse,
      );

      final resolved = await container
          .read(externalSourceResolverProvider)
          .resolveStreams(
            sources: [added],
            query: const StreamResolutionQuery(
              item: MediaItem(
                id: 'tmdb-693134',
                title: 'Dune',
                type: MediaType.movie,
                year: 2024,
                rating: 8.6,
                genres: ['Sci-Fi'],
                qualityBadge: '4K',
                accentColors: MediaItem.defaultArtworkColors,
                tmdbId: 693134,
              ),
            ),
          );
      expect(resolved.length, 1);
      expect(resolved.single.url, 'https://cdn.example.invalid/locked.mp4');

      srcCtrl.removeSource(added.id);
      await Future<void>.delayed(Duration.zero);
      expect(await vault.read('prisva_source_auth_${added.id}'), isNull);
    });

    testWidgets(
      'showBackendTemplateSheet displays env-driven JSON v2, Worker, Node .env & Stremio tabs at 320px',
      (tester) async {
        SharedPreferences.setMockInitialValues(const {});
        final prefs = await SharedPreferences.getInstance();
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
            child: MaterialApp(
              theme: PrisvaTokens.resolve(
                brightness: Brightness.dark,
                mood: PrisvaMood.platinum,
              ).toThemeData(),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => showBackendTemplateSheet(context),
                      child: const Text('Open Templates'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open Templates'));
        await tester.pumpAndSettle();

        expect(find.text('JSON v2'), findsOneWidget);
        expect(find.text('Worker'), findsOneWidget);
        expect(find.text('Node .env'), findsOneWidget);
        expect(find.text('Stremio'), findsOneWidget);

        await tester.tap(find.text('Worker'));
        await tester.pumpAndSettle();
        expect(find.textContaining('WEBVIEW_SOURCES'), findsOneWidget);

        await tester.tap(find.text('Node .env'));
        await tester.pumpAndSettle();
        expect(find.textContaining('TORRENT_INDEXERS_JSON'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    test('evaluateDeclarativeJsExtension resolves dynamic env-driven embeds and directStreams templates', () {
      const dynamicJs = '''// Prisva Dynamic External JS Extension
const manifest = { id: "env-gw", name: "Env Gateway", version: "2.0.0", types: ["movie","series","anime"] };
function renderTpl(raw, vars, defaultPath) { return raw; }
function getStreams(ctx) {
  const embeds = [{"id":"wv-1","name":"Mirror 1","url":"","movieUrl":"https://embed.example.invalid/m/{tmdbId}","seriesUrl":"https://embed.example.invalid/tv/{tmdbId}/{season2}/{episode2}","animeUrl":"","query":"autoplay=1"}];
  const directStreams = [{"id":"cdn-1","name":"R2 CDN","url":"https://cdn.example.invalid/{tmdbId}/master.m3u8","format":"m3u8","quality":"4K","canDownload":true}];
  return [];
}''';
      const src = SourcePluginConfig(
        id: 'js-env',
        name: 'Env JS',
        url: 'https://gw.example.invalid/extension.js',
        kind: SourceKind.js,
      );
      final out = ExternalSourceResolver.evaluateDeclarativeJsExtension(
        scriptText: dynamicJs,
        source: src,
        query: const StreamResolutionQuery(
          item: MediaItem(
            id: 'tmdb-tv-95396',
            title: 'Severance',
            type: MediaType.series,
            year: 2022,
            rating: 8.9,
            genres: ['Sci-Fi'],
            qualityBadge: '4K',
            accentColors: MediaItem.defaultArtworkColors,
            tmdbId: 95396,
          ),
          season: 2,
          episode: 4,
        ),
        latencyMs: 18,
      );
      expect(out.length, 2);
      expect(
        out.first.url,
        'https://embed.example.invalid/tv/95396/02/04?autoplay=1',
      );
      expect(out.first.canDownload, isFalse);
      expect(out.last.url, 'https://cdn.example.invalid/95396/master.m3u8');
      expect(out.last.canDownload, isTrue);
      expect(out.last.quality, '4K');
    });

    test('evaluateDeclarativeJsExtension resolves dynamic env-driven embeds and directStreams templates', () {
      const dynamicJs = '''// Prisva Dynamic External JS Extension
const manifest = { id: "env-gw", name: "Env Gateway", version: "2.0.0", types: ["movie","series","anime"] };
function renderTpl(raw, vars, defaultPath) { return raw; }
function getStreams(ctx) {
  const embeds = [{"id":"wv-1","name":"Mirror 1","url":"","movieUrl":"https://embed.example.invalid/m/{tmdbId}","seriesUrl":"https://embed.example.invalid/tv/{tmdbId}/{season2}/{episode2}","animeUrl":"","query":"autoplay=1"}];
  const directStreams = [{"id":"cdn-1","name":"R2 CDN","url":"https://cdn.example.invalid/{tmdbId}/master.m3u8","format":"m3u8","quality":"4K","canDownload":true}];
  return [];
}''';
      const src = SourcePluginConfig(
        id: 'js-env',
        name: 'Env JS',
        url: 'https://gw.example.invalid/extension.js',
        kind: SourceKind.js,
      );
      final out = ExternalSourceResolver.evaluateDeclarativeJsExtension(
        scriptText: dynamicJs,
        source: src,
        query: const StreamResolutionQuery(
          item: MediaItem(
            id: 'tmdb-tv-95396',
            title: 'Severance',
            type: MediaType.series,
            year: 2022,
            rating: 8.9,
            genres: ['Sci-Fi'],
            qualityBadge: '4K',
            accentColors: MediaItem.defaultArtworkColors,
            tmdbId: 95396,
          ),
          season: 2,
          episode: 4,
        ),
        latencyMs: 18,
      );
      expect(out.length, 2);
      expect(
        out.first.url,
        'https://embed.example.invalid/tv/95396/02/04?autoplay=1',
      );
      expect(out.first.canDownload, isFalse);
      expect(out.last.url, 'https://cdn.example.invalid/95396/master.m3u8');
      expect(out.last.canDownload, isTrue);
      expect(out.last.quality, '4K');
    });

    test('SourcesController auto-scopes Movie-only/WebView-only & Torrent-only sources and syncs manifest updates', () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();
      final requestedPaths = <String>[];
      var movieOnlyManifest = jsonEncode({
        'id': 'wv-movie-only',
        'name': 'Movies WebView Hub',
        'version': '2.0.0',
        'schemaVersion': '2.1',
        'types': ['movie'],
        'sources': {
          'streaming': [
            {
              'id': 'wv-1',
              'name': 'WebView Mirror',
              'format': 'embed',
              'types': ['movie'],
            },
          ],
          'directDownload': <dynamic>[],
          'torrent': <dynamic>[],
        },
      });
      var torrentOnlyManifest = jsonEncode({
        'id': 'torrent-only',
        'name': 'Torrent Vault',
        'version': '2.0.0',
        'schemaVersion': '2.1',
        'types': ['movie', 'series'],
        'sources': {
          'streaming': <dynamic>[],
          'directDownload': <dynamic>[],
          'torrent': [
            {
              'id': 'idx-1',
              'name': 'EnvIndex',
              'providersByType': {
                'movie': [
                  {'id': 'yts', 'name': 'YTS', 'defaultEnabled': true},
                ],
              },
            },
          ],
        },
      });

      final dio = Dio();
      dio.httpClientAdapter = _StreamMockAdapter((options) {
        requestedPaths.add('${options.uri.host}${options.uri.path}');
        if (options.uri.host == 'wv.example.invalid') {
          if (options.uri.path.endsWith('/manifest.json')) {
            return ResponseBody.fromString(movieOnlyManifest, 200);
          }
          return ResponseBody.fromString(
            jsonEncode({
              'streams': [
                {
                  'id': 'wv-1',
                  'label': 'WebView Mirror',
                  'url': 'https://embed.example.invalid/m/550',
                  'format': 'embed',
                  'canDownload': false,
                },
              ],
            }),
            200,
          );
        }
        return ResponseBody.fromString(torrentOnlyManifest, 200);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          useDemoCatalogSeedProvider.overrideWithValue(false),
          resilientDioClientProvider.overrideWithValue(
            ResilientDioClient(dio: dio),
          ),
        ],
      );
      addTearDown(container.dispose);

      final srcCtrl = container.read(sourcesControllerProvider.notifier);
      expect(
        await srcCtrl.addValidatedSource(
          name: '',
          rawUrl: 'https://wv.example.invalid/manifest.json',
          kind: SourceKind.json,
        ),
        isNull,
      );
      expect(
        await srcCtrl.addValidatedSource(
          name: '',
          rawUrl: 'https://tor.example.invalid/manifest.json',
          kind: SourceKind.json,
        ),
        isNull,
      );

      final saved = container.read(sourcesControllerProvider);
      final torSrc = saved.firstWhere((s) => s.url.contains('tor.example'));
      final wvSrc = saved.firstWhere((s) => s.url.contains('wv.example'));

      expect(wvSrc.types, ['movie']);
      expect(wvSrc.enabledTypes, ['movie']);
      expect(wvSrc.enableStreaming, isTrue);
      expect(wvSrc.enableDirectDownload, isFalse);
      expect(wvSrc.enableTorrents, isFalse);

      expect(torSrc.enableStreaming, isFalse);
      expect(torSrc.enableDirectDownload, isFalse);
      expect(torSrc.enableTorrents, isTrue);

      requestedPaths.clear();
      final resolver = container.read(externalSourceResolverProvider);
      const seriesItem = MediaItem(
        id: 'tmdb-tv-95396',
        title: 'Severance',
        type: MediaType.series,
        year: 2022,
        rating: 8.9,
        genres: ['Sci-Fi'],
        qualityBadge: '4K',
        accentColors: MediaItem.defaultArtworkColors,
        tmdbId: 95396,
      );
      final dlForWv = await resolver.resolveStreams(
        sources: [wvSrc],
        query: const StreamResolutionQuery(
          item: seriesItem,
          purposeFilter: StreamPurposeFilter.downloadsAndTorrents,
        ),
      );
      expect(dlForWv, isEmpty);
      expect(requestedPaths, isEmpty);

      // Backend adds directDownload + anime support on Torrent Vault -> Test & Sync picks it up
      torrentOnlyManifest = jsonEncode({
        'id': 'torrent-only',
        'name': 'Torrent Vault',
        'version': '2.0.0',
        'schemaVersion': '2.1',
        'types': ['movie', 'anime'],
        'sources': {
          'streaming': <dynamic>[],
          'directDownload': [
            {
              'id': 'r2-dl',
              'name': 'R2 Direct',
              'format': 'mp4',
              'types': ['movie', 'anime'],
            },
          ],
          'torrent': [
            {'id': 'idx-1', 'name': 'EnvIndex'},
          ],
        },
      });
      await srcCtrl.retrySource(torSrc.id);
      final syncedTor = container
          .read(sourcesControllerProvider)
          .firstWhere((s) => s.id == torSrc.id);
      expect(syncedTor.types, ['movie', 'anime']);
      expect(syncedTor.enabledTypes, ['movie', 'anime']);
      expect(syncedTor.enableDirectDownload, isTrue);
      expect(syncedTor.enableTorrents, isTrue);
      expect(syncedTor.enableStreaming, isFalse);
    });

    test('Stremio addon skips Series HTTP stream requests when manifest declares only movie type', () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();
      final requestedPaths = <String>[];
      final dio = Dio();
      dio.httpClientAdapter = _StreamMockAdapter((options) {
        requestedPaths.add(options.uri.path);
        if (options.uri.path.endsWith('/manifest.json')) {
          return ResponseBody.fromString(
            jsonEncode({
              'id': 'org.movieonly.stremio',
              'name': 'Movie-Only Stremio',
              'resources': ['stream'],
              'types': ['movie'],
              'idPrefixes': ['tt'],
            }),
            200,
          );
        }
        if (options.uri.path.startsWith('/stream/')) {
          return ResponseBody.fromString(
            jsonEncode({
              'streams': [
                {
                  'name': 'Direct 1080p',
                  'url': 'https://cdn.example.invalid/movie.mp4',
                },
              ],
            }),
            200,
          );
        }
        return ResponseBody.fromString('{"error":"Not Found"}', 404);
      });

      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          useDemoCatalogSeedProvider.overrideWithValue(false),
          resilientDioClientProvider.overrideWithValue(
            ResilientDioClient(dio: dio),
          ),
        ],
      );
      addTearDown(container.dispose);

      final resolver = container.read(externalSourceResolverProvider);
      const stremioSrc = SourcePluginConfig(
        id: 'stremio-movie-only',
        name: 'Movie-Only Stremio',
        url: 'https://stremio.example.invalid/manifest.json',
        kind: SourceKind.json,
        types: ['movie', 'series'],
        enabledTypes: ['movie', 'series'],
      );

      final seriesStreams = await resolver.resolveStreams(
        sources: const [stremioSrc],
        query: const StreamResolutionQuery(
          item: MediaItem(
            id: 'tmdb-tv-95396',
            title: 'Severance',
            type: MediaType.series,
            year: 2022,
            rating: 8.9,
            genres: ['Sci-Fi'],
            qualityBadge: '4K',
            accentColors: MediaItem.defaultArtworkColors,
            tmdbId: 95396,
            imdbId: 'tt11280740',
          ),
          season: 1,
          episode: 1,
        ),
      );
      expect(seriesStreams, isEmpty);
      expect(requestedPaths, contains('/manifest.json'));
      expect(
        requestedPaths.any((p) => p.startsWith('/stream/series/')),
        isFalse,
      );

      // Once manifest is cached, subsequent Series queries make zero network calls
      requestedPaths.clear();
      final cachedSeriesSkip = await resolver.resolveStreams(
        sources: const [stremioSrc],
        query: const StreamResolutionQuery(
          item: MediaItem(
            id: 'tmdb-tv-95396',
            title: 'Severance',
            type: MediaType.series,
            year: 2022,
            rating: 8.9,
            genres: ['Sci-Fi'],
            qualityBadge: '4K',
            accentColors: MediaItem.defaultArtworkColors,
            tmdbId: 95396,
            imdbId: 'tt11280740',
          ),
          season: 1,
          episode: 1,
        ),
      );
      expect(cachedSeriesSkip, isEmpty);
      expect(requestedPaths, isEmpty);

      final movieStreams = await resolver.resolveStreams(
        sources: const [stremioSrc],
        query: const StreamResolutionQuery(
          item: MediaItem(
            id: 'tmdb-550',
            title: 'Fight Club',
            type: MediaType.movie,
            year: 1999,
            rating: 8.8,
            genres: ['Drama'],
            qualityBadge: '4K',
            accentColors: MediaItem.defaultArtworkColors,
            tmdbId: 550,
            imdbId: 'tt0137523',
          ),
        ),
      );
      expect(movieStreams.length, 1);
      expect(requestedPaths, contains('/stream/movie/tt0137523.json'));
    });
  });
}
