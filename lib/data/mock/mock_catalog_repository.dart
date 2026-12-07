import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

/// Deterministic mock catalog matching Prisva's Stitch flagship designs.
class MockCatalogRepository {
  List<MediaItem> fetchCatalog() {
    return [
      MediaItem(
        id: 'dune-2',
        title: 'Dune: Part Two',
        type: MediaType.movie,
        year: 2024,
        rating: 8.8,
        genres: const ['Sci-Fi', 'Adventure'],
        durationLabel: '2h 46m',
        qualityBadge: '4K HDR',
        releaseDate: DateTime(2024, 3, 1),
        accentColors: const [Color(0xFF3E2918), Color(0xFF141114)],
        synopsis:
            'Paul Atreides unites with Chani and the Fremen while seeking revenge against the conspirators who destroyed his family.',
      ),
      MediaItem(
        id: 'dune-3',
        title: 'Dune: Part Three',
        type: MediaType.movie,
        year: 2026,
        rating: 0.0,
        genres: const ['Sci-Fi', 'Drama'],
        durationLabel: 'Coming Soon',
        qualityBadge: 'IMAX',
        releaseDate: DateTime(2026, 12, 18),
        accentColors: const [Color(0xFF4A331C), Color(0xFF171310)],
        synopsis:
            'The next chapter of Paul Muad\'Dib\'s rule across the Imperium.',
      ),
      MediaItem(
        id: 'neon-rain',
        title: 'Neon Rain',
        type: MediaType.movie,
        year: 2024,
        rating: 8.4,
        genres: const ['Cyberpunk', 'Thriller'],
        durationLabel: '2h 08m',
        qualityBadge: '4K',
        releaseDate: DateTime(2024, 10, 11),
        accentColors: const [Color(0xFF202B38), Color(0xFF101319)],
      ),
      MediaItem(
        id: 'eclipse-blade',
        title: 'Eclipse Blade',
        type: MediaType.anime,
        year: 2025,
        rating: 9.1,
        genres: const ['Action', 'Fantasy'],
        durationLabel: '24 Eps',
        qualityBadge: 'SUB',
        releaseDate: DateTime(2025, 4, 6),
        nextEpisodeDate: DateTime(2026, 12, 14),
        nextEpisodeLabel: 'Ep 15 in 9d',
        accentColors: const [Color(0xFF361D29), Color(0xFF131118)],
      ),
      MediaItem(
        id: 'severance',
        title: 'Severance',
        type: MediaType.series,
        year: 2025,
        rating: 8.9,
        genres: const ['Mystery', 'Sci-Fi'],
        durationLabel: '2 Seasons',
        qualityBadge: '4K',
        releaseDate: DateTime(2022, 2, 18),
        nextEpisodeDate: DateTime(2026, 12, 14),
        nextEpisodeLabel: 'S2·E5 airs Dec 14',
        accentColors: const [Color(0xFF1E2B2A), Color(0xFF101414)],
      ),
      MediaItem(
        id: 'frieren',
        title: 'Frieren: Beyond Journey\'s End',
        type: MediaType.anime,
        year: 2024,
        rating: 9.2,
        genres: const ['Adventure', 'Drama'],
        durationLabel: '28 Eps',
        qualityBadge: '4K',
        releaseDate: DateTime(2023, 9, 29),
        accentColors: const [Color(0xFF2B2D3D), Color(0xFF12131A)],
      ),
    ];
  }

  List<ContinueWatchingItem> fetchContinueWatching() {
    return const [
      ContinueWatchingItem(
        mediaId: 'severance',
        title: 'Severance',
        type: MediaType.series,
        remainingLabel: '24m left · S1 E4',
        progress: 0.66,
        accentColors: [Color(0xFF233736), Color(0xFF121617)],
      ),
      ContinueWatchingItem(
        mediaId: 'eclipse-blade',
        title: 'Jujutsu Kaisen',
        type: MediaType.anime,
        remainingLabel: '14m left · EP 14',
        progress: 0.42,
        accentColors: [Color(0xFF3A202E), Color(0xFF151118)],
      ),
      ContinueWatchingItem(
        mediaId: 'dune-2',
        title: 'Dune: Part Two',
        type: MediaType.movie,
        remainingLabel: '42m left',
        progress: 0.74,
        accentColors: [Color(0xFF452E19), Color(0xFF151210)],
      ),
    ];
  }

