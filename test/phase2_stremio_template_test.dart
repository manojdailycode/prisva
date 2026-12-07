import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/tmdb_metadata_service.dart';
import 'package:prisva_app/data/sources/external_source_resolver.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/sources_settings/sources_settings_screen.dart';

void main() {
  test(
    'TmdbMetadataService.fetchDetail requests external_ids and populates imdbId',
    () async {
      String? seenAppendToResponse;
      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500));
      dio.httpClientAdapter = _FakeJsonAdapter((options) {
        seenAppendToResponse = options.uri.queryParameters['append_to_response']
            ?.toString();
        return (
          200,
          jsonEncode({
            'id': 693134,
            'title': 'Dune: Part Two',
            'overview': 'Sequel',
            'vote_average': 8.3,
            'runtime': 166,
            'release_date': '2024-03-01',
            'genres': [
              {'name': 'Sci-Fi'},
            ],
            'external_ids': {'imdb_id': 'tt15239678'},
            'credits': {'cast': <Map<String, dynamic>>[]},
            'videos': {'results': <Map<String, dynamic>>[]},
            'recommendations': {'results': <Map<String, dynamic>>[]},
          }),
        );
      });

      final service = TmdbMetadataService(ResilientDioClient(dio: dio));
      const baseItem = MediaItem(
        id: 'tmdb-movie-693134',
        title: 'Dune: Part Two',
        type: MediaType.movie,
        year: 2024,
        rating: 8.3,
        genres: ['Sci-Fi'],
        qualityBadge: '4K',
        accentColors: MediaItem.defaultArtworkColors,
        tmdbId: 693134,
      );

      final bundle = await service.fetchMediaDetail(
        baseItem: baseItem,
        apiKey: '0123456789abcdef0123456789abcdef',
      );
      expect(seenAppendToResponse, contains('external_ids'));
      expect(bundle, isNotNull);
      expect(bundle!.item.imdbId, 'tt15239678');
    },
  );

  test(
    'ExternalSourceResolver auto-detects Stremio /manifest.json and queries /stream/{type}/{imdbId}.json',
    () async {
      final requestedPaths = <String>[];
      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500));
      dio.httpClientAdapter = _FakeJsonAdapter((options) {
        requestedPaths.add(options.uri.path);
        if (options.uri.path == '/manifest.json') {
          return (
            200,
            jsonEncode({
              'id': 'org.example.stremio',
              'name': 'Demo Stremio Addon',
              'resources': ['stream'],
              'types': ['movie', 'series'],
              'idPrefixes': ['tt'],
            }),
          );
        }
        if (options.uri.path == '/stream/movie/tt15239678.json') {
          return (
            200,
            jsonEncode({
              'streams': [
                {
                  'name': 'Demo 4K',
                  'description': 'Dune.Part.Two.2024.2160p.mkv\n4.2 GB',
                  'url': 'https://cdn.example.invalid/dune-2160p',
                  'behaviorHints': {
                    'videoSize': 4500000000,
                    'filename': 'Dune.Part.Two.2024.2160p.mkv',
                    'proxyHeaders': {
                      'request': {
                        'Referer': 'https://addon.example.invalid/',
                        'Cookie': 'secret=drop',
                      },
                    },
                  },
                  'subtitles': [
                    {
                      'lang': 'en',
                      'url': 'https://addon.example.invalid/subs/en.vtt',
                    },
                  ],
                },
                {
                  'name': 'External Web',
                  'externalUrl':
                      'https://addon.example.invalid/watch/tt15239678',
                },
              ],
            }),
          );
        }
        if (options.uri.path == '/stream/series/tt0944947:2:4.json') {
          return (
            200,
            jsonEncode({
              'streams': [
                {
                  'name': 'Series 1080p',
                  'url': 'https://cdn.example.invalid/s02e04.m3u8',
                  'infoHash': null,
                },
              ],
            }),
          );
        }
        return (404, '{}');
      });

      final resolver = ExternalSourceResolver(ResilientDioClient(dio: dio));
      const stremioSource = SourcePluginConfig(
        id: 'stremio-1',
        name: 'Stremio Addon',
        url: 'https://stremio.example.invalid/manifest.json',
        kind: SourceKind.json,
      );

      const movieItem = MediaItem(
        id: 'tmdb-movie-693134',
        title: 'Dune: Part Two',
        type: MediaType.movie,
        year: 2024,
        rating: 8.3,
        genres: ['Sci-Fi'],
        qualityBadge: '4K',
        accentColors: MediaItem.defaultArtworkColors,
        tmdbId: 693134,
        imdbId: 'tt15239678',
      );
      final movieStreams = await resolver.resolveStreams(
        sources: const [stremioSource],
        query: const StreamResolutionQuery(item: movieItem),
      );
      expect(requestedPaths, contains('/stream/movie/tt15239678.json'));
      expect(movieStreams.length, 2);
      final primary = movieStreams.first;
      expect(primary.format, 'mkv');
      expect(primary.quality, '4K');
      expect(primary.sizeBytes, 4500000000);
      expect(primary.canDownload, isTrue);
      expect(primary.headers['Referer'], 'https://addon.example.invalid/');
      expect(primary.headers.containsKey('Cookie'), isFalse);
      expect(primary.subtitles.single.languageCode, 'en');

      final externalMirror = movieStreams.last;
      expect(externalMirror.format, 'embed');
      expect(externalMirror.canDownload, isFalse);

      // Cached Stremio manifest hits /stream/series/... directly without /streams/ probe.
      requestedPaths.clear();
      const seriesItem = MediaItem(
        id: 'tmdb-tv-1399',
        title: 'Game of Thrones',
        type: MediaType.series,
        year: 2011,
        rating: 8.4,
        genres: ['Drama'],
        qualityBadge: 'HD',
        accentColors: MediaItem.defaultArtworkColors,
        tmdbId: 1399,
        imdbId: 'tt0944947',
      );
      final seriesStreams = await resolver.resolveStreams(
        sources: const [stremioSource],
        query: const StreamResolutionQuery(
          item: seriesItem,
          season: 2,
          episode: 4,
        ),
      );
      expect(requestedPaths, ['/stream/series/tt0944947:2:4.json']);
      expect(seriesStreams.single.format, 'm3u8');
    },
  );

  testWidgets(
    'AddSourceSheet opens Backend JSON / Worker Template modal and copies templates at 320px width',
    (tester) async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = await SharedPreferences.getInstance();
      String? copiedClipboard;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedClipboard = (call.arguments as Map<dynamic, dynamic>)['text']
                ?.toString();
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.light,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => showAddSourceSheet(context),
                    child: const Text('Open Add Source'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Add Source'));
      await tester.pumpAndSettle();
      expect(find.text('Backend JSON / Worker Template'), findsOneWidget);

      await tester.tap(find.text('Backend JSON / Worker Template'));
      await tester.pumpAndSettle();
      expect(find.text('Backend & Addon Templates'), findsOneWidget);
      expect(find.text('Copy Template'), findsOneWidget);

      await tester.tap(find.text('Worker'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy Template'));
      await tester.pumpAndSettle();

      expect(copiedClipboard, contains('prisva-cf-worker'));
      expect(find.text('Copied Template'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}

class _FakeJsonAdapter implements HttpClientAdapter {
  _FakeJsonAdapter(this._handler);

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
