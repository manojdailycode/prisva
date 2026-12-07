part of 'prisva_firebase_service.dart';

String _safeDocId(String raw) {
  final clean = raw.replaceAll('/', '_').trim();
  if (clean.isEmpty) return 'doc_${DateTime.now().millisecondsSinceEpoch}';
  return clean.length > 160 ? clean.substring(0, 160) : clean;
}

String _clampStr(String value, int maxLen) {
  if (value.length <= maxLen) return value;
  return value.substring(0, maxLen);
}

String _validMediaType(MediaType type) {
  switch (type) {
    case MediaType.movie:
      return 'movie';
    case MediaType.series:
      return 'series';
    case MediaType.anime:
      return 'anime';
    case MediaType.local:
      return 'local';
    case MediaType.all:
      return 'movie';
  }
}

Map<String, dynamic> _libraryToMap(LibraryEntry entry) {
  final item = entry.item;
  final cleanId = _clampStr(entry.mediaId, 160);
  final cleanTitle = _clampStr(
    item.title.trim().isEmpty ? cleanId : item.title.trim(),
    300,
  );
  return {
    'id': cleanId,
    'title': cleanTitle,
    'mediaType': _validMediaType(item.type),
    'posterUrl': _clampStr(item.posterUrl ?? '', 1024),
    'year': item.year.clamp(0, 3000),
    'rating': item.rating.clamp(0.0, 100.0),
    'status': entry.status.name,
    'score': entry.score.clamp(0, 100),
    'progressLabel': _clampStr(entry.progressLabel, 80),
    'progressFraction': entry.progressFraction.clamp(0.0, 1.0),
    'episodesWatched': entry.episodesWatched.clamp(0, 100000),
    'totalEpisodes': entry.totalEpisodes.clamp(0, 100000),
    if (item.tmdbId != null) 'tmdbId': item.tmdbId!.clamp(0, 100000000),
    if (item.anilistId != null)
      'anilistId': item.anilistId!.clamp(0, 100000000),
    if (item.backdropUrl != null)
      'backdropUrl': _clampStr(item.backdropUrl!, 1024),
    'qualityBadge': _clampStr(item.qualityBadge, 32),
    if (item.durationLabel != null)
      'durationLabel': _clampStr(item.durationLabel!, 64),
    if (item.studioOrNetwork != null)
      'studioOrNetwork': _clampStr(item.studioOrNetwork!, 160),
    'synopsis': _clampStr(item.synopsis, 4000),
    if (item.releaseDate != null)
      'releaseDate': _clampStr(item.releaseDate!.toIso8601String(), 64),
    'genres': item.genres.take(16).map((g) => _clampStr(g, 64)).toList(),
    'updatedAt': FieldValue.serverTimestamp(),
  };
}

