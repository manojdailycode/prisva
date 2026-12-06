import 'package:material_ui/material_ui.dart' show Color;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

/// Zero-key live Anime provider backed by AniList GraphQL + Kitsu Edge CDN
/// fallback + Jikan (MAL) tertiary fallback (with optional Cloudflare proxy).
class AniListJikanService {
  AniListJikanService(this._client);

  static final Uri _anilistEndpoint = Uri.parse('https://graphql.anilist.co');
  static const Map<String, String> _kitsuHeaders = {
    'Accept': 'application/vnd.api+json',
  };

  final ResilientDioClient _client;

  static Uri kitsuTrendingUri({int limit = 12}) => Uri.parse(
    'https://kitsu.io/api/edge/trending/anime?limit=$limit',
  );

  static Uri kitsuSearchUri(String queryText, {int limit = 10}) =>
      Uri.https('kitsu.io', '/api/edge/anime', {
        'filter[text]': queryText,
        'page[limit]': '$limit',
      });

  static Uri kitsuDetailUri(int kitsuId) =>
      Uri.parse('https://kitsu.io/api/edge/anime/$kitsuId');

  static Uri jikanUri(String pathWithQuery, {String proxyUrl = ''}) {
    final trimmedProxy = proxyUrl.trim();
    if (trimmedProxy.isNotEmpty) {
      final base = trimmedProxy.endsWith('/')
          ? trimmedProxy.substring(0, trimmedProxy.length - 1)
          : trimmedProxy;
      return Uri.parse('$base/jikan$pathWithQuery');
    }
    return Uri.parse('https://api.jikan.moe$pathWithQuery');
  }

  Future<List<MediaItem>> fetchTrendingAnime({
    bool includeAdult = false,
    String proxyUrl = '',
  }) async {
    const query = r'''
      query ($isAdult: Boolean) {
        Page(page: 1, perPage: 12) {
          media(type: ANIME, sort: TRENDING_DESC, isAdult: $isAdult) {
            id
            title { english romaji }
            description(asHtml: false)
            episodes
            duration
            averageScore
            seasonYear
            status
            genres
            coverImage { extraLarge large }
            bannerImage
            trailer { id site }
            studios(isMain: true) { nodes { name } }
            nextAiringEpisode { episode airingAt }
          }
        }
      }
    ''';

    try {
      final res = await _client.postJson(
        _anilistEndpoint,
        body: {
          'query': query,
          'variables': {'isAdult': includeAdult},
        },
      );
      final resData = res.data;
      final root = resData is Map<String, dynamic> ? resData : null;
      final media =
          ((root?['data'] as Map<String, dynamic>?)?['Page']
                  as Map<String, dynamic>?)?['media']
              as List? ??
          const [];

      final items = media
          .whereType<Map<String, dynamic>>()
          .map(_mapAniListMedia)
          .toList();
      if (items.isNotEmpty) {
        PrisvaLogger.log('AniList', 'Fetched ${items.length} live anime');
        return items;
      }
    } catch (e) {
      PrisvaLogger.error('AniList', 'AniList fetch failed, trying Jikan', e);
    }

    // Tier 2: Kitsu Edge CDN fallback (Cloudflare-backed, zero-key)
    try {
      final res = await _client.getJson(
        kitsuTrendingUri(limit: 12),
        headers: _kitsuHeaders,
        maxRetries: 0,
      );
      final items = _parseKitsuList(res.data, includeAdult: includeAdult);
      if (items.isNotEmpty) {
        PrisvaLogger.log(
          'Kitsu',
          'Fallback fetched ${items.length} live anime',
        );
        return items;
      }
    } catch (e) {
      PrisvaLogger.error('Kitsu', 'Fallback anime fetch failed, trying Jikan', e);
    }

    // Tier 3: Jikan (MAL) tertiary fallback
    try {
      final res = await _client.getJson(
        jikanUri('/v4/top/anime?filter=airing&limit=10', proxyUrl: proxyUrl),
        maxRetries: 0,
      );
      final items = _parseJikanList(res.data);
      if (items.isNotEmpty) return items;
    } catch (e) {
      PrisvaLogger.error('Jikan', 'Tertiary anime fetch failed', e);
    }
    return const [];
  }

