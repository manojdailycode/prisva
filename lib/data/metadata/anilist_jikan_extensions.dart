part of 'anilist_jikan_service.dart';

extension AniListJikanDetailExtensions on AniListJikanService {
  Future<MediaDetailBundle?> fetchKitsuDetail(MediaItem baseItem) async {
    final kitsuId = int.tryParse(baseItem.id.split('-').last);
    if (kitsuId == null) return null;
    try {
      final res = await _client.getJson(
        AniListJikanService.kitsuDetailUri(kitsuId),
        headers: AniListJikanService._kitsuHeaders,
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
        AniListJikanService._anilistEndpoint,
        body: {
          'query': query,
          'variables': {'id': characterId},
        },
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
        for (final va
            in (edge['voiceActors'] as List? ?? const [])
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
        AniListJikanService._anilistEndpoint,
        body: {
          'query': query,
          'variables': {'id': staffId},
        },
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
}
