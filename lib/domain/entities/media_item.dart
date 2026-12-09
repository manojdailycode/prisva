import 'dart:ui' show Color;

import 'package:meta/meta.dart' show immutable;

enum MediaType { all, movie, series, anime, local }

@immutable
class MediaItem {
  static const List<Color> defaultArtworkColors = [
    Color(0xFF282B36),
    Color(0xFF101218),
  ];

  const MediaItem({
    required this.id,
    required this.title,
    required this.type,
    required this.year,
    required this.rating,
    required this.genres,
    required this.qualityBadge,
    required this.accentColors,
    this.durationLabel,
    this.releaseDate,
    this.nextEpisodeDate,
    this.nextEpisodeLabel,
    this.synopsis = '',
    this.isInWatchlist = false,
    this.isReminded = false,
    this.posterUrl,
    this.backdropUrl,
    this.tmdbId,
    this.imdbId,
    this.anilistId,
    this.studioOrNetwork,
    this.ageRating,
    this.trailerKey,
    this.sourceLabel,
    this.airingCountdownLabel,
    this.originalLanguage,
    this.popularity,
    this.voteCount,
    this.formatLabel,
  });

  final String id;
  final String title;
  final MediaType type;
  final int year;
  final double rating;
  final List<String> genres;
  final String qualityBadge;
  final List<Color> accentColors;
  final String? durationLabel;
  final DateTime? releaseDate;
  final DateTime? nextEpisodeDate;
  final String? nextEpisodeLabel;
  final String synopsis;
  final bool isInWatchlist;
  final bool isReminded;
  final String? posterUrl;
  final String? backdropUrl;
  final int? tmdbId;
  final String? imdbId;
  final int? anilistId;
  final String? studioOrNetwork;
  final String? ageRating;
  final String? trailerKey;
  final String? sourceLabel;
  final String? airingCountdownLabel;
  final String? originalLanguage;
  final double? popularity;
  final int? voteCount;
  final String? formatLabel;

  /// Checks strictly against [now] whether the title is already released.
  bool isReleased([DateTime? now]) {
    final today = _dateOnly(now ?? DateTime.now());
    if (releaseDate == null) return true;
    return !_dateOnly(releaseDate!).isAfter(today);
  }

  /// True only when a verified future [releaseDate] exists.
  bool isUpcoming([DateTime? now]) {
    if (releaseDate == null) return false;
    final today = _dateOnly(now ?? DateTime.now());
    return _dateOnly(releaseDate!).isAfter(today);
  }

  int daysUntilRelease([DateTime? now]) {
    if (releaseDate == null) return 0;
    final today = _dateOnly(now ?? DateTime.now());
    return _dateOnly(releaseDate!).difference(today).inDays;
  }

  String formattedReleaseBadge() {
    if (releaseDate == null) return 'TBA';
    const months = [
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    return '${months[releaseDate!.month - 1]} ${releaseDate!.day}';
  }

  MediaItem copyWith({
    bool? isInWatchlist,
    bool? isReminded,
    String? imdbId,
    String? originalLanguage,
    double? popularity,
    int? voteCount,
    String? formatLabel,
  }) {
    return MediaItem(
      id: id,
      title: title,
      type: type,
      year: year,
      rating: rating,
      genres: genres,
      qualityBadge: qualityBadge,
      accentColors: accentColors,
      durationLabel: durationLabel,
      releaseDate: releaseDate,
      nextEpisodeDate: nextEpisodeDate,
      nextEpisodeLabel: nextEpisodeLabel,
      synopsis: synopsis,
      isInWatchlist: isInWatchlist ?? this.isInWatchlist,
      isReminded: isReminded ?? this.isReminded,
      posterUrl: posterUrl,
      backdropUrl: backdropUrl,
      tmdbId: tmdbId,
      imdbId: imdbId ?? this.imdbId,
      anilistId: anilistId,
      studioOrNetwork: studioOrNetwork,
      ageRating: ageRating,
      trailerKey: trailerKey,
      sourceLabel: sourceLabel,
      airingCountdownLabel: airingCountdownLabel,
      originalLanguage: originalLanguage ?? this.originalLanguage,
      popularity: popularity ?? this.popularity,
      voteCount: voteCount ?? this.voteCount,
      formatLabel: formatLabel ?? this.formatLabel,
    );
  }

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);
}

@immutable
class ContinueWatchingItem {
  const ContinueWatchingItem({
    required this.mediaId,
    required this.title,
    required this.type,
    required this.remainingLabel,
    required this.progress,
    required this.accentColors,
    this.imageUrl,
  });

  final String mediaId;
  final String title;
  final MediaType type;
  final String remainingLabel;
  final double progress;
  final List<Color> accentColors;
  final String? imageUrl;
}