  List<PrisvaNotificationItem> fetchNotifications() {
    return const [
      PrisvaNotificationItem(
        id: 'n1',
        mediaId: 'neon-rain',
        title: 'Neon Rain · 4K Director\'s Cut',
        subtitle: 'Your saved release alert is now streaming in HDR',
        timeLabel: 'Released Today',
        isUnread: true,
        isReleasedNow: true,
        category: NotificationCategory.releases,
        actionLabel: 'Watch / Find Streams',
        hasTrailer: true,
        accentColors: [Color(0xFF202B38), Color(0xFF101319)],
      ),
      PrisvaNotificationItem(
        id: 'n2',
        mediaId: 'frieren',
        title: 'Frieren · Ep 15 (SUB) Dropped',
        subtitle: 'New simulcast episode is ready to stream',
        timeLabel: '14m ago',
        isUnread: true,
        isReleasedNow: true,
        category: NotificationCategory.episodes,
        actionLabel: 'Play Ep 15',
        accentColors: [Color(0xFF2B2D3D), Color(0xFF12131A)],
      ),
      PrisvaNotificationItem(
        id: 'n3',
        mediaId: 'severance',
        title: 'Severance · S2 E4 aired',
        subtitle: 'Tap to resume in 4K HDR',
        timeLabel: '2d ago',
        isUnread: false,
        isReleasedNow: true,
        category: NotificationCategory.episodes,
        actionLabel: 'Resume',
        accentColors: [Color(0xFF1E2B2A), Color(0xFF101414)],
      ),
      PrisvaNotificationItem(
        id: 'n4',
        mediaId: 'dune-3',
        title: 'Dune: Part Three',
        subtitle: 'Releases Dec 18',
        timeLabel: 'Upcoming',
        isUnread: false,
        isReleasedNow: false,
        category: NotificationCategory.upcoming,
        actionLabel: 'Reminder',
        isReminderActive: true,
        accentColors: [Color(0xFF4A331C), Color(0xFF171310)],
      ),
    ];
  }

  List<LocalMediaFile> fetchLocalFiles() {
    return const [
      LocalMediaFile(
        id: 'local-1',
        fileName: 'Dune.Part.Two.2024.2160p.DV.HDR.MKV',
        folderLabel: 'Movies / 4K HDR',
        codecBadge: 'HEVC · 4K',
        sizeLabel: '18.4 GB',
        accentColors: [Color(0xFF3E2918), Color(0xFF141114)],
      ),
      LocalMediaFile(
        id: 'local-2',
        fileName: 'Frieren.S01E15.1080p.HEVC.FLAC.MKV',
        folderLabel: 'Anime / Simulcast',
        codecBadge: 'HEVC · 10-bit',
        sizeLabel: '1.4 GB',
        accentColors: [Color(0xFF2B2D3D), Color(0xFF12131A)],
      ),
      LocalMediaFile(
        id: 'local-3',
        fileName: 'Severance.S02E04.4K.WEB-DL.MKV',
        folderLabel: 'Series / Offline',
        codecBadge: 'Dolby Atmos',
        sizeLabel: '4.8 GB',
        accentColors: [Color(0xFF1E2B2A), Color(0xFF101414)],
      ),
    ];
  }

  List<List<Color>> searchBentoGradients() {
    return const [
      [Color(0xFF3E2918), Color(0xFF141114)],
      [Color(0xFF361D29), Color(0xFF131118)],
      [Color(0xFF1E2B2A), Color(0xFF101414)],
      [Color(0xFF202B38), Color(0xFF101319)],
      [Color(0xFF23252C), Color(0xFF111216)],
    ];
  }

