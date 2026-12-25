import 'dart:ui' show Color;

import 'package:meta/meta.dart' show immutable;

import 'package:prisva_app/domain/entities/media_item.dart';

enum LibraryStatus { watching, planning, completed, onHold, dropped }

enum SourceKind { json, js, m3u }

enum SourcePriorityMode { autoBestQuality, strictUserOrder }

enum SourceHealthStatus { healthy, degradedCooldown }

enum DownloadStatus { queued, downloading, paused, completed, failed }

enum PlayerMode { movie, series, anime, local }

@immutable
class CastPerson {
  const CastPerson({
    required this.id,
    required this.name,
    required this.role,
    this.department = 'Acting',
    this.imageUrl,
    this.birthInfo = '',
    this.bio = '',
    this.filmography = const [],
  });

  final String id;
  final String name;
  final String role;
  final String department;
  final String? imageUrl;
  final String birthInfo;
  final String bio;
  final List<PersonWork> filmography;
}

@immutable
class PersonWork {
  const PersonWork({
    required this.mediaId,
    required this.title,
    required this.roleLabel,
    required this.year,
    required this.type,
    this.posterUrl,
    this.accentColors = const [Color(0xFF28242C), Color(0xFF121216)],
    this.inLibrary = false,
  });

  final String mediaId;
  final String title;
  final String roleLabel;
  final int year;
  final MediaType type;
  final String? posterUrl;
  final List<Color> accentColors;
  final bool inLibrary;
}

@immutable
class EpisodeItem {
  const EpisodeItem({
    required this.id,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.title,
    required this.summary,
    required this.runtimeMinutes,
    this.airDate,
    this.progress = 0.0,
    this.isWatched = false,
    this.isFiller = false,
    this.stillUrl,
  });

  final String id;
  final int seasonNumber;
  final int episodeNumber;
  final String title;
  final String summary;
  final int runtimeMinutes;
  final DateTime? airDate;
  final double progress;
  final bool isWatched;
  final bool isFiller;
  final String? stillUrl;

  bool isReleased([DateTime? now]) {
    if (airDate == null) return true;
    final today = DateTime(
      (now ?? DateTime.now()).year,
      (now ?? DateTime.now()).month,
      (now ?? DateTime.now()).day,
    );
    final airOnly = DateTime(airDate!.year, airDate!.month, airDate!.day);
    return !airOnly.isAfter(today);
  }

  String formattedAirBadge() {
    if (airDate == null) return 'TBA';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return 'Airs ${months[airDate!.month - 1]} ${airDate!.day}';
  }

  EpisodeItem copyWith({double? progress, bool? isWatched}) {
    return EpisodeItem(
      id: id,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
      title: title,
      summary: summary,
      runtimeMinutes: runtimeMinutes,
      airDate: airDate,
      progress: progress ?? this.progress,
      isWatched: isWatched ?? this.isWatched,
      isFiller: isFiller,
      stillUrl: stillUrl,
    );
  }
}

@immutable
class WatchOrderNode {
  const WatchOrderNode({
    required this.mediaId,
    required this.relationType,
    required this.title,
    required this.year,
    required this.type,
    this.posterUrl,
    this.formatLabel,
    this.episodeCount,
    this.isCurrent = false,
  });

  final String mediaId;
  final String relationType;
  final String title;
  final int year;
  final MediaType type;
  final String? posterUrl;
  final String? formatLabel;
  final int? episodeCount;
  final bool isCurrent;
}

@immutable
class SeiyuuRoleEntry {
  const SeiyuuRoleEntry({
    required this.characterId,
    required this.characterName,
    required this.characterRole,
    required this.animeId,
    required this.animeTitle,
    required this.year,
    this.characterImageUrl,
    this.animePosterUrl,
  });

  final String characterId;
  final String characterName;
  final String characterRole;
  final String animeId;
  final String animeTitle;
  final int year;
  final String? characterImageUrl;
  final String? animePosterUrl;
}