enum NotificationCategory { releases, episodes, upcoming }

@immutable
class LocalMediaFile {
  const LocalMediaFile({
    required this.id,
    required this.fileName,
    required this.folderLabel,
    required this.codecBadge,
    required this.sizeLabel,
    required this.accentColors,
    this.cleanTitle,
    this.year,
    this.category = 'Movie',
    this.fileUri,
    this.posterUrl,
    this.backdropUrl,
    this.matchedMediaId,
  });

  final String id;
  final String fileName;
  final String folderLabel;
  final String codecBadge;
  final String sizeLabel;
  final List<Color> accentColors;
  final String? cleanTitle;
  final int? year;
  final String category;
  final String? fileUri;
  final String? posterUrl;
  final String? backdropUrl;
  final String? matchedMediaId;

  String get displayTitle =>
      (cleanTitle != null && cleanTitle!.trim().isNotEmpty)
      ? cleanTitle!.trim()
      : fileName;

  String get cleanFolderDisplay {
    final lower = folderLabel.toLowerCase();
    if (lower.contains('/cache/file_picker') ||
        lower.contains('\\cache\\file_picker')) {
      return 'Picked from Device Storage';
    }
    final parts = folderLabel
        .replaceAll('\\', '/')
        .split('/')
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length >= 2) {
      return parts[parts.length - 2];
    }
    return folderLabel.isEmpty ? 'Device Storage' : folderLabel;
  }

  Uri? resolvePlayableUri() {
    final candidate = (fileUri != null && fileUri!.trim().isNotEmpty)
        ? fileUri!.trim()
        : folderLabel.trim();
    if (candidate.isEmpty) return null;
    if (candidate.startsWith('content://') || candidate.startsWith('file://')) {
      return Uri.tryParse(candidate);
    }
    if (candidate.startsWith('/') ||
        RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(candidate)) {
      return Uri.file(candidate);
    }
    return null;
  }

  LocalMediaFile copyWith({
    String? fileName,
    String? folderLabel,
    String? codecBadge,
    String? sizeLabel,
    List<Color>? accentColors,
    String? cleanTitle,
    int? year,
    String? category,
    String? fileUri,
    String? posterUrl,
    String? backdropUrl,
    String? matchedMediaId,
  }) {
    return LocalMediaFile(
      id: id,
      fileName: fileName ?? this.fileName,
      folderLabel: folderLabel ?? this.folderLabel,
      codecBadge: codecBadge ?? this.codecBadge,
      sizeLabel: sizeLabel ?? this.sizeLabel,
      accentColors: accentColors ?? this.accentColors,
      cleanTitle: cleanTitle ?? this.cleanTitle,
      year: year ?? this.year,
      category: category ?? this.category,
      fileUri: fileUri ?? this.fileUri,
      posterUrl: posterUrl ?? this.posterUrl,
      backdropUrl: backdropUrl ?? this.backdropUrl,
      matchedMediaId: matchedMediaId ?? this.matchedMediaId,
    );
  }
}

@immutable
class PrisvaNotificationItem {
  const PrisvaNotificationItem({
    required this.id,
    required this.mediaId,
    required this.title,
    required this.subtitle,
    required this.timeLabel,
    required this.isUnread,
    required this.isReleasedNow,
    this.category = NotificationCategory.releases,
    this.actionLabel = 'Watch',
    this.hasTrailer = false,
    this.isReminderActive = true,
    this.posterUrl,
    this.accentColors = const [Color(0xFF202B38), Color(0xFF101319)],
    this.updatedAtMs = 0,
  });

  final String id;
  final String mediaId;
  final String title;
  final String subtitle;
  final String timeLabel;
  final bool isUnread;
  final bool isReleasedNow;
  final NotificationCategory category;
  final String actionLabel;
  final bool hasTrailer;
  final bool isReminderActive;
  final String? posterUrl;
  final List<Color> accentColors;
  final int updatedAtMs;

  PrisvaNotificationItem copyWith({
    bool? isUnread,
    bool? isReminderActive,
    String? subtitle,
    String? posterUrl,
    int? updatedAtMs,
  }) {
    return PrisvaNotificationItem(
      id: id,
      mediaId: mediaId,
      title: title,
      subtitle: subtitle ?? this.subtitle,
      timeLabel: timeLabel,
      isUnread: isUnread ?? this.isUnread,
      isReleasedNow: isReleasedNow,
      category: category,
      actionLabel: actionLabel,
      hasTrailer: hasTrailer,
      isReminderActive: isReminderActive ?? this.isReminderActive,
      posterUrl: posterUrl ?? this.posterUrl,
      accentColors: accentColors,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }
}