  MediaDetailBundle fetchDetailBundle(MediaItem item) {
    final catalog = fetchCatalog();
    final recs = catalog.where((m) => m.id != item.id).take(4).toList();
    final sampleStreams = const [
      StreamCandidate(
        id: 's1',
        sourceName: 'Cinema JSON Backend',
        label: 'Server 1 · 1080p HEVC',
        url:
            'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
        quality: '1080p',
        format: 'MP4 · HEVC',
        latencyMs: 38,
        subtitles: [
          SubtitleOption(
            id: 'sub-en',
            label: 'English (.SRT)',
            languageCode: 'en',
          ),
          SubtitleOption(
            id: 'sub-ja',
            label: 'Japanese (.ASS)',
            languageCode: 'ja',
          ),
        ],
      ),
      StreamCandidate(
        id: 's2',
        sourceName: 'Backup Mirror',
        label: 'Server 2 · 720p HLS',
        url:
            'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
        quality: '720p',
        format: 'M3U8',
        latencyMs: 64,
      ),
    ];

    const chapters = [
      PlayerChapter(title: '01 · Opening Prologue', timestamp: Duration.zero),
      PlayerChapter(
        title: '02 · Rising Horizon',
        timestamp: Duration(minutes: 4, seconds: 15),
      ),
      PlayerChapter(
        title: '03 · Storm in the Dune Sea',
        timestamp: Duration(minutes: 14, seconds: 20),
      ),
      PlayerChapter(
        title: '04 · Climax & Epilogue',
        timestamp: Duration(minutes: 28, seconds: 50),
      ),
    ];

    const lines = [
      DialogueLine(
        timestamp: Duration(seconds: 12),
        text: 'Power over spice is power over all.',
      ),
      DialogueLine(
        timestamp: Duration(minutes: 2, seconds: 14),
        text: 'Long live the fighters of the desert.',
      ),
      DialogueLine(
        timestamp: Duration(minutes: 4, seconds: 18),
        text: 'We leave at dawn before the storm hits.',
      ),
      DialogueLine(
        timestamp: Duration(minutes: 6, seconds: 42),
        text: 'Stay close to the ridge and watch the horizon.',
      ),
    ];

    if (item.type == MediaType.anime) {
      return MediaDetailBundle(
        item: item,
        techSummary: 'SUB / DUB · .ASS Styled · Source: HiAnime JS',
        episodes: [
          EpisodeItem(
            id: '${item.id}-e12',
            seasonNumber: 1,
            episodeNumber: 12,
            title: 'Autumn Detour',
            summary: 'A quiet side mission before the capital arc begins.',
            runtimeMinutes: 23,
            progress: 1.0,
            isWatched: true,
            isFiller: true,
          ),
          EpisodeItem(
            id: '${item.id}-e13',
            seasonNumber: 1,
            episodeNumber: 13,
            title: 'Crimson Shrine',
            summary: 'An ancient barrier weakens inside the courtyard.',
            runtimeMinutes: 24,
            progress: 1.0,
            isWatched: true,
          ),
          EpisodeItem(
            id: '${item.id}-e14',
            seasonNumber: 1,
            episodeNumber: 14,
            title: 'Rain Over Shibuya',
            summary: 'Surge of energy erupts beneath the northern station.',
            runtimeMinutes: 24,
            progress: 0.42,
          ),
          EpisodeItem(
            id: '${item.id}-e15',
            seasonNumber: 1,
            episodeNumber: 15,
            title: 'Path of Light',
            summary: 'Scheduled upcoming simulcast broadcast.',
            runtimeMinutes: 24,
            airDate: item.nextEpisodeDate ?? DateTime(2026, 12, 14),
          ),
        ],
        watchOrder: [
          WatchOrderNode(
            mediaId: item.id,
            relationType: 'MAIN',
            title: item.title,
            year: item.year,
            type: MediaType.anime,
            formatLabel: 'TV',
            episodeCount: 28,
            isCurrent: true,
          ),
          const WatchOrderNode(
            mediaId: 'frieren',
            relationType: 'SEQUEL',
            title: 'Season 2 · Cour 2',
            year: 2026,
            type: MediaType.anime,
            formatLabel: 'TV',
            episodeCount: 15,
          ),
          const WatchOrderNode(
            mediaId: 'eclipse-blade',
            relationType: 'MOVIE',
            title: 'The Movie: Eclipse Zero',
            year: 2025,
            type: MediaType.anime,
            formatLabel: 'MOVIE',
          ),
        ],
        characters: fetchCharacters(),
        recommendations: recs,
        streams: sampleStreams,
        chapters: chapters,
        dialogueLines: lines,
        ostList: const [
          'OP · Yusha — YOASOBI',
          'ED · Anytime Anywhere — milet',
        ],
        trailerYouTubeId: 'ZEkwCGJ3o7M',
        trailerTitle: '${item.title} · Official Anime PV',
      );
    }

    if (item.type == MediaType.series) {
      return MediaDetailBundle(
        item: item,
        techSummary: '4K HDR · Dolby Atmos · Source: Cinema JSON',
        seasons: const [1, 2],
        episodes: [
          EpisodeItem(
            id: '${item.id}-s2e5',
            seasonNumber: 2,
            episodeNumber: 5,
            title: 'Cold Harbor',
            summary: 'Scheduled upcoming broadcast.',
            runtimeMinutes: 46,
            airDate: item.nextEpisodeDate ?? DateTime(2026, 12, 14),
          ),
          EpisodeItem(
            id: '${item.id}-s2e4',
            seasonNumber: 2,
            episodeNumber: 4,
            title: 'The Red Door',
            summary:
                'A restricted wing opens after hours, forcing the team into an uneasy truce.',
            runtimeMinutes: 48,
            progress: 0.66,
          ),
          EpisodeItem(
            id: '${item.id}-s2e3',
            seasonNumber: 2,
            episodeNumber: 3,
            title: 'Night Shift',
            summary: 'An unexpected visitor arrives with an unmarked ledger.',
            runtimeMinutes: 44,
            progress: 1.0,
            isWatched: true,
          ),
        ],
        cast: fetchPeople(),
        recommendations: recs,
        streams: sampleStreams,
        chapters: chapters,
        dialogueLines: lines,
        trailerYouTubeId: 'xEQP4VVuyrY',
        trailerTitle: '${item.title} · Season 2 Trailer',
      );
    }

    return MediaDetailBundle(
      item: item,
      collectionTitle: item.id.startsWith('dune')
          ? 'Part of the Dune Collection'
          : null,
      collectionSubtitle: item.id.startsWith('dune')
          ? '3 Films · 2021–2026'
          : null,
      techSummary: '4K Dolby Vision · HEVC 10-bit · Source: Local/JSON',
      cast: fetchPeople(),
      recommendations: recs,
      streams: sampleStreams,
      chapters: chapters,
      dialogueLines: lines,
      trailerYouTubeId: 'Way9Dexny3w',
      trailerTitle: '${item.title} · Official Trailer',
    );
  }

