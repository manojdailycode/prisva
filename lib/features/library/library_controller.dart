import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Color;

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/firebase/prisva_firebase_service.dart';
import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/anilist_account_service.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';

class LibraryState {
  const LibraryState({required this.entries, required this.history});

  final List<LibraryEntry> entries;
  final List<WatchHistoryEntry> history;

  LibraryEntry? findByMediaId(String mediaId) {
    for (final entry in entries) {
      if (entry.mediaId == mediaId) return entry;
    }
    return null;
  }

  LibraryState copyWith({
    List<LibraryEntry>? entries,
    List<WatchHistoryEntry>? history,
  }) {
    return LibraryState(
      entries: entries ?? this.entries,
      history: history ?? this.history,
    );
  }
}

class LibraryController extends Notifier<LibraryState> {
  static const _entriesKey = 'prisva_library_entries_v1';
  static const _historyKey = 'prisva_watch_history_v1';
  static const _tombstonesKey = 'prisva_deleted_tombstones_v1';

  final Map<String, Timer> _anilistPushTimers = {};
  Map<String, int> _tombstonesMs = {};

  Map<String, int> get deletedTombstonesMs =>
      Map<String, int>.unmodifiable(_tombstonesMs);

  @override
  LibraryState build() {
    ref.onDispose(() {
      for (final t in _anilistPushTimers.values) {
        t.cancel();
      }
      _anilistPushTimers.clear();
    });
    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
    if (useDemoSeed) {
      final repo = ref.watch(mockCatalogRepositoryProvider);
      return LibraryState(
        entries: repo.fetchInitialLibrary(),
        history: repo.fetchInitialHistory(),
      );
    }

    final prefs = ref.watch(sharedPreferencesProvider);
    _tombstonesMs = _decodeTombstones(prefs.getString(_tombstonesKey));
    return LibraryState(
      entries: _decodeEntries(prefs.getString(_entriesKey)),
      history: _decodeHistory(prefs.getString(_historyKey)),
    );
  }

  /// Converts real user watch history & active watching items into Home's Up Next rail.
  List<ContinueWatchingItem> deriveContinueWatching(LibraryState current) {
    final items = <ContinueWatchingItem>[];
    final seen = <String>{};
    for (final h in current.history) {
      if (!seen.add(h.mediaId)) continue;
      items.add(
        ContinueWatchingItem(
          mediaId: h.mediaId,
          title: h.title,
          type: h.type,
          remainingLabel: h.episodeLabel,
          progress: h.progressFraction,
          accentColors: h.accentColors,
          imageUrl: h.posterUrl,
        ),
      );
    }
    for (final e in current.entries.where(
      (x) => x.status == LibraryStatus.watching,
    )) {
      if (!seen.add(e.mediaId)) continue;
      items.add(
        ContinueWatchingItem(
          mediaId: e.mediaId,
          title: e.item.title,
          type: e.item.type,
          remainingLabel: e.progressLabel,
          progress: e.progressFraction > 0 ? e.progressFraction : 0.12,
          accentColors: e.item.accentColors,
          imageUrl: e.item.backdropUrl ?? e.item.posterUrl,
        ),
      );
    }
    return items;
  }