  Future<List<MediaItem>> searchAnime(
    String queryText, {
    bool includeAdult = false,
    String proxyUrl = '',
  }) async {
    final trimmed = queryText.trim();
    if (trimmed.isEmpty) return const [];

    const query = r'''
      query ($search: String, $isAdult: Boolean) {
        Page(page: 1, perPage: 10) {
          media(type: ANIME, search: $search, sort: POPULARITY_DESC, isAdult: $isAdult) {
            id
            title { english romaji }
            description(asHtml: false)
            episodes
            duration
            averageScore
            seasonYear
            status
            genres
            coverImage { extraLarge large }
            bannerImage
            trailer { id site }
            studios(isMain: true) { nodes { name } }
            nextAiringEpisode { episode airingAt }
          }
        }
      }
    ''';

    try {
      final res = await _client.postJson(
        _anilistEndpoint,
        body: {
          'query': query,
          'variables': {'search': trimmed, 'isAdult': includeAdult},
        },
      );
      final resData = res.data;
      final root = resData is Map<String, dynamic> ? resData : null;
      final media =
          ((root?['data'] as Map<String, dynamic>?)?['Page']
                  as Map<String, dynamic>?)?['media']
              as List? ??
          const [];
      final items = media
          .whereType<Map<String, dynamic>>()
          .map(_mapAniListMedia)
          .toList();
      if (items.isNotEmpty) return items;
    } catch (e) {
      PrisvaLogger.error('AniList', 'Search failed, trying Kitsu', e);
    }

    // Tier 2: Kitsu Edge search fallback
    try {
      final res = await _client.getJson(
        kitsuSearchUri(trimmed, limit: 10),
        headers: _kitsuHeaders,
        maxRetries: 0,
      );
      final items = _parseKitsuList(res.data, includeAdult: includeAdult);
      if (items.isNotEmpty) return items;
    } catch (e) {
      PrisvaLogger.error('Kitsu', 'Search fallback failed, trying Jikan', e);
    }

    // Tier 3: Jikan search fallback
    try {
      final res = await _client.getJson(
        jikanUri(
          '/v4/anime?q=${Uri.encodeQueryComponent(trimmed)}&limit=10${includeAdult ? '' : '&sfw=true'}',
          proxyUrl: proxyUrl,
        ),
        maxRetries: 0,
      );
      return _parseJikanList(res.data);
    } catch (e) {
      PrisvaLogger.error('Jikan', 'Search fallback failed', e);
      return const [];
    }
  }

  List<MediaItem> _parseKitsuList(
    dynamic resData, {
    required bool includeAdult,
  }) {
    final root = resData is Map<String, dynamic> ? resData : null;
    final list = root?['data'] as List? ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map((entry) => _mapKitsuAnime(entry, includeAdult: includeAdult))
        .whereType<MediaItem>()
        .toList();
  }