  List<CastPerson> fetchPeople() {
    return const [
      CastPerson(
        id: 'p-villeneuve',
        name: 'Denis Villeneuve',
        role: 'Director',
        department: 'Directing',
        birthInfo: 'Born 1967 · Québec, Canada',
        bio:
            'Academy Award-nominated filmmaker known for sweeping sci-fi cinema including Arrival, Blade Runner 2049, and the Dune trilogy.',
        filmography: [
          PersonWork(
            mediaId: 'dune-3',
            title: 'Dune: Part Three',
            roleLabel: 'Director · Writer',
            year: 2026,
            type: MediaType.movie,
          ),
          PersonWork(
            mediaId: 'dune-2',
            title: 'Dune: Part Two',
            roleLabel: 'Director · Producer',
            year: 2024,
            type: MediaType.movie,
            inLibrary: true,
          ),
          PersonWork(
            mediaId: 'neon-rain',
            title: 'Neon Rain',
            roleLabel: 'Producer',
            year: 2024,
            type: MediaType.movie,
          ),
        ],
      ),
      CastPerson(
        id: 'p-chalamet',
        name: 'Timothée Chalamet',
        role: 'Paul Atreides',
        department: 'Acting',
        birthInfo: 'Born 1995 · New York, USA',
        bio:
            'Actor celebrated for leading roles in Dune, Wonka, and Call Me by Your Name.',
        filmography: [
          PersonWork(
            mediaId: 'dune-2',
            title: 'Dune: Part Two',
            roleLabel: 'as Paul Atreides',
            year: 2024,
            type: MediaType.movie,
            inLibrary: true,
          ),
          PersonWork(
            mediaId: 'dune-3',
            title: 'Dune: Part Three',
            roleLabel: 'as Paul Muad\'Dib',
            year: 2026,
            type: MediaType.movie,
          ),
        ],
      ),
      CastPerson(
        id: 'p-zendaya',
        name: 'Zendaya',
        role: 'Chani',
        department: 'Acting',
        birthInfo: 'Born 1996 · Oakland, USA',
        bio:
            'Emmy-winning actress starring across Dune, Euphoria, and Challengers.',
        filmography: [
          PersonWork(
            mediaId: 'dune-2',
            title: 'Dune: Part Two',
            roleLabel: 'as Chani',
            year: 2024,
            type: MediaType.movie,
            inLibrary: true,
          ),
        ],
      ),
    ];
  }

