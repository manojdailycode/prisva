import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/data/metadata/tmdb_metadata_service.dart';
import 'package:prisva_app/data/sources/external_source_resolver.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/player/adaptive_player_screen.dart';
import 'package:prisva_app/features/player/embed_webview_player.dart';
import 'package:prisva_app/features/player/video_player_engine.dart';
import 'package:prisva_app/features/sources_settings/settings_subscreens.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

void main() {
  const dummySource = SourcePluginConfig(
    id: 'ext-1',
    name: 'External Gateway',
    url: 'https://example.invalid/manifest.json',
    kind: SourceKind.json,
  );

  test(
    'parseJsonStreamsResponse parses embed & direct streams and blocks SSRF',
    () {
      final streams = ExternalSourceResolver.parseJsonStreamsResponse(
        data: {
          'streams': [
            {
              'id': 's1',
              'label': 'Gateway Embed',
              'url': 'https://player.example.invalid/embed/movie/693134',
              'quality': 'Auto',
              'format': 'embed',
            },
            {
              'id': 's2',
              'label': 'Direct HLS',
              'url': 'https://cdn.example.invalid/master.m3u8',
              'quality': '1080p',
              'format': 'm3u8',
              'headers': {
                'Referer': 'https://cdn.example.invalid/',
                'Cookie': 'drop=me',
              },
            },
            {
              'id': 'evil',
              'label': 'Bad SSRF',
              'url': 'http://169.254.169.254/latest/meta-data',
              'format': 'mp4',
            },
          ],
        },
        source: dummySource,
        latencyMs: 25,
      );

      expect(streams.length, 2);
      expect(streams[0].isEmbed, isTrue);
      expect(streams[0].format, 'embed');
      expect(streams[1].isEmbed, isFalse);
      expect(streams[1].headers['Referer'], 'https://cdn.example.invalid/');
      expect(streams[1].headers.containsKey('Cookie'), isFalse);
      expect(
        PrisvaSecurityGuard.validateExternalUrl(
          'http://10.92.1.199:8787/manifest.json',
          allowLocalNetwork: true,
        ),
        isNotNull,
      );
      expect(
        PrisvaSecurityGuard.validateExternalUrl(
          'http://<10.92.1.199>:8787/manifest.json',
          allowLocalNetwork: true,
        ),
        isNull,
      );
    },
  );

  test('parseM3uPlaylist extracts entries and ranks title matches first', () {
    const m3u = '''
#EXTM3U
#EXTINF:-1,Blender Sintel
https://cdn.example.invalid/sintel.mp4
#EXTINF:-1,Dune Part Two (1080p)
https://cdn.example.invalid/dune2.m3u8
''';
    final streams = ExternalSourceResolver.parseM3uPlaylist(
      rawText: m3u,
      source: dummySource.copyWith(),
      queryTitle: 'Dune: Part Two',
      latencyMs: 14,
    );
    expect(streams.length, 2);
    expect(streams.first.label, 'Dune Part Two (1080p)');
    expect(streams.first.format, 'm3u8');
  });

  test('evaluateDeclarativeJsExtension resolves movie, tv, and anime URLs', () {
    const jsScript = '''
const manifest = { id: "custom-js", name: "Custom JS", version: "1.0.0" };
const baseUrl = "https://player.example.invalid/embed";
const extraQuery = "autoplay=1";
function getStreams(ctx) { return []; }
''';

    final movieStreams = ExternalSourceResolver.evaluateDeclarativeJsExtension(
      scriptText: jsScript,
      source: dummySource,
      query: StreamResolutionQuery(
        item: const MediaItem(
          id: 'tmdb-movie-693134',
          title: 'Dune: Part Two',
          type: MediaType.movie,
          year: 2024,
          rating: 8.8,
          genres: ['Sci-Fi'],
          qualityBadge: '4K',
          accentColors: MediaItem.defaultArtworkColors,
          tmdbId: 693134,
        ),
      ),
      latencyMs: 10,
    );
    expect(
      movieStreams.single.url,
      'https://player.example.invalid/embed/movie/693134?autoplay=1',
    );
    expect(movieStreams.single.isEmbed, isTrue);

    final animeStreams = ExternalSourceResolver.evaluateDeclarativeJsExtension(
      scriptText: jsScript,
      source: dummySource,
      query: StreamResolutionQuery(
        item: const MediaItem(
          id: 'al-154587',
          title: 'Frieren',
          type: MediaType.anime,
          year: 2023,
          rating: 9.1,
          genres: ['Fantasy'],
          qualityBadge: 'SUB',
          accentColors: MediaItem.defaultArtworkColors,
          anilistId: 154587,
        ),
        episode: 7,
        isDub: true,
      ),
      latencyMs: 10,
    );
    expect(
      animeStreams.single.url,
      'https://player.example.invalid/embed/anilist/154587/7?autoplay=1&dub=1',
    );
  });

  test(
    'ExternalSourceResolver resolves HTTP JSON backend manifest & streams',
    () async {
      Uri? capturedStreamRequest;
      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500));
      dio.httpClientAdapter = _FakeGatewayAdapter((options) {
        if (options.uri.path == '/manifest.json') {
          return (
            200,
            jsonEncode({
              'id': 'local-gw',
              'name': 'Local Gateway',
              'version': '1.0.0',
              'types': ['movie', 'series', 'anime'],
            }),
          );
        }
        if (options.uri.path.startsWith('/streams/series/')) {
          capturedStreamRequest = options.uri;
          final s = options.uri.queryParameters['season'];
          final e = options.uri.queryParameters['episode'];
          final tmdb = options.uri.queryParameters['tmdbId'];
          return (
            200,
            jsonEncode({
              'streams': [
                {
                  'id': 'ep-embed',
                  'label': 'Gateway S${s}E$e',
                  'url': 'https://player.example.invalid/embed/tv/$tmdb/$s/$e',
                  'quality': 'Auto',
                  'format': 'embed',
                },
              ],
            }),
          );
        }
        return (404, '{"error":"not found"}');
      });

      final client = ResilientDioClient(dio: dio);
      final resolver = ExternalSourceResolver(client);
      const src = SourcePluginConfig(
        id: 'lan-1',
        name: 'Local Gateway',
        url: 'http://192.168.1.50:8787/manifest.json',
        kind: SourceKind.json,
        allowLocalNetwork: true,
      );

      final ping = await resolver.pingSource(src);
      expect(ping.isOnline, isTrue);
      expect(ping.discoveredName, 'Local Gateway');

      final resolved = await resolver.resolveStreams(
        sources: [src],
        query: const StreamResolutionQuery(
          item: MediaItem(
            id: 'tmdb-tv-95396',
            title: 'Severance',
            type: MediaType.series,
            year: 2022,
            rating: 8.8,
            genres: ['Sci-Fi'],
            qualityBadge: '4K',
            accentColors: MediaItem.defaultArtworkColors,
            tmdbId: 95396,
          ),
          season: 2,
          episode: 3,
        ),
      );
      expect(capturedStreamRequest?.path, '/streams/series/tmdb-tv-95396.json');
      expect(capturedStreamRequest?.queryParameters['tmdbId'], '95396');
      expect(capturedStreamRequest?.queryParameters['season'], '2');
      expect(capturedStreamRequest?.queryParameters['episode'], '3');
      expect(resolved.length, 1);
      expect(resolved.first.isEmbed, isTrue);
      expect(
        resolved.first.url,
        'https://player.example.invalid/embed/tv/95396/2/3',
      );
    },
  );

  testWidgets(
    'AdaptivePlayerScreen routes embed format to WebView embed builder',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();
      Uri? capturedEmbedUri;

      const item = MediaItem(
        id: 'tmdb-movie-693134',
        title: 'Dune: Part Two',
        type: MediaType.movie,
        year: 2024,
        rating: 8.8,
        genres: ['Sci-Fi'],
        qualityBadge: '4K',
        accentColors: MediaItem.defaultArtworkColors,
        tmdbId: 693134,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
            videoPlayerEngineFactoryProvider.overrideWithValue(
              FakeVideoPlayerEngine.new,
            ),
            embedWebViewBuilderProvider.overrideWithValue((
              context, {
              required embedUri,
              required onProgress,
              required onEnded,
              required onError,
            }) {
              capturedEmbedUri = embedUri;
              return Container(
                key: const Key('fake-embed-webview'),
                alignment: Alignment.center,
                child: Text('WEBVIEW: ${embedUri.path}'),
              );
            }),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AdaptivePlayerScreen(
                            request: PlayerLaunchRequest(
                              mode: PlayerMode.movie,
                              item: item,
                              title: 'Dune: Part Two',
                              bundle: MediaDetailBundle(
                                item: item,
                                streams: [
                                  StreamCandidate(
                                    id: 'emb-1',
                                    sourceName: 'External Gateway',
                                    label: 'Gateway Embed',
                                    url: 'https://player.example.invalid/embed/movie/693134',
                                    quality: 'Auto',
                                    format: 'embed',
                                    latencyMs: 32,
                                  ),
                                ],
                              ),
                              initialStream: StreamCandidate(
                                id: 'emb-1',
                                sourceName: 'External Gateway',
                                label: 'Gateway Embed',
                                url: 'https://player.example.invalid/embed/movie/693134',
                                quality: 'Auto',
                                format: 'embed',
                                latencyMs: 32,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                    child: const Text('Launch Player'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Launch Player'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('fake-embed-webview')), findsOneWidget);
      expect(
        capturedEmbedUri?.toString(),
        'https://player.example.invalid/embed/movie/693134',
      );
      expect(find.text('External Gateway'), findsOneWidget);

      final platformCalls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            platformCalls.add('${call.method}:${call.arguments}');
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.tap(find.bySemanticsLabel('Exit player'));
      await tester.pumpAndSettle();

      expect(
        platformCalls.any(
          (c) =>
              c.contains('SystemChrome.setPreferredOrientations') &&
              c.contains('DeviceOrientation.portraitUp'),
        ),
        isTrue,
      );
      expect(
        platformCalls.any(
          (c) =>
              c.contains('SystemChrome.setEnabledSystemUIMode') &&
              c.contains('SystemUiMode.edgeToEdge'),
        ),
        isTrue,
      );
    },
  );

  test('ExternalSourceResolver ranks Auto Best Quality vs Strict User Order, parses magnet links, and enforces Circuit Breaker cooldown', () async {
    const sEmbed = StreamCandidate(
      id: 'c-embed',
      sourceName: 'Source 1',
      label: 'Web Embed 1080p',
      url: 'https://embed.example/1',
      quality: '1080p',
      format: 'embed',
      latencyMs: 20,
      sourceIndex: 0,
    );
    const sMp4 = StreamCandidate(
      id: 'c-mp4',
      sourceName: 'Source 2',
      label: 'Fast CDN 4K',
      url: 'https://cdn.example/video.mp4',
      quality: '4K',
      format: 'mp4',
      latencyMs: 40,
      sourceIndex: 1,
    );
    const sMagnet = StreamCandidate(
      id: 'c-magnet',
      sourceName: 'Source 0',
      label: 'Torrent 4K',
      url: 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
      quality: '4K',
      format: 'magnet',
      latencyMs: 10,
      isMagnet: true,
      canDownload: false,
      sourceIndex: 0,
    );

    final autoRanked = ExternalSourceResolver.rankStreams(const [
      sEmbed,
      sMagnet,
      sMp4,
    ], mode: SourcePriorityMode.autoBestQuality);
    expect(autoRanked.map((e) => e.id).toList(), [
      'c-mp4',
      'c-embed',
      'c-magnet',
    ]);

    final userRanked = ExternalSourceResolver.rankStreams(const [
      sMp4,
      sMagnet,
      sEmbed,
    ], mode: SourcePriorityMode.strictUserOrder);
    expect(userRanked.map((e) => e.id).toList(), [
      'c-embed',
      'c-mp4',
      'c-magnet',
    ]);

    // Circuit breaker triggers cooldown after 3 failures
    var calls = 0;
    final dio = Dio();
    dio.httpClientAdapter = _FakeGatewayAdapter((_) {
      calls++;
      throw DioException(
        requestOptions: RequestOptions(path: '/'),
        type: DioExceptionType.connectionTimeout,
      );
    });
    final resolver = ExternalSourceResolver(ResilientDioClient(dio: dio));
    const badSource = SourcePluginConfig(
      id: 'bad-src',
      name: 'Broken Addon',
      url: 'https://broken.example.invalid/manifest.json',
      kind: SourceKind.json,
    );
    const item = MediaItem(
      id: 'tmdb-movie-1',
      title: 'Test Movie',
      type: MediaType.movie,
      year: 2025,
      rating: 8.0,
      genres: ['Action'],
      qualityBadge: '4K',
      accentColors: MediaItem.defaultArtworkColors,
      tmdbId: 1,
    );
    const query = StreamResolutionQuery(item: item);
    for (var i = 0; i < 3; i++) {
      await resolver.resolveStreams(sources: const [badSource], query: query);
    }
    expect(resolver.cooldownRemaining('bad-src'), isNotNull);
    final callsBeforeCooldown = calls;
    await resolver.resolveStreams(sources: const [badSource], query: query);
    expect(calls, callsBeforeCooldown);
    resolver.resetCooldown('bad-src');
    expect(resolver.cooldownRemaining('bad-src'), isNull);
  });

  test('ExternalSourceResolver.resolveStreamsProgressively emits Wave 1 before Wave 2 across 6 sources', () async {
    final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500));
    dio.httpClientAdapter = _FakeGatewayAdapter((options) {
      final host = options.uri.host;
      return (
        200,
        jsonEncode({
          'streams': [
            {
              'id': 'id-$host',
              'label': '$host 1080p',
              'url': 'https://$host/video.m3u8',
              'quality': '1080p',
              'format': 'm3u8',
            },
          ],
        }),
      );
    });
    final resolver = ExternalSourceResolver(ResilientDioClient(dio: dio));
    final sources = List.generate(
      6,
      (i) => SourcePluginConfig(
        id: 's-$i',
        name: 'Source $i',
        url: 'https://s$i.example.invalid/manifest.json',
        kind: SourceKind.json,
      ),
    );
    const item = MediaItem(
      id: 'tmdb-movie-9',
      title: 'Wave Test',
      type: MediaType.movie,
      year: 2026,
      rating: 8.5,
      genres: ['Sci-Fi'],
      qualityBadge: '1080p',
      accentColors: MediaItem.defaultArtworkColors,
      tmdbId: 9,
    );

    final emissions = await resolver
        .resolveStreamsProgressively(
          sources: sources,
          query: const StreamResolutionQuery(item: item),
        )
        .toList();
    expect(emissions.length, 2);
    expect(emissions.first.length, 4);
    expect(emissions.last.length, 6);
  });

  testWidgets(
    'AdaptivePlayerScreen auto-failovers when stream 1 errors and PS2 hides download-only magnet links',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();
      final engine = _FailFirstVideoPlayerEngine();

      const item = MediaItem(
        id: 'tmdb-movie-failover',
        title: 'Failover Film',
        type: MediaType.movie,
        year: 2026,
        rating: 8.1,
        genres: ['Action'],
        qualityBadge: '1080p',
        accentColors: MediaItem.defaultArtworkColors,
      );
      const s1 = StreamCandidate(
        id: 'fail-1',
        sourceName: 'Dead Server',
        label: 'Dead Server 1080p',
        url: 'https://dead.example.invalid/stream.m3u8',
        quality: '1080p',
        format: 'm3u8',
        latencyMs: 30,
      );
      const s2 = StreamCandidate(
        id: 'good-2',
        sourceName: 'Backup Mirror',
        label: 'Backup Mirror 1080p',
        url: 'https://good.example.invalid/stream.m3u8',
        quality: '1080p',
        format: 'm3u8',
        latencyMs: 50,
      );
      const sMagnet = StreamCandidate(
        id: 'mag-3',
        sourceName: 'Torrent Addon',
        label: '4K Remux',
        url: 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
        quality: '4K',
        format: 'magnet',
        latencyMs: 40,
        isMagnet: true,
        canDownload: false,
      );

      tester.view.physicalSize = const Size(852, 393);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
            videoPlayerEngineFactoryProvider.overrideWithValue(() => engine),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: const AdaptivePlayerScreen(
              request: PlayerLaunchRequest(
                mode: PlayerMode.movie,
                item: item,
                title: 'Failover Film',
                bundle: MediaDetailBundle(
                  item: item,
                  streams: [s1, s2, sMagnet],
                ),
                initialStream: s1,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      engine.emitError('HTTP 403');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(engine.openedUris.length, 2);
      expect(
        engine.openedUris.last.toString(),
        'https://good.example.invalid/stream.m3u8',
      );

      await tester.tap(find.byIcon(Icons.dns_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Backup Mirror 1080p'), findsOneWidget);
      expect(find.text('4K Remux'), findsNothing);
      expect(find.text('Open in Torrent App ↗'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  test('ExternalSourceResolver parses v2.1 manifest catalog and forwards purpose/provider filters', () async {
    Uri? capturedUri;
    final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500));
    dio.httpClientAdapter = _FakeGatewayAdapter((options) {
      if (options.uri.path == '/manifest.json') {
        return (
          200,
          jsonEncode({
            'id': 'gw-v21',
            'name': 'Gateway v2.1',
            'version': '2.0.0',
            'schemaVersion': '2.1',
            'types': ['movie', 'series', 'anime'],
            'sources': {
              'streaming': [
                {
                  'id': 'embed-primary',
                  'name': 'embed.vidrift.net',
                  'format': 'embed',
                  'types': ['movie', 'series', 'anime'],
                },
              ],
              'directDownload': [
                {
                  'id': 'direct-hls',
                  'name': 'Direct HLS',
                  'formats': ['m3u8'],
                  'types': ['movie', 'series'],
                },
              ],
              'torrent': [
                {
                  'id': 'torrentio',
                  'name': 'Torrentio Multi-Indexer',
                  'format': 'magnet',
                  'types': ['movie', 'series', 'anime'],
                  'providersByType': {
                    'movie': [
                      {'id': 'yts', 'name': 'YTS', 'defaultEnabled': true},
                      {
                        'id': 'rutor',
                        'name': 'RU Rutor',
                        'defaultEnabled': false,
                      },
                    ],
                  },
                },
              ],
            },
          }),
        );
      }
      if (options.uri.path.startsWith('/streams/movie/')) {
        capturedUri = options.uri;
        return (
          200,
          jsonEncode({
            'streams': [
              {
                'id': 'yts-1',
                'label': 'YTS 1080p',
                'url': 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567',
                'quality': '1080p',
                'format': 'magnet',
                'provider': 'YTS',
                'purpose': 'torrent',
                'canDownload': false,
              },
              {
                'id': 'embed-1',
                'label': 'Vidrift',
                'url': 'https://embed.vidrift.net/embed/movie/550',
                'quality': 'Auto',
                'format': 'embed',
                'purpose': 'stream',
                'canDownload': false,
              },
            ],
          }),
        );
      }
      return (404, '{}');
    });

    final resolver = ExternalSourceResolver(ResilientDioClient(dio: dio));
    final baseCfg = const SourcePluginConfig(
      id: 'gw-1',
      name: 'GW',
      url: 'https://gw.example.invalid/manifest.json',
      kind: SourceKind.json,
      enableStreaming: false,
      enableDirectDownload: false,
      enableTorrents: true,
      disabledProviders: ['rutor'],
    );

    final ping = await resolver.pingSource(baseCfg);
    expect(ping.isOnline, isTrue);
    expect(ping.discoveredCatalog?.streaming.single.id, 'embed-primary');
    expect(
      ping.discoveredCatalog?.torrent.single.providersByType['movie']?.length,
      2,
    );

    const movie = MediaItem(
      id: 'tmdb-movie-550',
      title: 'Fight Club',
      type: MediaType.movie,
      year: 1999,
      rating: 8.8,
      genres: ['Drama'],
      qualityBadge: '4K',
      accentColors: MediaItem.defaultArtworkColors,
      tmdbId: 550,
    );

    final resolved = await resolver.resolveStreams(
      sources: [baseCfg],
      query: const StreamResolutionQuery(item: movie),
    );
    expect(capturedUri?.queryParameters['purpose'], 'torrent');
    expect(capturedUri?.queryParameters['disabledProviders'], 'rutor');
    expect(resolved.length, 1);
    expect(resolved.single.isMagnet, isTrue);

    // Disabling movie category skips querying altogether.
    final skipped = await resolver.resolveStreams(
      sources: [
        baseCfg.copyWith(enabledTypes: const ['anime']),
      ],
      query: const StreamResolutionQuery(item: movie),
    );
    expect(skipped, isEmpty);
  });

  test('TmdbMetadataService falls back to similar titles and Writer when recommendations/Director are absent', () async {
    final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500));
    dio.httpClientAdapter = _FakeGatewayAdapter((options) {
      if (options.uri.path.endsWith('/movie/1368166')) {
        return (
          200,
          jsonEncode({
            'id': 1368166,
            'title': 'The Odyssey',
            'overview': 'Epic journey.',
            'release_date': '2026-07-17',
            'vote_average': 8.0,
            'credits': {
              'crew': [
                {
                  'id': 525,
                  'name': 'Christopher Nolan',
                  'job': 'Writer',
                  'department': 'Writing',
                },
              ],
              'cast': [
                {'id': 1892, 'name': 'Matt Damon', 'character': 'Odysseus'},
              ],
            },
            'recommendations': {'results': <dynamic>[]},
            'similar': {
              'results': [
                {
                  'id': 98,
                  'title': 'Gladiator',
                  'release_date': '2000-05-05',
                  'vote_average': 8.2,
                },
              ],
            },
          }),
        );
      }
      return (404, '{}');
    });

    final tmdb = TmdbMetadataService(ResilientDioClient(dio: dio));
    const baseItem = MediaItem(
      id: 'tmdb-movie-1368166',
      title: 'The Odyssey',
      type: MediaType.movie,
      year: 2026,
      rating: 8.0,
      genres: ['Adventure'],
      qualityBadge: '4K HDR',
      accentColors: MediaItem.defaultArtworkColors,
      tmdbId: 1368166,
    );
    final bundle = await tmdb.fetchMediaDetail(
      baseItem: baseItem,
      apiKey: '0123456789abcdef0123456789abcdef',
    );
    expect(bundle, isNotNull);
    expect(bundle!.cast.first.name, 'Christopher Nolan');
    expect(bundle.cast.first.role, 'Writer');
    expect(bundle.recommendations.single.title, 'Gladiator');
  });

  testWidgets(
    'SourceDetailInspectorScreen renders categories, purposes, and providers cleanly at 320px',
    (tester) async {
      final catalog = const SourceManifestCatalog(
        streaming: [
          SourceSubItem(
            id: 'embed-primary',
            name: 'embed.vidrift.net',
            format: 'embed',
          ),
        ],
        directDownload: [
          SourceSubItem(
            id: 'direct-hls',
            name: 'Direct HLS',
            formats: ['m3u8'],
          ),
        ],
        torrent: [
          TorrentIndexerCatalog(
            id: 'torrentio',
            name: 'Torrentio',
            providersByType: {
              'movie': [
                TorrentProviderDef(
                  id: 'yts',
                  name: 'YTS',
                  defaultEnabled: true,
                ),
              ],
            },
          ),
        ],
      );
      final srcJson = jsonEncode([
        {
          'id': 'src-inspect-1',
          'name': 'Gateway v2.1',
          'url': 'https://gw.example.invalid/manifest.json',
          'kind': 'json',
          'isEnabled': true,
          'isOnline': true,
          'latencyMs': 35,
          'discoveredCatalog': catalog.toJson(),
        },
      ]);
      SharedPreferences.setMockInitialValues({
        'prisva_user_sources_v1': srcJson,
      });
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
            home: const SourceDetailInspectorScreen(sourceId: 'src-inspect-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MEDIA CATEGORIES'), findsOneWidget);
      expect(find.text('SOURCE PURPOSES'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('STREAMING SOURCES (1)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('STREAMING SOURCES (1)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('DIRECT DOWNLOAD SOURCES (1)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('DIRECT DOWNLOAD SOURCES (1)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('TORRENT PROVIDERS (DOWNLOAD ONLY)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('TORRENT PROVIDERS (DOWNLOAD ONLY)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('PosterCard shared long-press opens quick actions sheet', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(const {});
    final prefs = await SharedPreferences.getInstance();
    const cardItem = MediaItem(
      id: 'tmdb-movie-550',
      title: 'Fight Club',
      type: MediaType.movie,
      year: 1999,
      rating: 8.8,
      genres: ['Drama'],
      qualityBadge: '4K',
      accentColors: MediaItem.defaultArtworkColors,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          theme: PrisvaTokens.resolve(
            brightness: Brightness.dark,
            mood: PrisvaMood.platinum,
          ).toThemeData(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 140,
                child: PosterCard(item: cardItem, onTap: () {}),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.byType(PosterCard));
    await tester.pumpAndSettle();
    expect(find.text('Downloads & Torrents'), findsOneWidget);
    expect(tester.takeException(), isNull);

    Navigator.of(tester.element(find.text('Downloads & Torrents'))).pop();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}

class _FailFirstVideoPlayerEngine implements VideoPlayerEngine {
  final _ctrl = StreamController<PlayerPlaybackState>.broadcast();
  final List<Uri> openedUris = [];
  PlayerPlaybackState _state = const PlayerPlaybackState(isPlaying: false);

  @override
  PlayerPlaybackState get currentState => _state;

  @override
  Stream<PlayerPlaybackState> get stateStream => _ctrl.stream;

  void emitError(String message) {
    _state = _state.copyWith(hasError: true, errorMessage: message);
    _ctrl.add(_state);
  }

  @override
  Future<void> open(
    Uri uri, {
    Map<String, String> headers = const {},
    List<SubtitleOption> externalSubtitles = const [],
    Duration? initialPosition,
  }) async {
    openedUris.add(uri);
    _state = _state.copyWith(hasError: false, isPlaying: true);
    _ctrl.add(_state);
  }

  @override
  Future<void> applyPreferences(PlayerPreferencesState prefs) async {}
  @override
  Future<void> setSharpenMode(String mode) async {}
  @override
  Future<void> loadExternalSubtitle(String pathOrUri, {String? title}) async {}

  @override
  Future<void> play() async {}
  @override
  Future<void> playOrPause() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<void> setAspectMode(String mode) async {}
  @override
  Future<void> setVolumeBoost(int percent) async {}
  @override
  Future<void> setAudioDelay(double seconds) async {}
  @override
  Future<void> setSubtitleDelay(double seconds) async {}
  @override
  Future<void> selectAudioTrack(String trackId) async {}
  @override
  Future<void> selectSubtitleTrack(String trackId) async {}
  @override
  Widget buildVideoSurface({required BoxFit fit}) => const SizedBox.shrink();

  @override
  Future<void> dispose() async => _ctrl.close();
}

class _FakeGatewayAdapter implements HttpClientAdapter {
  _FakeGatewayAdapter(this._handler);

  final (int, String) Function(RequestOptions options) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final (status, body) = _handler(options);
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