@immutable
class AnimeCharacterProfile {
  const AnimeCharacterProfile({
    required this.id,
    required this.name,
    required this.nativeName,
    required this.roleLabel,
    required this.favoritesCount,
    required this.bio,
    this.spoilerBio = '',
    this.imageUrl,
    this.seiyuu = const [],
    this.appearingIn = const [],
  });

  final String id;
  final String name;
  final String nativeName;
  final String roleLabel;
  final String favoritesCount;
  final String bio;
  final String spoilerBio;
  final String? imageUrl;
  final List<VoiceActorProfile> seiyuu;
  final List<PersonWork> appearingIn;
}

@immutable
class VoiceActorProfile {
  const VoiceActorProfile({
    required this.id,
    required this.name,
    required this.nativeName,
    required this.language,
    required this.roleCountLabel,
    required this.bio,
    this.imageUrl,
    this.roles = const [],
  });

  final String id;
  final String name;
  final String nativeName;
  final String language;
  final String roleCountLabel;
  final String bio;
  final String? imageUrl;
  final List<SeiyuuRoleEntry> roles;
}

@immutable
class StreamCandidate {
  const StreamCandidate({
    required this.id,
    required this.sourceName,
    required this.label,
    required this.url,
    required this.quality,
    required this.format,
    required this.latencyMs,
    this.isOnline = true,
    this.headers = const {},
    this.subtitles = const [],
    this.canDownload = true,
    this.isMagnet = false,
    this.sizeBytes,
    this.audioLanguages = const [],
    this.seeders,
    this.providerName,
    this.purpose,
    this.priorityScore = 0,
    this.sourceIndex = 0,
    this.allowLocalNetwork = false,
  });

  final String id;
  final String sourceName;
  final String label;
  final String url;
  final String quality;
  final String format;
  final int latencyMs;
  final bool isOnline;
  final Map<String, String> headers;
  final List<SubtitleOption> subtitles;
  final bool canDownload;
  final bool isMagnet;
  final int? sizeBytes;
  final List<String> audioLanguages;
  final int? seeders;
  final String? providerName;
  final String? purpose;
  final int priorityScore;
  final int sourceIndex;
  final bool allowLocalNetwork;

  bool get isEmbed => format.toLowerCase() == 'embed';

  bool get isDownloadable => canDownload && !isEmbed && !isMagnet;

  String get effectivePurpose =>
      purpose ??
      (isMagnet ? 'torrent' : (isDownloadable ? 'download' : 'stream'));

  StreamCandidate copyWith({
    int? priorityScore,
    int? sourceIndex,
    bool? isOnline,
    bool? canDownload,
    bool? allowLocalNetwork,
  }) {
    return StreamCandidate(
      id: id,
      sourceName: sourceName,
      label: label,
      url: url,
      quality: quality,
      format: format,
      latencyMs: latencyMs,
      isOnline: isOnline ?? this.isOnline,
      headers: headers,
      subtitles: subtitles,
      canDownload: canDownload ?? this.canDownload,
      isMagnet: isMagnet,
      sizeBytes: sizeBytes,
      audioLanguages: audioLanguages,
      seeders: seeders,
      providerName: providerName,
      purpose: purpose,
      priorityScore: priorityScore ?? this.priorityScore,
      sourceIndex: sourceIndex ?? this.sourceIndex,
      allowLocalNetwork: allowLocalNetwork ?? this.allowLocalNetwork,
    );
  }
}

@immutable
class SourceSubItem {
  const SourceSubItem({
    required this.id,
    required this.name,
    this.format = '',
    this.formats = const [],
    this.types = const ['movie', 'series', 'anime'],
  });

