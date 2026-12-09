part of 'anilist_jikan_service.dart';

List<MediaItem> _parseKitsuList(dynamic resData, {required bool includeAdult}) {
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
  final parsedYear = startDate.length >= 4
      ? int.tryParse(startDate.substring(0, 4))
      : null;
  final avgRating = double.tryParse((attrs['averageRating'] ?? '').toString());
  final rating10 = avgRating != null
      ? (avgRating / 10.0).clamp(0.0, 10.0)
      : 8.1;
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
      trailerKey: _extractSanitizedYouTubeId(
        j['trailer'] as Map<String, dynamic>?,
      ),
      originalLanguage: 'ja',
      voteCount: (j['members'] as num?)?.toInt(),
      popularity: (j['popularity'] as num?)?.toDouble(),
      sourceLabel: 'Jikan Live',
    );
  }).toList();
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

  final status = (m['status'] ?? '').toString().toUpperCase();
  final startMap = m['startDate'] as Map<String, dynamic>?;
  DateTime? releaseDate;
  if (status == 'NOT_YET_RELEASED' &&
      startMap != null &&
      startMap['year'] is int) {
    releaseDate = DateTime(
      startMap['year'] as int,
      (startMap['month'] as int?) ?? 1,
      (startMap['day'] as int?) ?? 1,
    );
  }

  return MediaItem(
    id: 'al-${m['id']}',
    anilistId: m['id'] as int?,
    title: title,
    type: MediaType.anime,
    year: (m['seasonYear'] as int?) ?? (startMap?['year'] as int?) ?? 2025,
    rating: ((m['averageScore'] as num?)?.toDouble() ?? 84.0) / 10.0,
    genres: (m['genres'] as List? ?? const [])
        .map((g) => g.toString())
        .take(3)
        .toList(),
    qualityBadge: 'SUB · DUB',
    durationLabel: releasedEps != null ? '$releasedEps Eps' : 'Ongoing',
    accentColors: const [Color(0xFF2B2D3D), Color(0xFF12131A)],
    studioOrNetwork: studioName,
    releaseDate: releaseDate,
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
    originalLanguage: 'ja',
    popularity: (m['popularity'] as num?)?.toDouble(),
    voteCount: (m['favourites'] as num?)?.toInt(),
    formatLabel: _formatLabel(m['format']),
    sourceLabel: 'AniList Live',
  );
}

({String bio, String spoiler}) _splitBioAndSpoilers(String raw) {
  final spoilers = <String>[];
  var clean = raw.replaceAllMapped(RegExp(r'~!([\s\S]*?)!~'), (match) {
    final secret = (match.group(1) ?? '').trim();
    if (secret.isNotEmpty) spoilers.add(secret);
    return '';
  });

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

String? _formatLabel(dynamic rawFormat) {
  final value = rawFormat?.toString().trim().toUpperCase() ?? '';
  if (value.isEmpty) return null;
  return value.replaceAll('_', ' ');
}

String? _extractSanitizedYouTubeId(Map<String, dynamic>? trailer) {
  if (trailer == null) return null;
  final candidates = [
    trailer['youtube_id']?.toString(),
    trailer['embed_url']?.toString(),
    trailer['url']?.toString(),
  ];
  for (final raw in candidates) {
    final safe = PrisvaSecurityGuard.sanitizeYouTubeId(
      raw?.replaceFirst('youtube-nocookie.com', 'youtube.com'),
    );
    if (safe != null) return safe;
  }
  return null;
}

int _compareWatchOrderNodes(WatchOrderNode a, WatchOrderNode b) {
  const relationRank = <String, int>{
    'PREQUEL': 0,
    'PARENT': 1,
    'MAIN': 2,
    'SEQUEL': 3,
    'SUMMARY': 4,
    'COMPILATION': 4,
    'SIDE_STORY': 5,
    'SPIN_OFF': 6,
    'ALTERNATIVE': 7,
  };
  const formatRank = <String, int>{
    'TV': 0,
    'ONA': 1,
    'MOVIE': 2,
    'OVA': 3,
    'TV SHORT': 4,
    'SPECIAL': 5,
  };
  final ra = relationRank[a.relationType.toUpperCase()] ?? 8;
  final rb = relationRank[b.relationType.toUpperCase()] ?? 8;
  if (ra != rb) return ra.compareTo(rb);

  final fa = formatRank[(a.formatLabel ?? '').toUpperCase()] ?? 6;
  final fb = formatRank[(b.formatLabel ?? '').toUpperCase()] ?? 6;
  if (fa != fb) return fa.compareTo(fb);

  return a.year.compareTo(b.year);
}