LibraryEntry? _libraryFromDoc(Map<String, dynamic> data) {
  final mediaId = (data['id'] ?? '').toString();
  if (mediaId.isEmpty) return null;
  final statusName = (data['status'] ?? 'planning').toString();
  final status = LibraryStatus.values.firstWhere(
    (s) => s.name == statusName,
    orElse: () => LibraryStatus.planning,
  );
  final type = MediaType.values.firstWhere(
    (t) => t.name == (data['mediaType'] ?? 'movie').toString(),
    orElse: () => MediaType.movie,
  );
  final rawPoster = (data['posterUrl'] ?? '').toString();
  final rawYear = data['year'];
  final year = rawYear is int
      ? rawYear
      : (int.tryParse(rawYear?.toString() ?? '') ?? 2025);
  return LibraryEntry(
    mediaId: mediaId,
    item: MediaItem(
      id: mediaId,
      title: (data['title'] ?? mediaId).toString(),
      type: type,
      year: year,
      rating: (data['rating'] as num?)?.toDouble() ?? 0.0,
      genres: (data['genres'] as List? ?? const ['Saved'])
          .map((g) => g.toString())
          .toList(),
      qualityBadge: (data['qualityBadge'] ?? 'HD').toString(),
      durationLabel: data['durationLabel'] as String?,
      releaseDate: DateTime.tryParse(data['releaseDate']?.toString() ?? ''),
      posterUrl: rawPoster.isEmpty ? null : rawPoster,
      backdropUrl: data['backdropUrl'] as String?,
      tmdbId: (data['tmdbId'] as num?)?.toInt(),
      anilistId: (data['anilistId'] as num?)?.toInt(),
      studioOrNetwork: data['studioOrNetwork'] as String?,
      synopsis: (data['synopsis'] ?? '').toString(),
      accentColors: const [Color(0xFF282B36), Color(0xFF101218)],
    ),
    status: status,
    score: (data['score'] as num?)?.toInt() ?? 0,
    progressLabel: (data['progressLabel'] ?? 'Saved').toString(),
    progressFraction: (data['progressFraction'] as num?)?.toDouble() ?? 0.0,
    episodesWatched: (data['episodesWatched'] as num?)?.toInt() ?? 0,
    totalEpisodes: (data['totalEpisodes'] as num?)?.toInt() ?? 24,
    updatedAtMs: _extractUpdatedAtMs(data['updatedAt']),
  );
}

Map<String, dynamic> _historyToMap(
  WatchHistoryEntry h, {
  int positionMs = 0,
  int durationMs = 0,
}) {
  final cleanId = _clampStr(h.id.isEmpty ? 'hist-${h.mediaId}' : h.id, 160);
  return {
    'id': cleanId,
    'mediaId': _clampStr(h.mediaId, 160),
    'title': _clampStr(h.title.isEmpty ? h.mediaId : h.title, 300),
    'mediaType': _validMediaType(h.type),
    'posterUrl': _clampStr(h.posterUrl ?? '', 1024),
    'positionMs': positionMs < 0 ? 0 : positionMs,
    'durationMs': durationMs < 0 ? 0 : durationMs,
    'episodeLabel': _clampStr(h.episodeLabel, 120),
    'stoppedLabel': _clampStr(h.stoppedLabel, 120),
    'dayGroup': _clampStr(h.dayGroup, 32),
    'progressFraction': h.progressFraction.clamp(0.0, 1.0),
    'updatedAt': FieldValue.serverTimestamp(),
  };
}

WatchHistoryEntry? _historyFromDoc(Map<String, dynamic> data) {
  final mediaId = (data['mediaId'] ?? data['id'] ?? '').toString();
  if (mediaId.isEmpty) return null;
  final rawPoster = (data['posterUrl'] ?? '').toString();
  return WatchHistoryEntry(
    id: (data['id'] ?? 'hist-$mediaId').toString(),
    mediaId: mediaId,
    title: (data['title'] ?? '').toString(),
    type: MediaType.values.firstWhere(
      (t) => t.name == (data['mediaType'] ?? 'movie').toString(),
      orElse: () => MediaType.movie,
    ),
    episodeLabel: (data['episodeLabel'] ?? 'Played').toString(),
    stoppedLabel: (data['stoppedLabel'] ?? '').toString(),
    dayGroup: (data['dayGroup'] ?? 'Today').toString(),
    progressFraction: (data['progressFraction'] as num?)?.toDouble() ?? 0.1,
    accentColors: const [Color(0xFF282B36), Color(0xFF101218)],
    posterUrl: rawPoster.isEmpty ? null : rawPoster,
    updatedAtMs: _extractUpdatedAtMs(data['updatedAt']),
  );
}

Map<String, dynamic> _sourceToMap(SourcePluginConfig s) {
  return {
    'id': _clampStr(s.id, 160),
    'name': _clampStr(s.name.isEmpty ? s.id : s.name, 160),
    'baseUrl': _clampStr(s.url, 1024),
    'enabled': s.isEnabled,
    'category': _clampStr(s.kind.name, 64),
    'allowLocalNetwork': s.allowLocalNetwork,
    'updatedAt': FieldValue.serverTimestamp(),
  };
}

