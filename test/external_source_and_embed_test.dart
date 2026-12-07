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
import 'package:prisva_app/data/sources/external_source_resolver.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/player/adaptive_player_screen.dart';
import 'package:prisva_app/features/player/embed_webview_player.dart';
import 'package:prisva_app/features/player/video_player_engine.dart';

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

  testWidgets('AdaptivePlayerScreen routes embed format to WebView embed builder', (
    tester,
  ) async {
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
                                  url:
                                      'https://player.example.invalid/embed/movie/693134',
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
                              url:
                                  'https://player.example.invalid/embed/movie/693134',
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
  });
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