  MediaItem? _mapKitsuAnime(
    Map<String, dynamic> raw, {
    required bool includeAdult,
  }) {
    final attrs = raw['attributes'] as Map<String, dynamic>? ?? const {};
    final isNsfw = (attrs['nsfw'] as bool?) ?? false;
    if (!includeAdult && isNsfw) return null;

    final idStr = (raw['id'] ?? '').toString();
    if (idStr.isEmpty) return null;

    final titles = attrs['titles'] as Map<String, dynamic>? ?? const {};
    final title = PrisvaSecurityGuard.sanitizeText(
      (titles['en'] ??
              titles['en_us'] ??
              attrs['canonicalTitle'] ??
              titles['en_jp'] ??
              'Anime')
          .toString(),
      maxLength: 120,
    );

    final startDate = (attrs['startDate'] ?? '').toString();
    final parsedYear =
        startDate.length >= 4 ? int.tryParse(startDate.substring(0, 4)) : null;
    final avgRating = double.tryParse((attrs['averageRating'] ?? '').toString());
    final rating10 = avgRating != null ? (avgRating / 10.0).clamp(0.0, 10.0) : 8.1;
    final epCount = attrs['episodeCount'] as int?;
    final posterMap = attrs['posterImage'] as Map<String, dynamic>? ?? const {};
    final coverMap = attrs['coverImage'] as Map<String, dynamic>? ?? const {};
    final posterUrl =
        (posterMap['large'] ?? posterMap['medium'] ?? posterMap['original'])
            as String?;
    final backdropUrl =
        (coverMap['large'] ?? coverMap['original'] ?? posterUrl) as String?;
    final ytId = PrisvaSecurityGuard.sanitizeYouTubeId(
      attrs['youtubeVideoId'] as String?,
    );

    return MediaItem(
      id: 'kitsu-$idStr',
      title: title,
      type: MediaType.anime,
      year: parsedYear ?? 2025,
      rating: double.parse(rating10.toStringAsFixed(1)),
      genres: const ['Anime'],
      qualityBadge: 'SUB',
      durationLabel: epCount != null ? '$epCount Eps' : 'Ongoing',
      accentColors: const [Color(0xFF2B2D3D), Color(0xFF12131A)],
      posterUrl: posterUrl,
      backdropUrl: backdropUrl,
      synopsis: PrisvaSecurityGuard.sanitizeText(
        (attrs['synopsis'] ?? attrs['description'] ?? '').toString(),
        maxLength: 700,
      ),
      trailerKey: ytId,
      sourceLabel: 'Kitsu Live',
    );
  }

