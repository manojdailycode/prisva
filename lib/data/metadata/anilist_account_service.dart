import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Color;

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';

@immutable
class AniListAccountState {
  const AniListAccountState({
    this.isConnected = false,
    this.username = '',
    this.userId,
    this.avatarUrl,
    this.hasWriteToken = false,
    this.syncedAnimeCount = 0,
    this.isSyncing = false,
    this.lastSyncMessage,
  });

  final bool isConnected;
  final String username;
  final int? userId;
  final String? avatarUrl;
  final bool hasWriteToken;
  final int syncedAnimeCount;
  final bool isSyncing;
  final String? lastSyncMessage;

  AniListAccountState copyWith({
    bool? isConnected,
    String? username,
    int? userId,
    String? avatarUrl,
    bool? hasWriteToken,
    int? syncedAnimeCount,
    bool? isSyncing,
    String? lastSyncMessage,
    bool clearMessage = false,
  }) {
    return AniListAccountState(
      isConnected: isConnected ?? this.isConnected,
      username: username ?? this.username,
      userId: userId ?? this.userId,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      hasWriteToken: hasWriteToken ?? this.hasWriteToken,
      syncedAnimeCount: syncedAnimeCount ?? this.syncedAnimeCount,
      isSyncing: isSyncing ?? this.isSyncing,
      lastSyncMessage: clearMessage
          ? null
          : (lastSyncMessage ?? this.lastSyncMessage),
    );
  }
}

/// Real AniList GraphQL v2 account client:
/// - Public username read sync (`MediaListCollection` -> Prisva Library)
/// - Optional OAuth Bearer token two-way write sync (`Viewer` + `SaveMediaListEntry`)
class AniListAccountService {
  AniListAccountService(this._client);

  static final Uri _endpoint = Uri.parse('https://graphql.anilist.co');
  static final Uri oauthDeveloperUrl = Uri.parse(
    'https://anilist.co/settings/developer',
  );

  final ResilientDioClient _client;

  Future<({int id, String name, String? avatarUrl})?> fetchViewer({
    String? accessToken,
    String? username,
  }) async {
    final token = accessToken?.trim() ?? '';
    if (token.isNotEmpty) {
      const query = r'''
        query {
          Viewer {
            id
            name
            avatar { large }
          }
        }
      ''';
      final res = await _client.postJson(
        _endpoint,
        headers: {'Authorization': 'Bearer $token'},
        body: {'query': query},
      );
      final root = res.data is Map<String, dynamic>
          ? res.data as Map<String, dynamic>
          : null;
      final viewer =
          (root?['data'] as Map<String, dynamic>?)?['Viewer']
              as Map<String, dynamic>?;
      if (viewer == null) return null;
      return (
        id: (viewer['id'] as num?)?.toInt() ?? 0,
        name: (viewer['name'] ?? '').toString(),
        avatarUrl: (viewer['avatar'] as Map<String, dynamic>?)?['large']
            ?.toString(),
      );
    }

    final cleanUser = username?.trim() ?? '';
    if (cleanUser.isEmpty) return null;
    const userQuery = r'''
      query ($name: String) {
        User(name: $name) {
          id
          name
          avatar { large }
        }
      }
    ''';
    final res = await _client.postJson(
      _endpoint,
      body: {
        'query': userQuery,
        'variables': {'name': cleanUser},
      },
    );
    final root = res.data is Map<String, dynamic>
        ? res.data as Map<String, dynamic>
        : null;
    final user =
        (root?['data'] as Map<String, dynamic>?)?['User']
            as Map<String, dynamic>?;
    if (user == null) return null;
    return (
      id: (user['id'] as num?)?.toInt() ?? 0,
      name: (user['name'] ?? cleanUser).toString(),
      avatarUrl: (user['avatar'] as Map<String, dynamic>?)?['large']
          ?.toString(),
    );
  }