  CastPerson fetchPerson(String personId) {
    final people = fetchPeople();
    return people.firstWhere(
      (p) => p.id == personId,
      orElse: () => people.first,
    );
  }

  List<AnimeCharacterProfile> fetchCharacters() {
    final seiyuu = fetchVoiceActors().first;
    return [
      AnimeCharacterProfile(
        id: 'char-frieren',
        name: 'Frieren',
        nativeName: 'フリーレン',
        roleLabel: 'Main Character',
        favoritesCount: '18.4k Favorites',
        bio:
            'An elven mage who traveled alongside the Hero\'s Party for ten years before setting off on a quiet journey to understand humanity.',
        spoilerBio:
            'Later passes the First-Class Mage Exam despite hiding the vast scale of her true mana suppression.',
        seiyuu: [seiyuu],
        appearingIn: const [
          PersonWork(
            mediaId: 'frieren',
            title: 'Frieren: Beyond Journey\'s End',
            roleLabel: 'Main',
            year: 2024,
            type: MediaType.anime,
            inLibrary: true,
          ),
        ],
      ),
      AnimeCharacterProfile(
        id: 'char-himmel',
        name: 'Kuro',
        nativeName: 'クロ',
        roleLabel: 'Supporting',
        favoritesCount: '9.2k Favorites',
        bio: 'Skilled swordsman aiding the vanguard across northern realms.',
        seiyuu: [seiyuu],
        appearingIn: const [
          PersonWork(
            mediaId: 'eclipse-blade',
            title: 'Eclipse Blade',
            roleLabel: 'Main',
            year: 2025,
            type: MediaType.anime,
          ),
        ],
      ),
    ];
  }

  AnimeCharacterProfile fetchCharacter(String charId) {
    final chars = fetchCharacters();
    return chars.firstWhere((c) => c.id == charId, orElse: () => chars.first);
  }

  List<VoiceActorProfile> fetchVoiceActors() {
    return const [
      VoiceActorProfile(
        id: 'va-tanezaki',
        name: 'Atsumi Tanezaki',
        nativeName: '種﨑敦美',
        language: 'Japanese VA',
        roleCountLabel: '142 Roles',
        bio:
            'Renowned Japanese voice actress acclaimed for her range across Frieren, Spy x Family, and Vivy.',
        roles: [
          SeiyuuRoleEntry(
            characterId: 'char-frieren',
            characterName: 'Frieren',
            characterRole: 'Main',
            animeId: 'frieren',
            animeTitle: 'Frieren: Beyond Journey\'s End',
            year: 2024,
          ),
          SeiyuuRoleEntry(
            characterId: 'char-himmel',
            characterName: 'Kuro',
            characterRole: 'Main',
            animeId: 'eclipse-blade',
            animeTitle: 'Eclipse Blade',
            year: 2025,
          ),
        ],
      ),
    ];
  }

  VoiceActorProfile fetchVoiceActor(String vaId) {
    final list = fetchVoiceActors();
    return list.firstWhere((v) => v.id == vaId, orElse: () => list.first);
  }

  List<LibraryEntry> fetchInitialLibrary() {
    final catalog = fetchCatalog();
    return [
      LibraryEntry(
        mediaId: catalog[0].id,
        item: catalog[0],
        status: LibraryStatus.watching,
        score: 9,
        progressLabel: '42m left',
        progressFraction: 0.74,
      ),
      LibraryEntry(
        mediaId: catalog[4].id,
        item: catalog[4],
        status: LibraryStatus.watching,
        score: 9,
        progressLabel: 'S2 E4',
        progressFraction: 0.66,
        episodesWatched: 4,
        totalEpisodes: 10,
      ),
      LibraryEntry(
        mediaId: catalog[5].id,
        item: catalog[5],
        status: LibraryStatus.watching,
        score: 10,
        progressLabel: 'Ep 14/28',
        progressFraction: 0.50,
        episodesWatched: 14,
        totalEpisodes: 28,
      ),
      LibraryEntry(
        mediaId: catalog[1].id,
        item: catalog[1],
        status: LibraryStatus.planning,
        progressLabel: 'Dec 18',
      ),
      LibraryEntry(
        mediaId: catalog[2].id,
        item: catalog[2],
        status: LibraryStatus.completed,
        score: 8,
        progressLabel: 'Watched',
        progressFraction: 1.0,
      ),
    ];
  }