  factory SourceSubItem.fromJson(Map<String, dynamic> json) {
    return SourceSubItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      format: (json['format'] ?? '').toString(),
      formats: (json['formats'] is List)
          ? (json['formats'] as List).map((e) => e.toString()).toList()
          : const [],
      types: (json['types'] is List)
          ? (json['types'] as List)
                .map((e) => e.toString().toLowerCase())
                .toList()
          : const ['movie', 'series', 'anime'],
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (format.isNotEmpty) 'format': format,
    if (formats.isNotEmpty) 'formats': formats,
    'types': types,
  };

  final String id;
  final String name;
  final String format;
  final List<String> formats;
  final List<String> types;
}

@immutable
class TorrentProviderDef {
  const TorrentProviderDef({
    required this.id,
    required this.name,
    this.defaultEnabled = true,
  });

  factory TorrentProviderDef.fromJson(Map<String, dynamic> json) {
    return TorrentProviderDef(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      defaultEnabled: json['defaultEnabled'] is bool
          ? json['defaultEnabled'] as bool
          : true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'defaultEnabled': defaultEnabled,
  };

  final String id;
  final String name;
  final bool defaultEnabled;
}

@immutable
class TorrentIndexerCatalog {
  const TorrentIndexerCatalog({
    required this.id,
    required this.name,
    this.format = 'magnet',
    this.types = const ['movie', 'series', 'anime'],
    this.providersByType = const {},
  });

  factory TorrentIndexerCatalog.fromJson(Map<String, dynamic> json) {
    final rawMap = json['providersByType'];
    final parsedProviders = <String, List<TorrentProviderDef>>{};
    if (rawMap is Map) {
      for (final entry in rawMap.entries) {
        final key = entry.key.toString().toLowerCase();
        if (entry.value is List) {
          parsedProviders[key] = (entry.value as List)
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (p) =>
                    TorrentProviderDef.fromJson(Map<String, dynamic>.from(p)),
              )
              .where((p) => p.id.isNotEmpty)
              .toList();
        }
      }
    }
    return TorrentIndexerCatalog(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      format: (json['format'] ?? 'magnet').toString(),
      types: (json['types'] is List)
          ? (json['types'] as List)
                .map((e) => e.toString().toLowerCase())
                .toList()
          : const ['movie', 'series', 'anime'],
      providersByType: parsedProviders,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'format': format,
    'types': types,
    'providersByType': {
      for (final entry in providersByType.entries)
        entry.key: entry.value.map((p) => p.toJson()).toList(),
    },
  };

  final String id;
  final String name;
  final String format;
  final List<String> types;
  final Map<String, List<TorrentProviderDef>> providersByType;
}

@immutable
class SourceManifestCatalog {
  const SourceManifestCatalog({
    this.streaming = const [],
    this.directDownload = const [],
    this.torrent = const [],
  });

  factory SourceManifestCatalog.fromJson(Map<String, dynamic> json) {
    List<SourceSubItem> parseSubList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map((e) => SourceSubItem.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.id.isNotEmpty)
          .toList();
    }

    final rawTorrents = json['torrent'];
    final parsedTorrents = rawTorrents is List
        ? rawTorrents
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (e) => TorrentIndexerCatalog.fromJson(
                  Map<String, dynamic>.from(e),
                ),
              )
              .where((e) => e.id.isNotEmpty)
              .toList()
        : const <TorrentIndexerCatalog>[];

    return SourceManifestCatalog(
      streaming: parseSubList(json['streaming']),
      directDownload: parseSubList(json['directDownload']),
      torrent: parsedTorrents,
    );
  }

  Map<String, dynamic> toJson() => {
    'streaming': streaming.map((s) => s.toJson()).toList(),
    'directDownload': directDownload.map((s) => s.toJson()).toList(),
    'torrent': torrent.map((t) => t.toJson()).toList(),
  };

  bool get isEmpty =>
      streaming.isEmpty && directDownload.isEmpty && torrent.isEmpty;

  final List<SourceSubItem> streaming;
  final List<SourceSubItem> directDownload;
  final List<TorrentIndexerCatalog> torrent;
}