  /// Fetches the user's AniList `MediaListCollection(type: ANIME)` and maps each entry
  /// into a canonical Prisva [LibraryEntry] preserving `al-<id>` and `anilistId`.
  Future<List<LibraryEntry>> fetchUserAnimeList({
    required String username,
    String? accessToken,
  }) async {
    const query = r'''
      query ($userName: String) {
        MediaListCollection(userName: $userName, type: ANIME) {
          lists {
            status
            entries {
              status
              score(format: POINT_10)
              progress
              updatedAt
              media {
                id
                title { english romaji }
                episodes
                duration
                averageScore
                seasonYear
                genres
                description(asHtml: false)
                coverImage { extraLarge large }
                bannerImage
                studios(isMain: true) { nodes { name } }
              }
            }
          }
        }
      }
    ''';
    final token = accessToken?.trim() ?? '';
    final res = await _client.postJson(
      _endpoint,
      headers: token.isNotEmpty ? {'Authorization': 'Bearer $token'} : null,
      body: {
        'query': query,
        'variables': {'userName': username.trim()},
      },
    );
    final root = res.data is Map<String, dynamic>
        ? res.data as Map<String, dynamic>
        : null;
    final lists =
        ((root?['data'] as Map<String, dynamic>?)?['MediaListCollection']
                as Map<String, dynamic>?)?['lists']
            as List? ??
        const [];
    return parseMediaListCollection(lists);
  }

  @visibleForTesting
  static List<LibraryEntry> parseMediaListCollection(List<dynamic> lists) {
    final results = <LibraryEntry>[];
    final seenIds = <String>{};
    for (final listObj in lists.whereType<Map<String, dynamic>>()) {
      final entries = listObj['entries'] as List? ?? const [];
      for (final raw in entries.whereType<Map<String, dynamic>>()) {
        final mapped = _mapListEntry(raw);
        if (mapped != null && seenIds.add(mapped.mediaId)) {
          results.add(mapped);
        }
      }
    }
    return results;
  }

  /// Pushes status/progress/score updates back to AniList when Bearer token is linked.
  Future<bool> saveMediaListEntry({
    required String accessToken,
    required int anilistId,
    required LibraryStatus status,
    int? progress,
    int? score,
  }) async {
    final token = accessToken.trim();
    if (token.isEmpty || anilistId <= 0) return false;
    const mutation = r'''
      mutation ($mediaId: Int, $status: MediaListStatus, $progress: Int, $scoreRaw: Int) {
        SaveMediaListEntry(mediaId: $mediaId, status: $status, progress: $progress, scoreRaw: $scoreRaw) {
          id
          status
          progress
        }
      }
    ''';
    try {
      await _client.postJson(
        _endpoint,
        headers: {'Authorization': 'Bearer $token'},
        body: {
          'query': mutation,
          'variables': {
            'mediaId': anilistId,
            'status': _toAniListStatus(status),
            'progress': ?progress,
            if (score != null && score > 0)
              'scoreRaw': (score * 10).clamp(0, 100),
          },
        },
      );
      PrisvaLogger.log('AniListSync', 'Saved al-$anilistId -> ${status.name}');
      return true;
    } catch (e) {
      PrisvaLogger.error('AniListSync', 'SaveMediaListEntry failed', e);
      return false;
    }
  }