  List<WatchHistoryEntry> fetchInitialHistory() {
    return const [
      WatchHistoryEntry(
        id: 'h1',
        mediaId: 'severance',
        title: 'Severance',
        type: MediaType.series,
        episodeLabel: 'S2 · E4',
        stoppedLabel: 'Stopped at 18:40 / 48:00',
        dayGroup: 'Today',
        progressFraction: 0.66,
        accentColors: [Color(0xFF1E2B2A), Color(0xFF101414)],
      ),
      WatchHistoryEntry(
        id: 'h2',
        mediaId: 'frieren',
        title: 'Frieren: Beyond Journey\'s End',
        type: MediaType.anime,
        episodeLabel: 'Ep 14',
        stoppedLabel: 'Stopped at 10:15 / 24:00',
        dayGroup: 'Today',
        progressFraction: 0.42,
        accentColors: [Color(0xFF2B2D3D), Color(0xFF12131A)],
      ),
      WatchHistoryEntry(
        id: 'h3',
        mediaId: 'dune-2',
        title: 'Dune: Part Two',
        type: MediaType.movie,
        episodeLabel: 'Movie',
        stoppedLabel: 'Stopped at 1:58:00 / 2:46:00',
        dayGroup: 'Yesterday',
        progressFraction: 0.74,
        accentColors: [Color(0xFF3E2918), Color(0xFF141114)],
      ),
    ];
  }

  List<DownloadTask> fetchInitialDownloads() {
    return const [
      DownloadTask(
        id: 'dl-1',
        mediaId: 'severance',
        title: 'Severance · S2 E05',
        subtitle: '1080p HEVC',
        status: DownloadStatus.downloading,
        progress: 0.64,
        speedLabel: '14.2 MB/s · 420 / 650 MB',
        sizeLabel: '650 MB',
        accentColors: [Color(0xFF1E2B2A), Color(0xFF101414)],
      ),
      DownloadTask(
        id: 'dl-2',
        mediaId: 'frieren',
        title: 'Frieren: Beyond Journey\'s End',
        subtitle: '6 Episodes · 2.4 GB',
        status: DownloadStatus.completed,
        progress: 1.0,
        speedLabel: 'Ready Offline',
        sizeLabel: '2.4 GB',
        accentColors: [Color(0xFF2B2D3D), Color(0xFF12131A)],
        isGroupedSeries: true,
        episodeCount: 6,
      ),
      DownloadTask(
        id: 'dl-3',
        mediaId: 'dune-2',
        title: 'Dune: Part Two',
        subtitle: '1.8 GB · 4K HEVC',
        status: DownloadStatus.completed,
        progress: 1.0,
        speedLabel: 'Ready Offline',
        sizeLabel: '1.8 GB',
        accentColors: [Color(0xFF3E2918), Color(0xFF141114)],
      ),
      DownloadTask(
        id: 'dl-4',
        mediaId: 'neon-rain',
        title: 'Neon Rain · 4K',
        subtitle: 'Paused by user',
        status: DownloadStatus.paused,
        progress: 0.31,
        speedLabel: 'Paused',
        sizeLabel: '1.2 GB',
        accentColors: [Color(0xFF202B38), Color(0xFF101319)],
      ),
    ];
  }

  List<SourcePluginConfig> fetchInitialSources() {
    return const [
      SourcePluginConfig(
        id: 'src-json',
        name: 'HTTP JSON Backend',
        url: 'https://demo.prisva.invalid/manifest.json',
        kind: SourceKind.json,
        isEnabled: true,
        isOnline: true,
        latencyMs: 38,
      ),
      SourcePluginConfig(
        id: 'src-js',
        name: 'Prisva JS Extension (.js)',
        url: 'https://demo.prisva.invalid/anime-addon.js',
        kind: SourceKind.js,
        isEnabled: true,
        isOnline: true,
        latencyMs: 42,
      ),
      SourcePluginConfig(
        id: 'src-m3u',
        name: 'Public Domain M3U8',
        url: 'https://demo.prisva.invalid/open-movies.m3u8',
        kind: SourceKind.m3u,
        isEnabled: false,
        isOnline: false,
        latencyMs: 0,
      ),
    ];
  }
}

final mockCatalogRepositoryProvider = Provider<MockCatalogRepository>((ref) {
  return MockCatalogRepository();
});