@immutable
class SourcePingResult {
  const SourcePingResult({
    required this.isOnline,
    required this.latencyMs,
    this.statusCode,
    this.discoveredName,
    this.supportedTypes = const ['movie', 'series', 'anime'],
    this.discoveredCatalog,
  });

  final bool isOnline;
  final int latencyMs;
  final int? statusCode;
  final String? discoveredName;
  final List<String> supportedTypes;
  final SourceManifestCatalog? discoveredCatalog;

  bool get requiresAuth => statusCode == 401 || statusCode == 403;
}

@immutable
class SubtitleOption {
  const SubtitleOption({
    required this.id,
    required this.label,
    required this.languageCode,
    this.url,
  });

  final String id;
  final String label;
  final String languageCode;
  final String? url;
}

@immutable
class PlayerChapter {
  const PlayerChapter({required this.title, required this.timestamp});

  final String title;
  final Duration timestamp;

  String formattedTime() {
    final hours = timestamp.inHours;
    final mins = timestamp.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = timestamp.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mins:$secs' : '$mins:$secs';
  }
}

@immutable
class DialogueLine {
  const DialogueLine({required this.timestamp, required this.text});

  final Duration timestamp;
  final String text;

  String formattedTime() {
    final mins = timestamp.inMinutes.toString().padLeft(2, '0');
    final secs = timestamp.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }
}

@immutable
class CollectionDetail {
  const CollectionDetail({
    required this.id,
    required this.name,
    required this.overview,
    this.posterUrl,
    this.backdropUrl,
    this.parts = const [],
  });

  final int id;
  final String name;
  final String overview;
  final String? posterUrl;
  final String? backdropUrl;
  final List<MediaItem> parts;
}

@immutable
class MediaDetailBundle {
  const MediaDetailBundle({
    required this.item,
    this.collectionId,
    this.collectionTitle,
    this.collectionSubtitle,
    this.collectionPosterUrl,
    this.techSummary = '4K HDR · HEVC 10-bit · Source: Prisva Mesh',
    this.cast = const [],
    this.episodes = const [],
    this.seasons = const [1],
    this.watchOrder = const [],
    this.characters = const [],
    this.recommendations = const [],
    this.streams = const [],
    this.chapters = const [],
    this.dialogueLines = const [],
    this.ostList = const [],
    this.trailerYouTubeId,
    this.trailerTitle,
    this.metadataUnavailable = false,
  });

  final MediaItem item;
  final int? collectionId;
  final String? collectionTitle;
  final String? collectionSubtitle;
  final String? collectionPosterUrl;
  final String techSummary;
  final List<CastPerson> cast;
  final List<EpisodeItem> episodes;
  final List<int> seasons;
  final List<WatchOrderNode> watchOrder;
  final List<AnimeCharacterProfile> characters;
  final List<MediaItem> recommendations;
  final List<StreamCandidate> streams;
  final List<PlayerChapter> chapters;
  final List<DialogueLine> dialogueLines;
  final List<String> ostList;
  final String? trailerYouTubeId;
  final String? trailerTitle;
  final bool metadataUnavailable;

  MediaDetailBundle copyWith({
    List<StreamCandidate>? streams,
    String? techSummary,
    bool? metadataUnavailable,
  }) {
    return MediaDetailBundle(
      item: item,
      collectionId: collectionId,
      collectionTitle: collectionTitle,
      collectionSubtitle: collectionSubtitle,
      collectionPosterUrl: collectionPosterUrl,
      techSummary: techSummary ?? this.techSummary,
      cast: cast,
      episodes: episodes,
      seasons: seasons,
      watchOrder: watchOrder,
      characters: characters,
      recommendations: recommendations,
      streams: streams ?? this.streams,
      chapters: chapters,
      dialogueLines: dialogueLines,
      ostList: ostList,
      trailerYouTubeId: trailerYouTubeId,
      trailerTitle: trailerTitle,
      metadataUnavailable: metadataUnavailable ?? this.metadataUnavailable,
    );
  }
}