  static LibraryEntry? _mapListEntry(Map<String, dynamic> raw) {
    final media = raw['media'] as Map<String, dynamic>?;
    if (media == null) return null;
    final alId = (media['id'] as num?)?.toInt();
    if (alId == null || alId <= 0) return null;

    final titleObj = media['title'] as Map<String, dynamic>? ?? const {};
    final title = (titleObj['english'] ?? titleObj['romaji'] ?? 'Anime #$alId')
        .toString()
        .trim();
    final episodes = (media['episodes'] as num?)?.toInt() ?? 24;
    final progress = (raw['progress'] as num?)?.toInt() ?? 0;
    final status = _fromAniListStatus((raw['status'] ?? 'PLANNING').toString());
    final cover = media['coverImage'] as Map<String, dynamic>? ?? const {};
    final poster = (cover['extraLarge'] ?? cover['large'])?.toString();
    final banner = media['bannerImage']?.toString();
    final studioNodes =
        (media['studios'] as Map<String, dynamic>?)?['nodes'] as List? ??
        const [];
    final firstStudio = studioNodes.firstOrNull;
    final studio = firstStudio is Map ? firstStudio['name']?.toString() : null;
    final avgScore = (media['averageScore'] as num?)?.toDouble();
    final userScore = (raw['score'] as num?)?.toInt() ?? 0;
    final updatedSec = (raw['updatedAt'] as num?)?.toInt() ?? 0;
    final frac = episodes > 0 ? (progress / episodes).clamp(0.0, 1.0) : 0.0;

    return LibraryEntry(
      mediaId: 'al-$alId',
      item: MediaItem(
        id: 'al-$alId',
        anilistId: alId,
        title: title,
        type: MediaType.anime,
        year: (media['seasonYear'] as num?)?.toInt() ?? 2025,
        rating: avgScore != null ? (avgScore / 10.0) : 0.0,
        genres: (media['genres'] as List? ?? const ['Anime'])
            .map((g) => g.toString())
            .take(4)
            .toList(),
        qualityBadge: 'SUB',
        durationLabel: media['duration'] != null
            ? '${media['duration']}m/ep'
            : null,
        posterUrl: PrisvaSecurityGuard.validateMediaUri(
          poster ?? '',
        )?.toString(),
        backdropUrl: PrisvaSecurityGuard.validateMediaUri(
          banner ?? '',
        )?.toString(),
        studioOrNetwork: studio,
        synopsis: (media['description'] ?? '').toString(),
        accentColors: const [Color(0xFF282B36), Color(0xFF101218)],
      ),
      status: status,
      score: userScore,
      episodesWatched: progress,
      totalEpisodes: episodes > 0 ? episodes : 1,
      progressFraction: status == LibraryStatus.completed ? 1.0 : frac,
      progressLabel: status == LibraryStatus.completed
          ? 'Watched ✓'
          : (episodes > 0 ? 'Ep $progress/$episodes' : 'Ep $progress'),
      updatedAtMs: updatedSec * 1000,
    );
  }

  static LibraryStatus _fromAniListStatus(String raw) {
    switch (raw.toUpperCase()) {
      case 'CURRENT':
      case 'REPEATING':
        return LibraryStatus.watching;
      case 'COMPLETED':
        return LibraryStatus.completed;
      case 'PAUSED':
        return LibraryStatus.onHold;
      case 'DROPPED':
        return LibraryStatus.dropped;
      default:
        return LibraryStatus.planning;
    }
  }

  static String _toAniListStatus(LibraryStatus status) {
    switch (status) {
      case LibraryStatus.watching:
        return 'CURRENT';
      case LibraryStatus.planning:
        return 'PLANNING';
      case LibraryStatus.completed:
        return 'COMPLETED';
      case LibraryStatus.onHold:
        return 'PAUSED';
      case LibraryStatus.dropped:
        return 'DROPPED';
    }
  }
}

class AniListAccountController extends Notifier<AniListAccountState> {
  static const _prefUserKey = 'prisva_anilist_username';
  static const _prefUserIdKey = 'prisva_anilist_user_id';
  static const _prefAvatarKey = 'prisva_anilist_avatar';
  static const _prefCountKey = 'prisva_anilist_synced_count';
  static const _vaultTokenKey = 'prisva_anilist_access_token';

  String _cachedToken = '';
  bool _hydratedVault = false;