SourcePluginConfig? _sourceFromDoc(Map<String, dynamic> data) {
  final id = (data['id'] ?? '').toString();
  final url = (data['baseUrl'] ?? '').toString();
  if (id.isEmpty || url.isEmpty) return null;
  final kindName = (data['category'] ?? 'json').toString();
  return SourcePluginConfig(
    id: id,
    name: (data['name'] ?? id).toString(),
    url: url,
    kind: SourceKind.values.firstWhere(
      (k) => k.name == kindName,
      orElse: () => SourceKind.json,
    ),
    isEnabled: (data['enabled'] as bool?) ?? true,
    isOnline: true,
    latencyMs: 0,
    allowLocalNetwork: (data['allowLocalNetwork'] as bool?) ?? false,
    updatedAtMs: _extractUpdatedAtMs(data['updatedAt']),
  );
}

Map<String, dynamic> _alertToMap(PrisvaNotificationItem alert) {
  return {
    'id': _clampStr(alert.id, 160),
    'mediaId': _clampStr(alert.mediaId, 160),
    'title': _clampStr(alert.title.isEmpty ? alert.mediaId : alert.title, 300),
    'releaseDate': _clampStr(alert.timeLabel, 64),
    'posterUrl': _clampStr(alert.posterUrl ?? '', 1024),
    'enabled': alert.isReminderActive,
    'subtitle': _clampStr(alert.subtitle, 300),
    'timeLabel': _clampStr(alert.timeLabel, 64),
    'isUnread': alert.isUnread,
    'isReminderActive': alert.isReminderActive,
    'updatedAt': FieldValue.serverTimestamp(),
  };
}

PrisvaNotificationItem? _alertFromDoc(Map<String, dynamic> data) {
  final id = (data['id'] ?? '').toString();
  final mediaId = (data['mediaId'] ?? id).toString();
  if (id.isEmpty || mediaId.isEmpty) return null;
  final rawPoster = (data['posterUrl'] ?? '').toString().trim();
  return PrisvaNotificationItem(
    id: id,
    mediaId: mediaId,
    title: (data['title'] ?? '').toString(),
    subtitle: (data['subtitle'] ?? '').toString(),
    timeLabel: (data['timeLabel'] ?? data['releaseDate'] ?? 'Upcoming')
        .toString(),
    isUnread: (data['isUnread'] as bool?) ?? false,
    isReleasedNow: false,
    category: NotificationCategory.upcoming,
    actionLabel: 'Reminder',
    posterUrl: rawPoster.isEmpty ? null : rawPoster,
    isReminderActive:
        (data['isReminderActive'] as bool?) ??
        (data['enabled'] as bool?) ??
        true,
    accentColors: const [Color(0xFF282B36), Color(0xFF101218)],
    updatedAtMs: _extractUpdatedAtMs(data['updatedAt']),
  );
}

int _extractUpdatedAtMs(dynamic raw) {
  if (raw is Timestamp) return raw.millisecondsSinceEpoch;
  if (raw is int) return raw;
  return 0;
}

String _friendlyAuthMessage(FirebaseAuthException e) {
  switch (e.code) {
    case 'invalid-email':
      return 'Enter a valid email address.';
    case 'wrong-password':
    case 'invalid-credential':
      return 'Incorrect email or password. Need a new account? Switch to Create Account.';
    case 'user-not-found':
      return 'No account exists for this email yet. Switch to Create Account.';
    case 'email-already-in-use':
      return 'An account already exists with this email. Switch to Sign In.';
    case 'weak-password':
      return 'Use a stronger password (at least 6 characters).';
    case 'too-many-requests':
      return 'Too many attempts. Wait a moment and try again.';
    case 'network-request-failed':
      return 'Network unavailable. Check your internet connection.';
    default:
      return e.message ?? 'Authentication failed (${e.code}).';
  }
}