  void _recordTombstone(String mediaId) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _tombstonesMs[mediaId] = nowMs;
    if (_tombstonesMs.length > 200) {
      final sorted = _tombstonesMs.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      _tombstonesMs = {for (final e in sorted.take(200)) e.key: e.value};
    }
    if (!ref.read(useDemoCatalogSeedProvider)) {
      ref
          .read(sharedPreferencesProvider)
          .setString(_tombstonesKey, jsonEncode(_tombstonesMs));
    }
  }

  void _clearTombstone(String mediaId) {
    if (_tombstonesMs.remove(mediaId) != null &&
        !ref.read(useDemoCatalogSeedProvider)) {
      ref
          .read(sharedPreferencesProvider)
          .setString(_tombstonesKey, jsonEncode(_tombstonesMs));
    }
  }

  void _scheduleAniListPush(LibraryEntry entry) {
    _anilistPushTimers[entry.mediaId]?.cancel();
    _anilistPushTimers[entry.mediaId] = Timer(
      const Duration(milliseconds: 600),
      () {
        _anilistPushTimers.remove(entry.mediaId);
        unawaited(
          ref
              .read(anilistAccountControllerProvider.notifier)
              .pushEntryUpdateIfConnected(entry),
        );
      },
    );
  }

  void setStatus(MediaItem item, LibraryStatus status, {int? score}) {
    _clearTombstone(item.id);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final existingIndex = state.entries.indexWhere((e) => e.mediaId == item.id);
    final updated = List<LibraryEntry>.from(state.entries);
    if (existingIndex >= 0) {
      final current = updated[existingIndex];
      updated[existingIndex] = LibraryEntry(
        mediaId: current.mediaId,
        item: item,
        status: status,
        score: score ?? current.score,
        progressLabel: status == LibraryStatus.completed
            ? 'Watched ✓'
            : (current.progressLabel == 'Watched ✓'
                  ? status.name.toUpperCase()
                  : current.progressLabel),
        progressFraction: status == LibraryStatus.completed
            ? 1.0
            : current.progressFraction,
        episodesWatched: current.episodesWatched,
        totalEpisodes: current.totalEpisodes,
        updatedAtMs: nowMs,
      );
    } else {
      updated.insert(
        0,
        LibraryEntry(
          mediaId: item.id,
          item: item,
          status: status,
          score: score ?? 0,
          progressLabel: status == LibraryStatus.completed
              ? 'Watched ✓'
              : (item.isUpcoming()
                    ? item.formattedReleaseBadge()
                    : _shortStatusLabel(status)),
          progressFraction: status == LibraryStatus.completed ? 1.0 : 0.0,
          updatedAtMs: nowMs,
        ),
      );
    }
    state = state.copyWith(entries: updated);
    _persistEntries(updated);
    final savedEntry = updated.where((e) => e.mediaId == item.id).firstOrNull;
    if (savedEntry != null) {
      if (_shouldSyncWatchlist()) {
        unawaited(
          _trackCloudOp(
            ref
                .read(firebaseSyncServiceProvider)
                .upsertLibraryEntry(savedEntry),
          ),
        );
      }
      if (savedEntry.item.type == MediaType.anime) {
        _scheduleAniListPush(savedEntry);
      }
    }
    PrisvaLogger.log('Library', 'Updated ${item.title} -> ${status.name}');
  }

  Future<void> _trackCloudOp(Future<void> op) async {
    await op;
    try {
      if (ref.read(firebaseSyncServiceProvider).consecutiveWriteFailures > 0) {
        ref.read(cloudSyncPendingRetryProvider.notifier).state = true;
      }
    } catch (_) {}
  }

  void removeEntry(String mediaId) {
    final updated = state.entries.where((e) => e.mediaId != mediaId).toList();
    state = state.copyWith(entries: updated);
    _persistEntries(updated);
    _recordTombstone(mediaId);
    if (_shouldSyncWatchlist()) {
      unawaited(
        _trackCloudOp(
          ref.read(firebaseSyncServiceProvider).deleteLibraryEntry(mediaId),
        ),
      );
    }
  }

  void stepAnimeEpisodeCount(MediaItem item, int delta) {
    final existingIndex = state.entries.indexWhere((e) => e.mediaId == item.id);
    if (existingIndex < 0) {
      setStatus(item, LibraryStatus.watching);
    }
    final list = List<LibraryEntry>.from(state.entries);
    final idx = list.indexWhere((e) => e.mediaId == item.id);
    if (idx < 0) return;
    final entry = list[idx];
    final nextCount = (entry.episodesWatched + delta).clamp(
      0,
      entry.totalEpisodes,
    );
    final frac = entry.totalEpisodes > 0
        ? nextCount / entry.totalEpisodes
        : 0.0;
    list[idx] = entry.copyWith(
      episodesWatched: nextCount,
      progressLabel: 'Ep $nextCount/${entry.totalEpisodes}',
      progressFraction: frac,
      status: nextCount >= entry.totalEpisodes
          ? LibraryStatus.completed
          : entry.status,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    state = state.copyWith(entries: list);
    _persistEntries(list);
    if (_shouldSyncWatchlist()) {
      unawaited(
        ref.read(firebaseSyncServiceProvider).upsertLibraryEntry(list[idx]),
      );
    }
    if (list[idx].item.type == MediaType.anime) {
      _scheduleAniListPush(list[idx]);
    }
  }

  void recordPlayback({
    required MediaItem item,
    required String episodeLabel,
    required Duration position,
    required Duration duration,
  }) {
    final bool incognito;
    try {
      incognito = ref.read(featureFlagsProvider).incognitoMode;
    } on StateError {
      // Container already disposed during app shutdown or test teardown.
      return;
    }
    if (incognito) {
      PrisvaLogger.log('History', 'Skipped recording (Incognito Active)');
      return;
    }
    final fraction = duration.inSeconds > 0
        ? (position.inSeconds / duration.inSeconds).clamp(0.05, 1.0)
        : 0.1;
    final newEntry = WatchHistoryEntry(
      id: 'hist-${item.id}-$episodeLabel',
      mediaId: item.id,
      title: item.title,
      type: item.type,
      episodeLabel: episodeLabel,
      stoppedLabel: 'Stopped at ${_fmt(position)} / ${_fmt(duration)}',
      dayGroup: 'Today',
      progressFraction: fraction,
      accentColors: item.accentColors,
      posterUrl: item.backdropUrl ?? item.posterUrl,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      positionMs: position.inMilliseconds,
      durationMs: duration.inMilliseconds,
    );
    final nextHistory = [
      newEntry,
      ...state.history.where((h) => h.mediaId != item.id),
    ];
    state = state.copyWith(history: nextHistory);
    _persistHistory(nextHistory);
    try {
      if (fraction >= 0.95 &&
          ref.read(featureFlagsProvider).autoDeleteWatched) {
        unawaited(
          ref
              .read(offlineControllerProvider.notifier)
              .autoDeleteWatchedForMedia(item.id),
        );
      }
    } catch (_) {}
    if (_shouldSyncHistory()) {
      unawaited(
        ref
            .read(firebaseSyncServiceProvider)
            .upsertHistoryEntry(
              newEntry,
              positionMs: position.inMilliseconds,
              durationMs: duration.inMilliseconds,
            ),
      );
    }
  }

  void updateMediaAppearance({
    required String mediaId,
    String? title,
    String? posterUrl,
  }) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    var changed = false;
    WatchHistoryEntry? updatedItem;
    final nextHistory = state.history.map((h) {
      if (h.mediaId != mediaId) return h;
      changed = true;
      updatedItem = WatchHistoryEntry(
        id: h.id,
        mediaId: h.mediaId,
        title: (title != null && title.trim().isNotEmpty) ? title : h.title,
        type: h.type,
        episodeLabel: h.episodeLabel,
        stoppedLabel: h.stoppedLabel,
        dayGroup: h.dayGroup,
        progressFraction: h.progressFraction,
        accentColors: h.accentColors,
        posterUrl: posterUrl ?? h.posterUrl,
        updatedAtMs: nowMs,
        positionMs: h.positionMs,
        durationMs: h.durationMs,
      );
      return updatedItem!;
    }).toList();
    if (changed) {
      state = state.copyWith(history: nextHistory);
      _persistHistory(nextHistory);
      if (updatedItem != null && _shouldSyncHistory()) {
        unawaited(
          ref
              .read(firebaseSyncServiceProvider)
              .upsertHistoryEntry(updatedItem!),
        );
      }
    }
  }

  void removeHistoryEntry(String id) {
    final removed = state.history.where((h) => h.id == id).firstOrNull;
    final next = state.history.where((h) => h.id != id).toList();
    state = state.copyWith(history: next);
    _persistHistory(next);
    if (removed != null) {
      _recordTombstone(removed.mediaId);
      if (_shouldSyncHistory()) {
        unawaited(
          ref
              .read(firebaseSyncServiceProvider)
              .deleteHistoryByMediaId(removed.mediaId),
        );
      }
    }
  }

  void clearHistory() {
    for (final h in state.history) {
      _recordTombstone(h.mediaId);
    }
    state = state.copyWith(history: const []);
    _persistHistory(const []);
    if (_shouldSyncHistory()) {
      unawaited(ref.read(firebaseSyncServiceProvider).clearAllHistory());
    }
    PrisvaLogger.log('History', 'Cleared watch history');
  }

  Future<void> clearAllLocalUserData() async {
    for (final t in _anilistPushTimers.values) {
      t.cancel();
    }
    _anilistPushTimers.clear();
    _tombstonesMs.clear();
    state = const LibraryState(entries: [], history: []);
    if (!ref.read(useDemoCatalogSeedProvider)) {
      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.remove(_entriesKey);
      await prefs.remove(_historyKey);
      await prefs.remove(_tombstonesKey);
    }
  }

  /// Merges entries fetched from external trackers (like AniList) without
  /// overwriting newer local edits.
  void mergeExternalEntries(List<LibraryEntry> incoming) {
    if (incoming.isEmpty) return;
    final byId = <String, LibraryEntry>{
      for (final e in state.entries) e.mediaId: e,
    };
    final changed = <LibraryEntry>[];
    for (final ext in incoming) {
      final local = byId[ext.mediaId];
      if (local == null || ext.updatedAtMs >= local.updatedAtMs) {
        byId[ext.mediaId] = ext;
        changed.add(ext);
      }
    }
    final merged = byId.values.toList()
      ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
    state = state.copyWith(entries: merged);
    _persistEntries(merged);
    if (_shouldSyncWatchlist()) {
      final fb = ref.read(firebaseSyncServiceProvider);
      for (final entry in changed) {
        unawaited(fb.upsertLibraryEntry(entry));
      }
    }
  }

  void applyCloudSnapshot({
    List<LibraryEntry>? library,
    List<WatchHistoryEntry>? history,
  }) {
    if (library == null && history == null) return;
    state = state.copyWith(
      entries: library ?? state.entries,
      history: history ?? state.history,
    );
    if (library != null) _persistEntries(library);
    if (history != null) _persistHistory(history);
  }

  bool _shouldSyncWatchlist() {
    if (ref.read(useDemoCatalogSeedProvider)) return false;
    final firebase = ref.read(firebaseSyncServiceProvider);
    final prefs = ref.read(sharedPreferencesProvider);
    return firebase.isReady &&
        firebase.currentUser != null &&
        (prefs.getBool('prisva_sync_watchlist') ?? true);
  }

  bool _shouldSyncHistory() {
    if (ref.read(useDemoCatalogSeedProvider)) return false;
    final firebase = ref.read(firebaseSyncServiceProvider);
    final prefs = ref.read(sharedPreferencesProvider);
    return firebase.isReady &&
        firebase.currentUser != null &&
        (prefs.getBool('prisva_sync_history') ?? true);
  }

  String exportBackupJson({
    List<SourcePluginConfig>? sources,
    List<PrisvaNotificationItem>? alerts,
  }) {
    final payload = {
      'app': 'Prisva',
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'library': state.entries.map(_entryToMap).toList(),
      'history': state.history.map(_historyToMap).toList(),
      'historyCount': state.history.length,
      if (sources != null)
        'sources': sources
            .map(
              (s) => {
                'id': s.id,
                'name': s.name,
                'url': s.url,
                'kind': s.kind.name,
                'isEnabled': s.isEnabled,
                'allowLocalNetwork': s.allowLocalNetwork,
                'updatedAtMs': s.updatedAtMs,
              },
            )
            .toList(),
      if (alerts != null)
        'alerts': alerts
            .where((a) => a.category == NotificationCategory.upcoming)
            .map(
              (a) => {
                'id': a.id,
                'mediaId': a.mediaId,
                'title': a.title,
                'subtitle': a.subtitle,
                'timeLabel': a.timeLabel,
                'isReminderActive': a.isReminderActive,
                if (a.posterUrl != null && a.posterUrl!.isNotEmpty)
                  'posterUrl': a.posterUrl,
                'updatedAtMs': a.updatedAtMs,
              },
            )
            .toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  ({
    bool ok,
    int restoredLibraryCount,
    int restoredHistoryCount,
    List<SourcePluginConfig> sources,
    List<PrisvaNotificationItem> alerts,
  })
  importFullBackupJson(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic> || decoded['app'] != 'Prisva') {
        return (
          ok: false,
          restoredLibraryCount: 0,
          restoredHistoryCount: 0,
          sources: const [],
          alerts: const [],
        );
      }
      final list = decoded['library'];
      if (list is! List) {
        return (
          ok: false,
          restoredLibraryCount: 0,
          restoredHistoryCount: 0,
          sources: const [],
          alerts: const [],
        );
      }
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final restoredEntries = <LibraryEntry>[...state.entries];
      final addedEntries = <LibraryEntry>[];
      for (final raw in list.whereType<Map<String, dynamic>>()) {
        final parsed = _entryFromMap(raw);
        if (parsed != null &&
            !restoredEntries.any((e) => e.mediaId == parsed.mediaId)) {
          final stamped = parsed.updatedAtMs == 0
              ? parsed.copyWith(updatedAtMs: nowMs)
              : parsed;
          restoredEntries.add(stamped);
          addedEntries.add(stamped);
        }
      }

      final restoredHistory = <WatchHistoryEntry>[...state.history];
      final addedHistory = <WatchHistoryEntry>[];
      final rawHistoryList = decoded['history'];
      if (rawHistoryList is List) {
        for (final raw in rawHistoryList.whereType<Map<String, dynamic>>()) {
          final parsed = _historyFromMap(raw);
          if (parsed != null &&
              !restoredHistory.any((h) => h.mediaId == parsed.mediaId)) {
            final stamped = parsed.updatedAtMs == 0
                ? WatchHistoryEntry(
                    id: parsed.id,
                    mediaId: parsed.mediaId,
                    title: parsed.title,
                    type: parsed.type,
                    episodeLabel: parsed.episodeLabel,
                    stoppedLabel: parsed.stoppedLabel,
                    dayGroup: parsed.dayGroup,
                    progressFraction: parsed.progressFraction,
                    accentColors: parsed.accentColors,
                    posterUrl: parsed.posterUrl,
                    updatedAtMs: nowMs,
                  )
                : parsed;
            restoredHistory.add(stamped);
            addedHistory.add(stamped);
          }
        }
      }

      final parsedSources = <SourcePluginConfig>[];
      final rawSources = decoded['sources'];
      if (rawSources is List) {
        for (final raw in rawSources.whereType<Map<String, dynamic>>()) {
          if (parsedSources.length >= 25) break;
          final id = PrisvaSecurityGuard.sanitizeText(
            (raw['id'] ?? '').toString(),
            maxLength: 80,
          );
          final url = (raw['url'] ?? '').toString();
          final allowLan = (raw['allowLocalNetwork'] as bool?) ?? false;
          final safeUri = PrisvaSecurityGuard.validateExternalUrl(
            url,
            allowLocalNetwork: allowLan,
          );
          if (id.isEmpty || safeUri == null) continue;
          final safeName = PrisvaSecurityGuard.sanitizeText(
            (raw['name'] ?? id).toString(),
            maxLength: 60,
          );
          parsedSources.add(
            SourcePluginConfig(
              id: id,
              name: safeName.isNotEmpty ? safeName : safeUri.host,
              url: safeUri.toString(),
              kind: SourceKind.values.firstWhere(
                (k) => k.name == raw['kind']?.toString(),
                orElse: () => SourceKind.json,
              ),
              isEnabled: (raw['isEnabled'] as bool?) ?? true,
              allowLocalNetwork: allowLan,
              updatedAtMs: (raw['updatedAtMs'] as num?)?.toInt() ?? nowMs,
            ),
          );
        }
      }

      final parsedAlerts = <PrisvaNotificationItem>[];
      final rawAlerts = decoded['alerts'];
      if (rawAlerts is List) {
        for (final raw in rawAlerts.whereType<Map<String, dynamic>>()) {
          final id = PrisvaSecurityGuard.sanitizeText(
            (raw['id'] ?? '').toString(),
            maxLength: 80,
          );
          final mediaId = PrisvaSecurityGuard.sanitizeText(
            (raw['mediaId'] ?? id).toString(),
            maxLength: 80,
          );
          if (id.isEmpty || mediaId.isEmpty) continue;
          final rawPoster = raw['posterUrl']?.toString().trim();
          final safePoster = rawPoster != null && rawPoster.isNotEmpty
              ? PrisvaSecurityGuard.validateMediaUri(rawPoster)?.toString()
              : null;
          parsedAlerts.add(
            PrisvaNotificationItem(
              id: id,
              mediaId: mediaId,
              title: PrisvaSecurityGuard.sanitizeText(
                (raw['title'] ?? '').toString(),
                maxLength: 140,
              ),
              subtitle: PrisvaSecurityGuard.sanitizeText(
                (raw['subtitle'] ?? '').toString(),
                maxLength: 180,
              ),
              timeLabel: PrisvaSecurityGuard.sanitizeText(
                (raw['timeLabel'] ?? 'Upcoming').toString(),
                maxLength: 40,
              ),
              isUnread: false,
              isReleasedNow: false,
              category: NotificationCategory.upcoming,
              actionLabel: 'Reminder',
              posterUrl: safePoster,
              isReminderActive: (raw['isReminderActive'] as bool?) ?? true,
              updatedAtMs: (raw['updatedAtMs'] as num?)?.toInt() ?? nowMs,
            ),
          );
        }
      }

      state = state.copyWith(
        entries: restoredEntries,
        history: restoredHistory,
      );
      _persistEntries(restoredEntries);
      _persistHistory(restoredHistory);

      if (_shouldSyncWatchlist()) {
        final fb = ref.read(firebaseSyncServiceProvider);
        for (final entry in addedEntries) {
          unawaited(fb.upsertLibraryEntry(entry));
        }
      }
      if (_shouldSyncHistory()) {
        final fb = ref.read(firebaseSyncServiceProvider);
        for (final h in addedHistory) {
          unawaited(fb.upsertHistoryEntry(h));
        }
      }
      return (
        ok: true,
        restoredLibraryCount: addedEntries.length,
        restoredHistoryCount: addedHistory.length,
        sources: parsedSources,
        alerts: parsedAlerts,
      );
    } catch (_) {
      return (
        ok: false,
        restoredLibraryCount: 0,
        restoredHistoryCount: 0,
        sources: const [],
        alerts: const [],
      );
    }
  }

  bool importBackupJson(String rawJson) => importFullBackupJson(rawJson).ok;

  void _persistEntries(List<LibraryEntry> entries) {
    if (ref.read(useDemoCatalogSeedProvider)) return;
    final prefs = ref.read(sharedPreferencesProvider);
    prefs.setString(_entriesKey, jsonEncode(entries.map(_entryToMap).toList()));
  }

  void _persistHistory(List<WatchHistoryEntry> history) {
    if (ref.read(useDemoCatalogSeedProvider)) return;
    final prefs = ref.read(sharedPreferencesProvider);
    prefs.setString(
      _historyKey,
      jsonEncode(history.map(_historyToMap).toList()),
    );
  }

  static List<LibraryEntry> _decodeEntries(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final out = <LibraryEntry>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final parsed = _entryFromMap(Map<String, dynamic>.from(item));
          if (parsed != null) out.add(parsed);
        } catch (_) {
          // Skip tampered/corrupt entry without wiping valid entries.
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static List<WatchHistoryEntry> _decodeHistory(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final out = <WatchHistoryEntry>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final parsed = _historyFromMap(Map<String, dynamic>.from(item));
          if (parsed != null) out.add(parsed);
        } catch (_) {
          // Skip tampered/corrupt entry without wiping valid entries.
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  static double? _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim());
    return null;
  }

  static String? _asOptString(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }

  static Map<String, dynamic> _entryToMap(LibraryEntry e) => {
    'mediaId': e.mediaId,
    'title': e.item.title,
    'type': e.item.type.name,
    'year': e.item.year,
    'rating': e.item.rating,
    'genres': e.item.genres,
    'qualityBadge': e.item.qualityBadge,
    'durationLabel': e.item.durationLabel,
    'releaseDate': e.item.releaseDate?.toIso8601String(),
    'posterUrl': e.item.posterUrl,
    'backdropUrl': e.item.backdropUrl,
    'tmdbId': e.item.tmdbId,
    'anilistId': e.item.anilistId,
    'studioOrNetwork': e.item.studioOrNetwork,
    'synopsis': e.item.synopsis,
    'status': e.status.name,
    'score': e.score,
    'progressLabel': e.progressLabel,
    'progressFraction': e.progressFraction,
    'episodesWatched': e.episodesWatched,
    'totalEpisodes': e.totalEpisodes,
    'updatedAtMs': e.updatedAtMs,
  };

  static String? _safeValidatedImage(dynamic v) {
    final s = _asOptString(v);
    if (s == null) return null;
    return PrisvaSecurityGuard.validateMediaUri(s)?.toString();
  }

  static Map<String, int> _decodeTombstones(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <String, int>{};
      for (final e in decoded.entries) {
        final ms = _asInt(e.value);
        if (e.key != null && ms != null && ms > 0) {
          out[e.key.toString()] = ms;
        }
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  static LibraryEntry? _entryFromMap(Map<String, dynamic> raw) {
    final mediaId = PrisvaSecurityGuard.sanitizeText(
      (raw['mediaId'] ?? '').toString(),
      maxLength: 80,
    );
    if (mediaId.isEmpty) return null;
    final statusName = raw['status']?.toString() ?? 'planning';
    final status = LibraryStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => LibraryStatus.planning,
    );
    final type = MediaType.values.firstWhere(
      (t) => t.name == raw['type']?.toString(),
      orElse: () => MediaType.movie,
    );
    final rawGenres = raw['genres'];
    final genres = rawGenres is List
        ? rawGenres
              .map(
                (g) => PrisvaSecurityGuard.sanitizeText(
                  g.toString(),
                  maxLength: 32,
                ),
              )
              .where((s) => s.isNotEmpty)
              .take(8)
              .toList()
        : const ['Saved'];
    return LibraryEntry(
      mediaId: mediaId,
      item: MediaItem(
        id: mediaId,
        title: PrisvaSecurityGuard.sanitizeText(
          (raw['title'] ?? mediaId).toString(),
          maxLength: 160,
        ),
        type: type,
        year: (_asInt(raw['year']) ?? 2025).clamp(1880, 2100),
        rating: (_asDouble(raw['rating']) ?? 0.0).clamp(0.0, 10.0),
        genres: genres.isEmpty ? const ['Saved'] : genres,
        qualityBadge: PrisvaSecurityGuard.sanitizeText(
          (raw['qualityBadge'] ?? 'HD').toString(),
          maxLength: 24,
        ),
        durationLabel: _asOptString(raw['durationLabel']),
        releaseDate: DateTime.tryParse(raw['releaseDate']?.toString() ?? ''),
        posterUrl: _safeValidatedImage(raw['posterUrl']),
        backdropUrl: _safeValidatedImage(raw['backdropUrl']),
        tmdbId: _asInt(raw['tmdbId']),
        anilistId: _asInt(raw['anilistId']),
        studioOrNetwork: _asOptString(raw['studioOrNetwork']),
        synopsis: PrisvaSecurityGuard.sanitizeText(
          (raw['synopsis'] ?? '').toString(),
          maxLength: 1500,
        ),
        accentColors: const [Color(0xFF282B36), Color(0xFF101218)],
      ),
      status: status,
      score: (_asInt(raw['score']) ?? 0).clamp(0, 10),
      progressLabel: (raw['progressLabel'] ?? _shortStatusLabel(status))
          .toString(),
      progressFraction: (_asDouble(raw['progressFraction']) ?? 0.0).clamp(
        0.0,
        1.0,
      ),
      episodesWatched: (_asInt(raw['episodesWatched']) ?? 0).clamp(0, 5000),
      totalEpisodes: (_asInt(raw['totalEpisodes']) ?? 24).clamp(1, 5000),
      updatedAtMs: _asInt(raw['updatedAtMs']) ?? 0,
    );
  }

  static Map<String, dynamic> _historyToMap(WatchHistoryEntry h) => {
    'id': h.id,
    'mediaId': h.mediaId,
    'title': h.title,
    'type': h.type.name,
    'episodeLabel': h.episodeLabel,
    'stoppedLabel': h.stoppedLabel,
    'dayGroup': h.dayGroup,
    'progressFraction': h.progressFraction,
    'posterUrl': h.posterUrl,
    'updatedAtMs': h.updatedAtMs,
    'positionMs': h.positionMs,
    'durationMs': h.durationMs,
  };

  static WatchHistoryEntry? _historyFromMap(Map<String, dynamic> raw) {
    final mediaId = PrisvaSecurityGuard.sanitizeText(
      (raw['mediaId'] ?? '').toString(),
      maxLength: 80,
    );
    if (mediaId.isEmpty) return null;
    return WatchHistoryEntry(
      id: PrisvaSecurityGuard.sanitizeText(
        (raw['id'] ?? 'hist-$mediaId').toString(),
        maxLength: 120,
      ),
      mediaId: mediaId,
      title: PrisvaSecurityGuard.sanitizeText(
        (raw['title'] ?? '').toString(),
        maxLength: 160,
      ),
      type: MediaType.values.firstWhere(
        (t) => t.name == raw['type']?.toString(),
        orElse: () => MediaType.movie,
      ),
      episodeLabel: PrisvaSecurityGuard.sanitizeText(
        (raw['episodeLabel'] ?? 'Played').toString(),
        maxLength: 60,
      ),
      stoppedLabel: PrisvaSecurityGuard.sanitizeText(
        (raw['stoppedLabel'] ?? '').toString(),
        maxLength: 80,
      ),
      dayGroup: PrisvaSecurityGuard.sanitizeText(
        (raw['dayGroup'] ?? 'Today').toString(),
        maxLength: 40,
      ),
      progressFraction: (_asDouble(raw['progressFraction']) ?? 0.1).clamp(
        0.0,
        1.0,
      ),
      accentColors: const [Color(0xFF282B36), Color(0xFF101218)],
      posterUrl: _safeValidatedImage(raw['posterUrl']),
      updatedAtMs: _asInt(raw['updatedAtMs']) ?? 0,
      positionMs: _asInt(raw['positionMs']) ?? 0,
      durationMs: _asInt(raw['durationMs']) ?? 0,
    );
  }

  Duration? resumePositionFor(String mediaId, {String? episodeLabel}) {
    for (final h in state.history) {
      if (h.mediaId != mediaId) continue;
      if (episodeLabel != null &&
          episodeLabel.isNotEmpty &&
          h.episodeLabel != episodeLabel) {
        continue;
      }
      if (h.positionMs <= 10000) return null;
      if (h.durationMs > 0 && (h.positionMs / h.durationMs) >= 0.95) {
        return null;
      }
      return Duration(milliseconds: h.positionMs);
    }
    return null;
  }

  static String _shortStatusLabel(LibraryStatus status) {
    switch (status) {
      case LibraryStatus.watching:
        return 'Watching';
      case LibraryStatus.planning:
        return 'Planned';
      case LibraryStatus.completed:
        return 'Watched ✓';
      case LibraryStatus.onHold:
        return 'On Hold';
      case LibraryStatus.dropped:
        return 'Dropped';
    }
  }

  static String _fmt(Duration d) {
    final mins = d.inMinutes.toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }
}

final libraryControllerProvider =
    NotifierProvider<LibraryController, LibraryState>(LibraryController.new);