  @override
  AniListAccountState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final username = prefs.getString(_prefUserKey) ?? '';
    final connected = username.isNotEmpty;
    if (connected && !_hydratedVault) {
      _hydratedVault = true;
      Future.microtask(_loadVaultToken);
    }
    return AniListAccountState(
      isConnected: connected,
      username: username,
      userId: prefs.getInt(_prefUserIdKey),
      avatarUrl: prefs.getString(_prefAvatarKey),
      syncedAnimeCount: prefs.getInt(_prefCountKey) ?? 0,
    );
  }

  Future<void> _loadVaultToken() async {
    try {
      final token = await ref.read(secureVaultProvider).read(_vaultTokenKey);
      if (token != null && token.trim().isNotEmpty) {
        _cachedToken = token.trim();
        state = state.copyWith(hasWriteToken: true);
      }
    } catch (_) {}
  }

  /// Connects using AniList Username (read sync) and/or OAuth Access Token (two-way sync),
  /// then fetches the user's live Anime List into Prisva's Library.
  Future<bool> connectAndSync({
    String username = '',
    String accessToken = '',
  }) async {
    final cleanUser = PrisvaSecurityGuard.sanitizeText(username, maxLength: 60);
    final cleanToken = accessToken.trim();
    if (cleanUser.isEmpty && cleanToken.isEmpty) {
      state = state.copyWith(
        lastSyncMessage: 'Enter your AniList username or OAuth Access Token.',
      );
      return false;
    }

    state = state.copyWith(isSyncing: true, clearMessage: true);
    try {
      final svc = ref.read(anilistAccountServiceProvider);
      final viewer = await svc.fetchViewer(
        accessToken: cleanToken.isNotEmpty ? cleanToken : null,
        username: cleanUser.isNotEmpty ? cleanUser : null,
      );
      if (viewer == null || viewer.name.isEmpty) {
        state = state.copyWith(
          isSyncing: false,
          lastSyncMessage:
              'Could not find that AniList account or token was invalid.',
        );
        return false;
      }

      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.setString(_prefUserKey, viewer.name);
      await prefs.setInt(_prefUserIdKey, viewer.id);
      if (viewer.avatarUrl != null) {
        await prefs.setString(_prefAvatarKey, viewer.avatarUrl!);
      }
      if (cleanToken.isNotEmpty) {
        _cachedToken = cleanToken;
        try {
          await ref.read(secureVaultProvider).write(_vaultTokenKey, cleanToken);
        } catch (_) {}
      }

      state = state.copyWith(
        isConnected: true,
        username: viewer.name,
        userId: viewer.id,
        avatarUrl: viewer.avatarUrl,
        hasWriteToken: _cachedToken.isNotEmpty,
        isSyncing: true,
      );

      final count = await syncAnimeList();
      state = state.copyWith(
        isSyncing: false,
        syncedAnimeCount: count,
        lastSyncMessage: 'Imported $count anime from @${viewer.name}',
      );
      return true;
    } catch (e) {
      PrisvaLogger.error('AniListSync', 'Connect failed', e);
      state = state.copyWith(
        isSyncing: false,
        lastSyncMessage: 'Network error connecting to AniList.',
      );
      return false;
    }
  }

  /// Pulls the user's live AniList anime collection and merges into Prisva Library.
  Future<int> syncAnimeList() async {
    if (!state.isConnected || state.username.isEmpty) return 0;
    state = state.copyWith(isSyncing: true, clearMessage: true);
    try {
      final svc = ref.read(anilistAccountServiceProvider);
      final entries = await svc.fetchUserAnimeList(
        username: state.username,
        accessToken: _cachedToken.isNotEmpty ? _cachedToken : null,
      );
      ref
          .read(libraryControllerProvider.notifier)
          .mergeExternalEntries(entries);
      await ref
          .read(sharedPreferencesProvider)
          .setInt(_prefCountKey, entries.length);
      state = state.copyWith(
        isSyncing: false,
        syncedAnimeCount: entries.length,
        lastSyncMessage:
            'Synced ${entries.length} anime from @${state.username}',
      );
      return entries.length;
    } catch (e) {
      PrisvaLogger.error('AniListSync', 'Anime list sync failed', e);
      state = state.copyWith(
        isSyncing: false,
        lastSyncMessage: 'Failed to sync AniList anime list.',
      );
      return 0;
    }
  }

  /// Pushes an update to AniList if the user linked a write-enabled OAuth token.
  Future<void> pushEntryUpdateIfConnected(LibraryEntry entry) async {
    final alId =
        entry.item.anilistId ??
        (entry.mediaId.startsWith('al-')
            ? int.tryParse(entry.mediaId.split('-').last)
            : null);
    if (!state.isConnected || _cachedToken.isEmpty || alId == null) return;
    await ref
        .read(anilistAccountServiceProvider)
        .saveMediaListEntry(
          accessToken: _cachedToken,
          anilistId: alId,
          status: entry.status,
          progress: entry.episodesWatched,
          score: entry.score,
        );
  }

  Future<void> disconnect() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove(_prefUserKey);
    await prefs.remove(_prefUserIdKey);
    await prefs.remove(_prefAvatarKey);
    await prefs.remove(_prefCountKey);
    _cachedToken = '';
    try {
      await ref.read(secureVaultProvider).delete(_vaultTokenKey);
    } catch (_) {}
    state = const AniListAccountState();
    PrisvaLogger.log('AniListSync', 'Disconnected AniList account');
  }
}

final anilistAccountServiceProvider = Provider<AniListAccountService>(
  (ref) => AniListAccountService(ref.read(resilientDioClientProvider)),
);

final anilistAccountControllerProvider =
    NotifierProvider<AniListAccountController, AniListAccountState>(
      AniListAccountController.new,
    );