  List<MediaItem> _parseJikanList(dynamic resData) {
    final root = resData is Map<String, dynamic> ? resData : null;
    final list = root?['data'] as List? ?? const [];
    return list.whereType<Map<String, dynamic>>().map((j) {
      final images =
          (j['images'] as Map<String, dynamic>?)?['jpg']
              as Map<String, dynamic>? ??
          const {};
      return MediaItem(
        id: 'jikan-${j['mal_id']}',
        title: PrisvaSecurityGuard.sanitizeText(
          (j['title_english'] ?? j['title'] ?? 'Anime').toString(),
          maxLength: 120,
        ),
        type: MediaType.anime,
        year: (j['year'] as int?) ?? 2025,
        rating: (j['score'] as num?)?.toDouble() ?? 8.2,
        genres: (j['genres'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map((g) => g['name']?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .take(3)
            .toList(),
        qualityBadge: 'SUB',
        durationLabel: '${j['episodes'] ?? 24} Eps',
        accentColors: const [Color(0xFF361D29), Color(0xFF131118)],
        posterUrl: images['large_image_url'] as String?,
        synopsis: PrisvaSecurityGuard.sanitizeText(
          (j['synopsis'] ?? '').toString(),
          maxLength: 600,
        ),
        sourceLabel: 'Jikan Live',
      );
    }).toList();
  }

  Future<MediaDetailBundle?> fetchKitsuDetail(MediaItem baseItem) async {
    final kitsuId = int.tryParse(baseItem.id.split('-').last);
    if (kitsuId == null) return null;
    try {
      final res = await _client.getJson(
        kitsuDetailUri(kitsuId),
        headers: _kitsuHeaders,
        maxRetries: 0,
      );
      final raw =
          (res.data as Map<String, dynamic>?)?['data'] as Map<String, dynamic>?;
      if (raw == null) return null;
      final item = _mapKitsuAnime(raw, includeAdult: true);
      if (item == null) return null;
      final attrs = raw['attributes'] as Map<String, dynamic>? ?? const {};
      final epCount = ((attrs['episodeCount'] as int?) ?? 12).clamp(1, 500);
      final epLen = (attrs['episodeLength'] as int?) ?? 24;
      final episodes = List.generate(
        epCount,
        (i) => EpisodeItem(
          id: 'kitsu-ep-$kitsuId-${i + 1}',
          seasonNumber: 1,
          episodeNumber: i + 1,
          title: 'Episode ${i + 1}',
          summary: 'Available in SUB/DUB via your active source.',
          runtimeMinutes: epLen,
          stillUrl: item.backdropUrl ?? item.posterUrl,
        ),
      );
      return MediaDetailBundle(
        item: item,
        episodes: episodes,
        trailerYouTubeId: item.trailerKey,
        trailerTitle: '${item.title} · Official PV',
      );
    } catch (e) {
      PrisvaLogger.error('Kitsu', 'Detail fetch failed', e);
      return null;
    }
  }

  Future<MediaDetailBundle?> fetchAnimeDetail(MediaItem baseItem) async {
    final anilistId =
        baseItem.anilistId ?? int.tryParse(baseItem.id.split('-').last);
    if (anilistId == null) return null;

    const query = r'''
      query ($id: Int) {
        Media(id: $id, type: ANIME) {
          id
          title { english romaji }
          description(asHtml: false)
          episodes
          duration
          averageScore
          seasonYear
          status
          genres
          coverImage { extraLarge }
          bannerImage
          trailer { id site }
          studios(isMain: true) { nodes { name } }
          nextAiringEpisode { episode airingAt }
          streamingEpisodes { title thumbnail }
          relations {
            edges {
              relationType
              node {
                id
                title { english romaji }
                seasonYear
                type
                coverImage { large }
              }
            }
          }
          characters(perPage: 6, sort: ROLE) {
            edges {
              role
              node {
                id
                name { full native }
                favourites
                description(asHtml: false)
                image { large }
              }
              voiceActors(language: JAPANESE, sort: FAVOURITES_DESC) {
                id
                name { full native }
                languageV2
                description(asHtml: false)
                image { large }
              }
            }
          }
          recommendations(sort: RATING_DESC, perPage: 8) {
            nodes {
              mediaRecommendation {
                id
                title { english romaji }
                episodes
                averageScore
                seasonYear
                genres
                coverImage { extraLarge large }
                bannerImage
              }
            }
          }
        }
      }
    ''';

    try {
      final res = await _client.postJson(
        _anilistEndpoint,
        body: {
          'query': query,
          'variables': {'id': anilistId},
        },
      );
      final resData = res.data;
      final root = resData is Map<String, dynamic> ? resData : null;
      final raw =
          (root?['data'] as Map<String, dynamic>?)?['Media']
              as Map<String, dynamic>?;
      if (raw == null) return null;

      final mappedItem = _mapAniListMedia(raw);
      final nextEp = raw['nextAiringEpisode'] as Map<String, dynamic>?;
      final nextEpNumber = nextEp?['episode'] as int?;
      final nextAirDate = nextEp?['airingAt'] is int
          ? DateTime.fromMillisecondsSinceEpoch(
              (nextEp!['airingAt'] as int) * 1000,
            )
          : null;
      final epCount =
          (raw['episodes'] as int?) ??
          (nextEpNumber != null && nextEpNumber > 1 ? nextEpNumber : 12);
      final streamingEps = (raw['streamingEpisodes'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();

      final safeCount = epCount.clamp(1, 2000);
      final episodes = List.generate(safeCount, (i) {
        final num = i + 1;
        final isUpcoming =
            nextEpNumber != null && num >= nextEpNumber && nextAirDate != null;
        final streamed = i < streamingEps.length ? streamingEps[i] : null;
        final streamedTitle = streamed?['title']?.toString().trim();
        final streamedThumb = streamed?['thumbnail']?.toString();
        return EpisodeItem(
          id: 'al-ep-$anilistId-$num',
          seasonNumber: 1,
          episodeNumber: num,
          title: (streamedTitle != null && streamedTitle.isNotEmpty)
              ? PrisvaSecurityGuard.sanitizeText(streamedTitle, maxLength: 100)
              : 'Episode $num',
          summary: isUpcoming
              ? 'Scheduled simulcast broadcast.'
              : 'Available in 1080p SUB/DUB.',
          runtimeMinutes: (raw['duration'] as int?) ?? 24,
          airDate: isUpcoming ? nextAirDate : null,
          stillUrl: streamedThumb ?? mappedItem.backdropUrl ?? mappedItem.posterUrl,
        );
      });

      final watchOrder =
          ((raw['relations'] as Map<String, dynamic>?)?['edges'] as List? ??
                  const [])
              .whereType<Map<String, dynamic>>()
              .map((edge) {
                final relType = (edge['relationType'] ?? 'RELATED').toString();
                final node = edge['node'] as Map<String, dynamic>?;
                if (node == null ||
                    node['type'] != 'ANIME' ||
                    relType.toUpperCase() == 'CHARACTER') {
                  return null;
                }
                final titles =
                    node['title'] as Map<String, dynamic>? ?? const {};
                return WatchOrderNode(
                  mediaId: 'al-${node['id']}',
                  relationType: relType,
                  title: PrisvaSecurityGuard.sanitizeText(
                    (titles['english'] ?? titles['romaji'] ?? '').toString(),
                    maxLength: 100,
                  ),
                  year: (node['seasonYear'] as int?) ?? 2024,
                  type: MediaType.anime,
                  posterUrl:
                      (node['coverImage'] as Map<String, dynamic>?)?['large']
                          as String?,
                );
              })
              .whereType<WatchOrderNode>()
              .take(8)
              .toList();

      final characters =
          ((raw['characters'] as Map<String, dynamic>?)?['edges'] as List? ??
                  const [])
              .whereType<Map<String, dynamic>>()
              .map((edge) {
                final node = edge['node'] as Map<String, dynamic>? ?? const {};
                final names = node['name'] as Map<String, dynamic>? ?? const {};
                final vas = (edge['voiceActors'] as List? ?? const [])
                    .whereType<Map<String, dynamic>>()
                    .map((va) {
                      final vaName =
                          va['name'] as Map<String, dynamic>? ?? const {};
                      return VoiceActorProfile(
                        id: 'al-va-${va['id']}',
                        name: PrisvaSecurityGuard.sanitizeText(
                          (vaName['full'] ?? '').toString(),
                          maxLength: 80,
                        ),
                        nativeName: (vaName['native'] ?? '').toString(),
                        language: (va['languageV2'] ?? 'Japanese').toString(),
                        roleCountLabel: 'Voice Actor',
                        bio: PrisvaSecurityGuard.sanitizeText(
                          _splitBioAndSpoilers(
                            (va['description'] ?? '').toString(),
                          ).bio,
                          maxLength: 400,
                        ),
                        imageUrl:
                            (va['image'] as Map<String, dynamic>?)?['large']
                                as String?,
                      );
                    })
                    .toList();
                final parsedChar = _splitBioAndSpoilers(
                  (node['description'] ?? '').toString(),
                );
                return AnimeCharacterProfile(
                  id: 'al-char-${node['id']}',
                  name: PrisvaSecurityGuard.sanitizeText(
                    (names['full'] ?? '').toString(),
                    maxLength: 80,
                  ),
                  nativeName: (names['native'] ?? '').toString(),
                  roleLabel: (edge['role'] ?? 'MAIN').toString(),
                  favoritesCount: '${node['favourites'] ?? 0} Favorites',
                  bio: PrisvaSecurityGuard.sanitizeText(
                    parsedChar.bio,
                    maxLength: 500,
                  ),
                  spoilerBio: PrisvaSecurityGuard.sanitizeText(
                    parsedChar.spoiler,
                    maxLength: 400,
                  ),
                  imageUrl:
                      (node['image'] as Map<String, dynamic>?)?['large']
                          as String?,
                  seiyuu: vas,
                );
              })
              .toList();

      final recsRaw =
          ((raw['recommendations'] as Map<String, dynamic>?)?['nodes']
                  as List? ??
              const [])
              .whereType<Map<String, dynamic>>()
              .map((n) => n['mediaRecommendation'])
              .whereType<Map<String, dynamic>>()
              .map(_mapAniListMedia)
              .toList();

      return MediaDetailBundle(
        item: mappedItem,
        episodes: episodes,
        watchOrder: watchOrder,
        characters: characters,
        recommendations: recsRaw,
        trailerYouTubeId: mappedItem.trailerKey,
        trailerTitle: '${mappedItem.title} · Official PV',
      );
    } catch (e) {
      PrisvaLogger.error('AniList', 'Detail fetch failed', e);
      return null;
    }
  }

  /// Fetches a live AniList character bio, voice actors, and anime appearances.
  Future<AnimeCharacterProfile?> fetchCharacterDetail(int characterId) async {
    const query = r'''
      query ($id: Int) {
        Character(id: $id) {
          id
          name { full native }
          favourites
          description(asHtml: false)
          image { large }
          media(perPage: 10, sort: POPULARITY_DESC) {
            edges {
              characterRole
              node {
                id
                type
                title { english romaji }
                seasonYear
                coverImage { large }
              }
              voiceActors(language: JAPANESE, sort: FAVOURITES_DESC) {
                id
                name { full native }
                languageV2
                image { large }
              }
            }
          }
        }
      }
    ''';
    try {
      final res = await _client.postJson(
        _anilistEndpoint,
        body: {'query': query, 'variables': {'id': characterId}},
      );
      final raw =
          ((res.data as Map<String, dynamic>?)?['data']
                  as Map<String, dynamic>?)?['Character']
              as Map<String, dynamic>?;
      if (raw == null) return null;

      final names = raw['name'] as Map<String, dynamic>? ?? const {};
      final mediaEdges =
          ((raw['media'] as Map<String, dynamic>?)?['edges'] as List? ??
                  const [])
              .whereType<Map<String, dynamic>>();

      final works = <PersonWork>[];
      final seenMedia = <String>{};
      final vaMap = <String, VoiceActorProfile>{};

      for (final edge in mediaEdges) {
        final node = edge['node'] as Map<String, dynamic>?;
        if (node != null && node['type'] == 'ANIME') {
          final workId = 'al-${node['id']}';
          if (seenMedia.add(workId)) {
            final t = node['title'] as Map<String, dynamic>? ?? const {};
            works.add(
              PersonWork(
                mediaId: workId,
                title: PrisvaSecurityGuard.sanitizeText(
                  (t['english'] ?? t['romaji'] ?? 'Anime').toString(),
                  maxLength: 100,
                ),
                roleLabel: (edge['characterRole'] ?? 'MAIN').toString(),
                year: (node['seasonYear'] as int?) ?? 2024,
                type: MediaType.anime,
                posterUrl:
                    (node['coverImage'] as Map<String, dynamic>?)?['large']
                        as String?,
              ),
            );
          }
        }
        for (final va in (edge['voiceActors'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()) {
          final vaId = 'al-va-${va['id']}';
          if (vaMap.containsKey(vaId)) continue;
          final vn = va['name'] as Map<String, dynamic>? ?? const {};
          vaMap[vaId] = VoiceActorProfile(
            id: vaId,
            name: PrisvaSecurityGuard.sanitizeText(
              (vn['full'] ?? '').toString(),
              maxLength: 80,
            ),
            nativeName: (vn['native'] ?? '').toString(),
            language: (va['languageV2'] ?? 'Japanese').toString(),
            roleCountLabel: 'Voice Actor',
            bio: '',
            imageUrl:
                (va['image'] as Map<String, dynamic>?)?['large'] as String?,
          );
        }
      }

      final parsedBio = _splitBioAndSpoilers(
        (raw['description'] ?? 'No biography provided.').toString(),
      );
      return AnimeCharacterProfile(
        id: 'al-char-${raw['id']}',
        name: PrisvaSecurityGuard.sanitizeText(
          (names['full'] ?? '').toString(),
          maxLength: 80,
        ),
        nativeName: (names['native'] ?? '').toString(),
        roleLabel: works.isNotEmpty ? works.first.roleLabel : 'Character',
        favoritesCount: '${raw['favourites'] ?? 0} Favorites',
        bio: PrisvaSecurityGuard.sanitizeText(
          parsedBio.bio.isEmpty ? 'No biography provided.' : parsedBio.bio,
          maxLength: 900,
        ),
        spoilerBio: PrisvaSecurityGuard.sanitizeText(
          parsedBio.spoiler,
          maxLength: 700,
        ),
        imageUrl: (raw['image'] as Map<String, dynamic>?)?['large'] as String?,
        seiyuu: vaMap.values.toList(),
        appearingIn: works,
      );
    } catch (e) {
      PrisvaLogger.error('AniList', 'Character fetch failed', e);
      return null;
    }
  }

  /// Fetches a live AniList voice actor (Seiyuu) profile and character↔anime credits.
  Future<VoiceActorProfile?> fetchVoiceActorDetail(int staffId) async {
    const query = r'''
      query ($id: Int) {
        Staff(id: $id) {
          id
          name { full native }
          languageV2
          description(asHtml: false)
          image { large }
          characterMedia(perPage: 14, sort: POPULARITY_DESC) {
            edges {
              characterRole
              node {
                id
                type
                title { english romaji }
                seasonYear
                coverImage { large }
              }
              characters {
                id
                name { full }
                image { large }
              }
            }
          }
        }
      }
    ''';
    try {
      final res = await _client.postJson(
        _anilistEndpoint,
        body: {'query': query, 'variables': {'id': staffId}},
      );
      final raw =
          ((res.data as Map<String, dynamic>?)?['data']
                  as Map<String, dynamic>?)?['Staff']
              as Map<String, dynamic>?;
      if (raw == null) return null;

      final names = raw['name'] as Map<String, dynamic>? ?? const {};
      final edges =
          ((raw['characterMedia'] as Map<String, dynamic>?)?['edges']
                  as List? ??
              const [])
              .whereType<Map<String, dynamic>>();

      final roles = <SeiyuuRoleEntry>[];
      final seen = <String>{};
      for (final edge in edges) {
        final node = edge['node'] as Map<String, dynamic>?;
        final chars = (edge['characters'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
        if (node == null || chars.isEmpty || node['type'] != 'ANIME') continue;
        final ch = chars.first;
        final animeId = 'al-${node['id']}';
        final charId = 'al-char-${ch['id']}';
        if (!seen.add('$animeId-$charId')) continue;
        final t = node['title'] as Map<String, dynamic>? ?? const {};
        final cn = ch['name'] as Map<String, dynamic>? ?? const {};
        roles.add(
          SeiyuuRoleEntry(
            characterId: charId,
            characterName: PrisvaSecurityGuard.sanitizeText(
              (cn['full'] ?? 'Character').toString(),
              maxLength: 80,
            ),
            characterRole: (edge['characterRole'] ?? 'MAIN').toString(),
            animeId: animeId,
            animeTitle: PrisvaSecurityGuard.sanitizeText(
              (t['english'] ?? t['romaji'] ?? 'Anime').toString(),
              maxLength: 100,
            ),
            year: (node['seasonYear'] as int?) ?? 2024,
            characterImageUrl:
                (ch['image'] as Map<String, dynamic>?)?['large'] as String?,
            animePosterUrl:
                (node['coverImage'] as Map<String, dynamic>?)?['large']
                    as String?,
          ),
        );
      }

      final cleanVaBio = _splitBioAndSpoilers(
        (raw['description'] ?? 'No biography provided.').toString(),
      ).bio;
      return VoiceActorProfile(
        id: 'al-va-${raw['id']}',
        name: PrisvaSecurityGuard.sanitizeText(
          (names['full'] ?? '').toString(),
          maxLength: 80,
        ),
        nativeName: (names['native'] ?? '').toString(),
        language: (raw['languageV2'] ?? 'Japanese').toString(),
        roleCountLabel: '${roles.length} Roles',
        bio: PrisvaSecurityGuard.sanitizeText(
          cleanVaBio.isEmpty ? 'No biography provided.' : cleanVaBio,
          maxLength: 900,
        ),
        imageUrl: (raw['image'] as Map<String, dynamic>?)?['large'] as String?,
        roles: roles,
      );
    } catch (e) {
      PrisvaLogger.error('AniList', 'Voice actor fetch failed', e);
      return null;
    }
  }

  MediaItem _mapAniListMedia(Map<String, dynamic> m) {
    final titles = m['title'] as Map<String, dynamic>? ?? const {};
    final title = PrisvaSecurityGuard.sanitizeText(
      (titles['english'] ?? titles['romaji'] ?? 'Anime').toString(),
      maxLength: 120,
    );
    final cover = m['coverImage'] as Map<String, dynamic>? ?? const {};
    final studios =
        (m['studios'] as Map<String, dynamic>?)?['nodes'] as List? ?? const [];
    final studioName = studios.isNotEmpty
        ? ((studios.first as Map<String, dynamic>)['name']?.toString() ?? '')
        : '';
    final nextEp = m['nextAiringEpisode'] as Map<String, dynamic>?;
    final releasedEps =
        (m['episodes'] as int?) ??
        (nextEp != null && nextEp['episode'] is int
            ? ((nextEp['episode'] as int) - 1).clamp(1, 5000)
            : null);
    final airingAtSec = nextEp?['airingAt'] as int?;
    final nextDate = airingAtSec != null
        ? DateTime.fromMillisecondsSinceEpoch(airingAtSec * 1000)
        : null;
    String? countdown;
    if (nextEp != null && nextDate != null) {
      final diff = nextDate.difference(DateTime.now());
      final days = diff.inDays.clamp(0, 999);
      final hours = diff.inHours.remainder(24).clamp(0, 23);
      countdown = 'Ep ${nextEp['episode']} in ${days}d ${hours}h';
    }
    final trailer = m['trailer'] as Map<String, dynamic>?;
    final safeYtId = trailer?['site'] == 'youtube'
        ? PrisvaSecurityGuard.sanitizeYouTubeId(trailer?['id'] as String?)
        : null;

    return MediaItem(
      id: 'al-${m['id']}',
      anilistId: m['id'] as int?,
      title: title,
      type: MediaType.anime,
      year: (m['seasonYear'] as int?) ?? 2025,
      rating: ((m['averageScore'] as num?)?.toDouble() ?? 84.0) / 10.0,
      genres: (m['genres'] as List? ?? const [])
          .map((g) => g.toString())
          .take(3)
          .toList(),
      qualityBadge: 'SUB · DUB',
      durationLabel: releasedEps != null ? '$releasedEps Eps' : 'Ongoing',
      accentColors: const [Color(0xFF2B2D3D), Color(0xFF12131A)],
      studioOrNetwork: studioName,
      posterUrl: (cover['extraLarge'] ?? cover['large']) as String?,
      backdropUrl:
          (m['bannerImage'] as String?) ??
          (cover['extraLarge'] ?? cover['large']) as String?,
      synopsis: PrisvaSecurityGuard.sanitizeText(
        _splitBioAndSpoilers((m['description'] ?? '').toString()).bio,
        maxLength: 700,
      ),
      nextEpisodeDate: nextDate,
      nextEpisodeLabel: countdown,
      airingCountdownLabel: countdown,
      trailerKey: safeYtId,
      sourceLabel: 'AniList Live',
    );
  }

  static ({String bio, String spoiler}) _splitBioAndSpoilers(String raw) {
    final spoilers = <String>[];
    var clean = raw.replaceAllMapped(
      RegExp(r'~!([\s\S]*?)!~'),
      (match) {
        final secret = (match.group(1) ?? '').trim();
        if (secret.isNotEmpty) spoilers.add(secret);
        return '';
      },
    );

    String stripFormatting(String input) {
      return input
          .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
          .replaceAll(RegExp(r'<[^>]*>'), '')
          .replaceAllMapped(
            RegExp(r'\[([^\]]+)\]\([^)]+\)'),
            (m) => m.group(1) ?? '',
          )
          .replaceAll('__', '')
          .replaceAll('**', '')
          .replaceAll(RegExp(r'\n{3,}'), '\n\n')
          .trim();
    }

    return (
      bio: stripFormatting(clean),
      spoiler: stripFormatting(spoilers.join('\n\n')),
    );
  }
}

final anilistJikanServiceProvider = Provider<AniListJikanService>((ref) {
  return AniListJikanService(ref.watch(resilientDioClientProvider));
});
