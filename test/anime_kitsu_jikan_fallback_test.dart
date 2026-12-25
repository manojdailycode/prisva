import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Color;

import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/data/metadata/anilist_jikan_service.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

class _StubResilientDioClient extends ResilientDioClient {
  _StubResilientDioClient(this._handler);

  final Future<Response<dynamic>> Function(String method, Uri url) _handler;
  final List<String> calledHostsAndPaths = [];

  @override
  Future<Response<dynamic>> postJson(
    Uri url, {
    required Map<String, dynamic> body,
    Map<String, String>? headers,
    int maxRetries = 2,
    bool allowLocalNetwork = false,
    CancelToken? cancelToken,
  }) async {
    calledHostsAndPaths.add('POST ${url.host}${url.path}');
    return _handler('POST', url);
  }

  @override
  Future<Response<dynamic>> getJson(
    Uri url, {
    Map<String, String>? headers,
    int maxRetries = 1,
    bool allowLocalNetwork = false,
    CancelToken? cancelToken,
  }) async {
    calledHostsAndPaths.add('GET ${url.host}${url.path}');
    return _handler('GET', url);
  }
}

Response<dynamic> _okResponse(Uri url, Map<String, dynamic> data) {
  return Response<dynamic>(
    requestOptions: RequestOptions(path: url.toString()),
    statusCode: 200,
    data: data,
  );
}