@immutable
class LibraryEntry {
  const LibraryEntry({
    required this.mediaId,
    required this.item,
    required this.status,
    this.score = 0,
    this.progressLabel = '0%',
    this.progressFraction = 0.0,
    this.episodesWatched = 0,
    this.totalEpisodes = 1,
    this.updatedAtMs = 0,
  });

  final String mediaId;
  final MediaItem item;
  final LibraryStatus status;
  final int score;
  final String progressLabel;
  final double progressFraction;
  final int episodesWatched;
  final int totalEpisodes;
  final int updatedAtMs;

  LibraryEntry copyWith({
    LibraryStatus? status,
    int? score,
    String? progressLabel,
    double? progressFraction,
    int? episodesWatched,
    int? updatedAtMs,
  }) {
    return LibraryEntry(
      mediaId: mediaId,
      item: item,
      status: status ?? this.status,
      score: score ?? this.score,
      progressLabel: progressLabel ?? this.progressLabel,
      progressFraction: progressFraction ?? this.progressFraction,
      episodesWatched: episodesWatched ?? this.episodesWatched,
      totalEpisodes: totalEpisodes,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }
}

@immutable
class WatchHistoryEntry {
  const WatchHistoryEntry({
    required this.id,
    required this.mediaId,
    required this.title,
    required this.type,
    required this.episodeLabel,
    required this.stoppedLabel,
    required this.dayGroup,
    required this.progressFraction,
    required this.accentColors,
    this.posterUrl,
    this.updatedAtMs = 0,
    this.positionMs = 0,
    this.durationMs = 0,
  });

  final String id;
  final String mediaId;
  final String title;
  final MediaType type;
  final String episodeLabel;
  final String stoppedLabel;
  final String dayGroup;
  final double progressFraction;
  final List<Color> accentColors;
  final String? posterUrl;
  final int updatedAtMs;
  final int positionMs;
  final int durationMs;
}

@immutable
class DownloadTask {
  const DownloadTask({
    required this.id,
    required this.mediaId,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.progress,
    required this.speedLabel,
    required this.sizeLabel,
    required this.accentColors,
    this.isGroupedSeries = false,
    this.episodeCount = 1,
    this.posterUrl,
    this.streamUrl,
    this.format = 'mp4',
    this.filename,
    this.localFilePath,
    this.directoryRelative,
    this.year,
    this.category,
  });

  final String id;
  final String mediaId;
  final String title;
  final String subtitle;
  final DownloadStatus status;
  final double progress;
  final String speedLabel;
  final String sizeLabel;
  final List<Color> accentColors;
  final bool isGroupedSeries;
  final int episodeCount;
  final String? posterUrl;
  final String? streamUrl;
  final String format;
  final String? filename;
  final String? localFilePath;
  final String? directoryRelative;
  final int? year;
  final String? category;

  DownloadTask copyWith({
    DownloadStatus? status,
    double? progress,
    String? speedLabel,
    String? sizeLabel,
    String? filename,
    String? localFilePath,
    String? directoryRelative,
  }) {
    return DownloadTask(
      id: id,
      mediaId: mediaId,
      title: title,
      subtitle: subtitle,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      speedLabel: speedLabel ?? this.speedLabel,
      sizeLabel: sizeLabel ?? this.sizeLabel,
      accentColors: accentColors,
      isGroupedSeries: isGroupedSeries,
      episodeCount: episodeCount,
      posterUrl: posterUrl,
      streamUrl: streamUrl,
      format: format,
      filename: filename ?? this.filename,
      localFilePath: localFilePath ?? this.localFilePath,
      directoryRelative: directoryRelative ?? this.directoryRelative,
      year: year,
      category: category,
    );
  }
}

@immutable
class SourcePluginConfig {
  const SourcePluginConfig({
    required this.id,
    required this.name,
    required this.url,
    required this.kind,
    this.isEnabled = true,
    this.isOnline = true,
    this.latencyMs = 42,
    this.types = const ['movie', 'series', 'anime'],
    this.enabledTypes = const ['movie', 'series', 'anime'],
    this.enableStreaming = true,
    this.enableDirectDownload = true,
    this.enableTorrents = true,
    this.disabledSubSources = const [],
    this.disabledProviders = const [],
    this.discoveredCatalog,
    this.allowLocalNetwork = false,
    this.updatedAtMs = 0,
  });