void main() {
  test(
    'jikanUri routes through Cloudflare Worker /jikan prefix when proxy is set',
    () {
      expect(
        AniListJikanService.jikanUri('/v4/top/anime?limit=1').toString(),
        'https://api.jikan.moe/v4/top/anime?limit=1',
      );
      expect(
        AniListJikanService.jikanUri(
          '/v4/top/anime?limit=1',
          proxyUrl: 'https://my-worker.workers.dev/',
        ).toString(),
        'https://my-worker.workers.dev/jikan/v4/top/anime?limit=1',
      );
    },
  );

  test('fetchTrendingAnime falls back from AniList failure to Kitsu CDN before Jikan', () async {
    final stub = _StubResilientDioClient((method, url) async {
      if (url.host == 'graphql.anilist.co') {
        throw DioException(
          requestOptions: RequestOptions(path: url.toString()),
          type: DioExceptionType.connectionTimeout,
        );
      }
      if (url.host == 'kitsu.io') {
        return _okResponse(url, {
          'data': [
            {
              'id': '7442',
              'attributes': {
                'canonicalTitle': 'Attack on Titan',
                'titles': {'en': 'Attack on Titan'},
                'startDate': '2013-04-07',
                'averageRating': '84.39',
                'episodeCount': 25,
                'nsfw': false,
                'posterImage': {
                  'large': 'https://media.kitsu.app/anime/poster_images/7442/large.jpg',
                },
                'coverImage': {
                  'large': 'https://media.kitsu.app/anime/cover_images/7442/large.jpg',
                },
                'youtubeVideoId': 'LHtdKWJdif4',
                'synopsis': 'Titans breach the wall.',
              },
            },
          ],
        });
      }
      fail('Should not hit Jikan when Kitsu succeeds');
    });

    final service = AniListJikanService(stub);
    final items = await service.fetchTrendingAnime();

    expect(items, hasLength(1));
    expect(items.first.id, 'kitsu-7442');
    expect(items.first.title, 'Attack on Titan');
    expect(items.first.sourceLabel, 'Kitsu Live');
    expect(stub.calledHostsAndPaths, [
      'POST graphql.anilist.co',
      'GET kitsu.io/api/edge/trending/anime',
    ]);
  });

  test(
    'searchAnime falls back through AniList -> Kitsu -> proxied Jikan',
    () async {
      final stub = _StubResilientDioClient((method, url) async {
        if (url.host == 'graphql.anilist.co' || url.host == 'kitsu.io') {
          throw DioException(
            requestOptions: RequestOptions(path: url.toString()),
            type: DioExceptionType.connectionTimeout,
          );
        }
        if (url.host == 'my-worker.workers.dev' &&
            url.path.startsWith('/jikan/v4/anime')) {
          return _okResponse(url, {
            'data': [
              {
                'mal_id': 52991,
                'title': 'Sousou no Frieren',
                'title_english': 'Frieren: Beyond Journey\'s End',
                'year': 2023,
                'score': 9.3,
                'episodes': 28,
                'genres': [
                  {'name': 'Adventure'},
                ],
                'images': {
                  'jpg': {
                    'large_image_url': 'https://cdn.myanimelist.net/images/anime/1015/138006l.jpg',
                  },
                },
                'synopsis': 'After the demon king falls.',
              },
            ],
          });
        }
        return _okResponse(url, const {});
      });

      final service = AniListJikanService(stub);
      final items = await service.searchAnime(
        'Frieren',
        proxyUrl: 'https://my-worker.workers.dev',
      );

      expect(items, hasLength(1));
      expect(items.first.id, 'jikan-52991');
      expect(items.first.sourceLabel, 'Jikan Live');
      expect(stub.calledHostsAndPaths, [
        'POST graphql.anilist.co',
        'GET kitsu.io/api/edge/anime',
        'GET my-worker.workers.dev/jikan/v4/anime',
      ]);
    },
  );

  test('fetchKitsuDetail builds episodes and metadata for kitsu- items', () async {
    final stub = _StubResilientDioClient((method, url) async {
      return _okResponse(url, {
        'data': {
          'id': '7442',
          'attributes': {
            'canonicalTitle': 'Attack on Titan',
            'titles': {'en': 'Attack on Titan'},
            'startDate': '2013-04-07',
            'averageRating': '84.39',
            'episodeCount': 3,
            'episodeLength': 24,
            'nsfw': false,
            'posterImage': {
              'large':
                  'https://media.kitsu.app/anime/poster_images/7442/large.jpg',
            },
          },
        },
      });
    });

    final service = AniListJikanService(stub);
    final bundle = await service.fetchKitsuDetail(
      const MediaItem(
        id: 'kitsu-7442',
        title: 'Attack on Titan',
        type: MediaType.anime,
        year: 2013,
        rating: 8.4,
        genres: ['Anime'],
        qualityBadge: 'SUB',
        accentColors: [Color(0xFF111111), Color(0xFF222222)],
      ),
    );
    expect(bundle, isNotNull);
    expect(bundle!.item.title, 'Attack on Titan');
    expect(bundle.episodes, hasLength(3));
    expect(bundle.episodes.first.runtimeMinutes, 24);
  });

  test('fetchAnimeDetail resolves Jikan /videos YouTube PV when AniList trailer is null', () async {
    final stub = _StubResilientDioClient((method, url) async {
      if (url.host == 'graphql.anilist.co') {
        return _okResponse(url, {
          'data': {
            'Media': {
              'id': 21,
              'idMal': 21,
              'title': {'english': 'ONE PIECE', 'romaji': 'ONE PIECE'},
              'description': 'Pirates search for the ultimate treasure.',
              'format': 'TV',
              'episodes': 1180,
              'duration': 24,
              'averageScore': 87,
              'seasonYear': 1999,
              'status': 'RELEASING',
              'genres': ['Action', 'Adventure', 'Comedy'],
              'coverImage': {
                'extraLarge': 'https://s4.anilist.co/file/cover/op.jpg',
              },
              'bannerImage': 'https://s4.anilist.co/file/banner/op.jpg',
              'trailer': null,
              'studios': {
                'nodes': [
                  {'name': 'Toei Animation'},
                ],
              },
              'nextAiringEpisode': null,
              'streamingEpisodes': const <dynamic>[],
              'relations': {'edges': const <dynamic>[]},
              'characters': {'edges': const <dynamic>[]},
              'recommendations': {'nodes': const <dynamic>[]},
            },
          },
        });
      }
      if (url.host == 'api.jikan.moe' && url.path == '/v4/anime/21/videos') {
        return _okResponse(url, {
          'data': {
            'promo': [
              {
                'title': 'PV 1',
                'trailer': {
                  'youtube_id': 'S8_YwFLCh4U',
                  'embed_url': 'https://www.youtube.com/embed/S8_YwFLCh4U',
                },
              },
            ],
          },
        });
      }
      return _okResponse(url, const {});
    });

    final service = AniListJikanService(stub);
    final bundle = await service.fetchAnimeDetail(
      const MediaItem(
        id: 'al-21',
        anilistId: 21,
        title: 'ONE PIECE',
        type: MediaType.anime,
        year: 1999,
        rating: 8.7,
        genres: ['Action', 'Adventure'],
        qualityBadge: 'SUB · DUB',
        accentColors: [Color(0xFF111111), Color(0xFF222222)],
      ),
    );

    expect(bundle, isNotNull);
    expect(bundle!.trailerYouTubeId, 'S8_YwFLCh4U');
    expect(stub.calledHostsAndPaths, [
      'POST graphql.anilist.co',
      'GET api.jikan.moe/v4/anime/21/videos',
    ]);
  });

  test('searchAnime throws when throwOnNetworkError=true and all tiers fail, but returns empty on valid empty 200', () async {
    final failingStub = _StubResilientDioClient((method, url) async {
      throw DioException(
        requestOptions: RequestOptions(path: url.toString()),
        type: DioExceptionType.connectionError,
      );
    });
    final failingService = AniListJikanService(failingStub);

    await expectLater(
      failingService.searchAnime('frieren', throwOnNetworkError: true),
      throwsA(isA<DioException>()),
    );

    final emptyOkStub = _StubResilientDioClient((method, url) async {
      if (url.host == 'graphql.anilist.co') {
        return _okResponse(url, {
          'data': {
            'Page': {'media': <dynamic>[]},
          },
        });
      }
      throw DioException(
        requestOptions: RequestOptions(path: url.toString()),
        type: DioExceptionType.connectionError,
      );
    });
    final emptyOkService = AniListJikanService(emptyOkStub);
    final res = await emptyOkService.searchAnime(
      'zzzznonexistent',
      throwOnNetworkError: true,
    );
    expect(res, isEmpty);
  });
}