  final String id;
  final String name;
  final String url;
  final SourceKind kind;
  final bool isEnabled;
  final bool isOnline;
  final int latencyMs;
  final List<String> types;
  final List<String> enabledTypes;
  final bool enableStreaming;
  final bool enableDirectDownload;
  final bool enableTorrents;
  final List<String> disabledSubSources;
  final List<String> disabledProviders;
  final SourceManifestCatalog? discoveredCatalog;
  final bool allowLocalNetwork;
  final int updatedAtMs;

  bool supportsTypeEnabled(String mediaType) =>
      enabledTypes.contains(mediaType.toLowerCase());

  SourcePluginConfig copyWith({
    String? name,
    bool? isEnabled,
    bool? isOnline,
    int? latencyMs,
    List<String>? types,
    List<String>? enabledTypes,
    bool? enableStreaming,
    bool? enableDirectDownload,
    bool? enableTorrents,
    List<String>? disabledSubSources,
    List<String>? disabledProviders,
    SourceManifestCatalog? discoveredCatalog,
    int? updatedAtMs,
  }) {
    return SourcePluginConfig(
      id: id,
      name: name ?? this.name,
      url: url,
      kind: kind,
      isEnabled: isEnabled ?? this.isEnabled,
      isOnline: isOnline ?? this.isOnline,
      latencyMs: latencyMs ?? this.latencyMs,
      types: types ?? this.types,
      enabledTypes: enabledTypes ?? this.enabledTypes,
      enableStreaming: enableStreaming ?? this.enableStreaming,
      enableDirectDownload: enableDirectDownload ?? this.enableDirectDownload,
      enableTorrents: enableTorrents ?? this.enableTorrents,
      disabledSubSources: disabledSubSources ?? this.disabledSubSources,
      disabledProviders: disabledProviders ?? this.disabledProviders,
      discoveredCatalog: discoveredCatalog ?? this.discoveredCatalog,
      allowLocalNetwork: allowLocalNetwork,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }
}

@immutable
class UserAccountSession {
  const UserAccountSession({
    this.isSignedIn = false,
    this.displayName = 'Guest Cinema',
    this.email = '',
    this.anilistHandle,
    this.lastSyncedLabel = 'Local Only',
    this.syncWatchlist = true,
    this.syncHistory = true,
    this.syncSources = true,
  });

  final bool isSignedIn;
  final String displayName;
  final String email;
  final String? anilistHandle;
  final String lastSyncedLabel;
  final bool syncWatchlist;
  final bool syncHistory;
  final bool syncSources;

  UserAccountSession copyWith({
    bool? isSignedIn,
    String? displayName,
    String? email,
    String? anilistHandle,
    String? lastSyncedLabel,
    bool? syncWatchlist,
    bool? syncHistory,
    bool? syncSources,
  }) {
    return UserAccountSession(
      isSignedIn: isSignedIn ?? this.isSignedIn,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      anilistHandle: anilistHandle ?? this.anilistHandle,
      lastSyncedLabel: lastSyncedLabel ?? this.lastSyncedLabel,
      syncWatchlist: syncWatchlist ?? this.syncWatchlist,
      syncHistory: syncHistory ?? this.syncHistory,
      syncSources: syncSources ?? this.syncSources,
    );
  }
}
