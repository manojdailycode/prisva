import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Color;

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/anilist_jikan_service.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/data/metadata/tmdb_metadata_service.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/offline/download_engine.dart';
import 'package:prisva_app/features/offline/local_media_parser.dart';

class DownloadEnqueueResult {
  const DownloadEnqueueResult({required this.ok, this.errorMessage, this.task});

  final bool ok;
  final String? errorMessage;
  final DownloadTask? task;
}

class OfflineState {
  const OfflineState({required this.downloads, required this.localFiles});

  final List<DownloadTask> downloads;
  final List<LocalMediaFile> localFiles;

  OfflineState copyWith({
    List<DownloadTask>? downloads,
    List<LocalMediaFile>? localFiles,
  }) {
    return OfflineState(
      downloads: downloads ?? this.downloads,
      localFiles: localFiles ?? this.localFiles,
    );
  }
}

class OfflineController extends Notifier<OfflineState> {
  static const _filesKey = 'prisva_offline_files_v1';
  static const _downloadsKey = 'prisva_download_queue_v1';
  static const _vaultHeaderPrefix = 'prisva_dl_headers_';

  final Map<String, Map<String, String>> _sessionHeaders = {};
  final Map<String, double> _lastPersistedProgress = {};
  bool _engineInitialized = false;
  bool _disposed = false;

  Future<void> _saveEncryptedHeaders(
    String taskId,
    Map<String, String> headers,
  ) async {
    if (headers.isEmpty) return;
    try {
      await ref
          .read(secureVaultProvider)
          .write('$_vaultHeaderPrefix$taskId', jsonEncode(headers));
    } catch (_) {}
  }

  Future<Map<String, String>> _loadEncryptedHeaders(String taskId) async {
    final cached = _sessionHeaders[taskId];
    if (cached != null && cached.isNotEmpty) return cached;
    try {
      final raw = await ref
          .read(secureVaultProvider)
          .read('$_vaultHeaderPrefix$taskId');
      if (raw == null || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      final out = <String, String>{
        for (final e in decoded.entries) e.key.toString(): e.value.toString(),
      };
      _sessionHeaders[taskId] = out;
      return out;
    } catch (_) {
      return const {};
    }
  }

  Future<void> _clearEncryptedHeaders(String taskId) async {
    _sessionHeaders.remove(taskId);
    try {
      await ref.read(secureVaultProvider).delete('$_vaultHeaderPrefix$taskId');
    } catch (_) {}
  }

  @override
  OfflineState build() {
    _engineInitialized = false;
    _disposed = false;
    ref.onDispose(() => _disposed = true);

    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
    if (useDemoSeed) {
      final repo = ref.watch(mockCatalogRepositoryProvider);
      return OfflineState(
        downloads: repo.fetchInitialDownloads(),
        localFiles: repo.fetchLocalFiles(),
      );
    }
    final prefs = ref.watch(sharedPreferencesProvider);
    final rawFiles = prefs.getString(_filesKey);
    final rawDownloads = prefs.getString(_downloadsKey);
    final restoredDownloads = _decodeDownloads(rawDownloads);
    if (restoredDownloads.any(
      (d) =>
          d.status == DownloadStatus.downloading ||
          d.status == DownloadStatus.queued,
    )) {
      unawaited(Future.microtask(_ensureEngineInitialized));
    }
    return OfflineState(
      downloads: restoredDownloads,
      localFiles: _decodeLocalFiles(rawFiles),
    );
  }

  Future<void> _ensureEngineInitialized() async {
    if (_engineInitialized || _disposed) return;
    _engineInitialized = true;
    await ref
        .read(prisvaDownloadEngineProvider)
        .initialize(
          onStatus: _handleStatusUpdate,
          onProgress: _handleProgressUpdate,
        );
  }

  LocalMediaFile? findByMediaId(String mediaId) {
    for (final file in state.localFiles) {
      if ('local-${file.id}' == mediaId ||
          file.id == mediaId ||
          file.matchedMediaId == mediaId) {
        return file;
      }
    }
    return null;
  }

  Future<DownloadEnqueueResult> enqueueStreamDownload({
    required MediaItem item,
    required StreamCandidate stream,
    bool includeSubtitles = true,
    String? episodeLabel,
  }) async {
    if (item.isUpcoming()) {
      return const DownloadEnqueueResult(
        ok: false,
        errorMessage: 'Upcoming titles cannot be downloaded before release.',
      );
    }
    if (!stream.isDownloadable) {
      return const DownloadEnqueueResult(
        ok: false,
        errorMessage: 'This source only supports in-app streaming and cannot be saved offline.',
      );
    }
    var safeUri = PrisvaSecurityGuard.validateMediaUri(
      stream.url,
      allowLocalNetwork: stream.allowLocalNetwork,
    );
    if (safeUri == null) {
      return const DownloadEnqueueResult(
        ok: false,
        errorMessage: 'Blocked unsafe download URL.',
      );
    }
    try {
      safeUri = await ref
          .read(resilientDioClientProvider)
          .resolveSafeDownloadUri(
            safeUri,
            headers: stream.headers,
            allowLocalNetwork: stream.allowLocalNetwork,
          );
    } catch (_) {
      return const DownloadEnqueueResult(
        ok: false,
        errorMessage: 'Blocked unsafe download redirect URL.',
      );
    }

    final safeSlug = _sanitizeSlug(
      episodeLabel != null && episodeLabel.isNotEmpty
          ? '${item.id}-$episodeLabel-${stream.id}'
          : '${item.id}-${stream.id}',
    );
    final taskId = 'dl-$safeSlug';
    final existing = state.downloads.where((d) => d.id == taskId).firstOrNull;
    if (existing != null) {
      return DownloadEnqueueResult(ok: true, task: existing);
    }

    await _ensureEngineInitialized();
    if (_disposed) {
      return const DownloadEnqueueResult(ok: false);
    }

    final engine = ref.read(prisvaDownloadEngineProvider);
    final wifiOnly = ref.read(featureFlagsProvider).wifiOnlyDownloads;
    final onWifi = await engine.isOnWifi();

    final ext = switch (stream.format.toLowerCase()) {
      'm3u8' => 'm3u8',
      'mkv' => 'mkv',
      'mp4' => 'mp4',
      _ => 'mp4',
    };
    final relativeDirectory = 'downloads/$taskId';
    final fileBase = _sanitizeSlug(
      episodeLabel != null && episodeLabel.isNotEmpty
          ? '${item.title}_$episodeLabel'
          : item.title,
    );
    final filename = ext == 'm3u8' ? 'playlist.m3u8' : '$fileBase.$ext';
    final sizeLabel =
        _formatBytes(stream.sizeBytes) ??
        (stream.quality.isNotEmpty
            ? '${stream.quality} · ${ext.toUpperCase()}'
            : ext.toUpperCase());

    final task = DownloadTask(
      id: taskId,
      mediaId: item.id,
      title: episodeLabel != null && episodeLabel.isNotEmpty
          ? '${item.title} · $episodeLabel'
          : item.title,
      subtitle: '${stream.quality} · ${stream.sourceName}',
      status: DownloadStatus.queued,
      progress: 0.0,
      speedLabel: wifiOnly && !onWifi ? 'Waiting for Wi-Fi' : 'Queued…',
      sizeLabel: sizeLabel,
      accentColors: item.accentColors,
      posterUrl: item.posterUrl,
      streamUrl: safeUri.toString(),
      format: ext,
      filename: filename,
      directoryRelative: relativeDirectory,
      year: item.year > 0 ? item.year : null,
      category: switch (item.type) {
        MediaType.anime => 'Anime',
        MediaType.series => 'Series',
        _ => 'Movie',
      },
    );

    _sessionHeaders[taskId] = stream.headers;
    unawaited(_saveEncryptedHeaders(taskId, stream.headers));
    final next = [task, ...state.downloads];
    state = state.copyWith(downloads: next);
    _persistDownloads(next);

    final enqueued = await engine.enqueueVideo(
      taskId: taskId,
      title: task.title,
      url: safeUri.toString(),
      format: ext,
      relativeDirectory: relativeDirectory,
      filename: filename,
      headers: stream.headers,
      requiresWiFi: wifiOnly,
    );
    if (!enqueued && !_disposed) {
      _updateTask(
        taskId,
        (t) => t.copyWith(
          status: DownloadStatus.failed,
          speedLabel: 'Failed to start',
        ),
      );
      return const DownloadEnqueueResult(
        ok: false,
        errorMessage: 'Download scheduler could not start this stream.',
      );
    }

    if (includeSubtitles && stream.subtitles.isNotEmpty) {
      for (var i = 0; i < stream.subtitles.length && i < 3; i++) {
        final sub = stream.subtitles[i];
        final subUri = PrisvaSecurityGuard.validateMediaUri(
          sub.url ?? '',
          allowLocalNetwork: stream.allowLocalNetwork,
        );
        if (subUri == null) continue;
        final subExt = subUri.path.toLowerCase().endsWith('.srt')
            ? 'srt'
            : 'vtt';
        unawaited(
          engine.enqueueSubtitle(
            taskId: 'sub-$taskId-$i',
            url: subUri.toString(),
            relativeDirectory: relativeDirectory,
            filename: 'sub_${sub.languageCode}_$i.$subExt',
            headers: stream.headers,
          ),
        );
      }
    }

    PrisvaLogger.log('Offline', 'Enqueued ${task.title} ($ext)');
    return DownloadEnqueueResult(ok: true, task: task);
  }

  Future<void> togglePauseResume(String taskId) async {
    final target = state.downloads.where((d) => d.id == taskId).firstOrNull;
    if (target == null || target.status == DownloadStatus.completed) return;

    await _ensureEngineInitialized();
    if (_disposed) return;
    final engine = ref.read(prisvaDownloadEngineProvider);

    if (target.status == DownloadStatus.downloading ||
        target.status == DownloadStatus.queued) {
      await engine.pause(taskId);
      _updateTask(
        taskId,
        (t) => t.copyWith(status: DownloadStatus.paused, speedLabel: 'Paused'),
      );
      return;
    }

    final resumed = await engine.resume(taskId);
    if (resumed) {
      _updateTask(
        taskId,
        (t) => t.copyWith(
          status: DownloadStatus.downloading,
          speedLabel: 'Resuming…',
        ),
      );
      return;
    }

    if (target.streamUrl != null && target.streamUrl!.isNotEmpty) {
      final dir = target.directoryRelative ?? 'downloads/$taskId';
      final ext = target.format.toLowerCase() == 'm3u8'
          ? 'm3u8'
          : target.format;
      final fname = (target.filename != null && target.filename!.isNotEmpty)
          ? target.filename!
          : (ext == 'm3u8'
                ? 'playlist.m3u8'
                : '${_sanitizeSlug(target.title)}.$ext');
      final headers = await _loadEncryptedHeaders(taskId);
      final wifiOnly = ref.read(featureFlagsProvider).wifiOnlyDownloads;
      final ok = await engine.enqueueVideo(
        taskId: taskId,
        title: target.title,
        url: target.streamUrl!,
        format: ext,
        relativeDirectory: dir,
        filename: fname,
        headers: headers,
        requiresWiFi: wifiOnly,
      );
      _updateTask(
        taskId,
        (t) => t.copyWith(
          status: ok ? DownloadStatus.queued : DownloadStatus.failed,
          speedLabel: ok ? 'Retrying…' : 'Retry Failed',
        ),
      );
    }
  }

  Future<void> cancelOrDeleteDownload(String taskId) async {
    final target = state.downloads.where((d) => d.id == taskId).firstOrNull;
    final engine = ref.read(prisvaDownloadEngineProvider);
    try {
      await engine.cancel(taskId);
    } catch (_) {}
    _lastPersistedProgress.remove(taskId);

    if (!_disposed) {
      final nextDownloads = state.downloads
          .where((d) => d.id != taskId)
          .toList();
      final nextLocal = state.localFiles
          .where((f) => f.id != 'offline-$taskId')
          .toList();
      state = state.copyWith(downloads: nextDownloads, localFiles: nextLocal);
      _persistDownloads(nextDownloads);
      _persistLocalFiles(nextLocal);
    }

    await _clearEncryptedHeaders(taskId);

    if (target != null) {
      try {
        final supportRoot = await engine.appSupportPath();
        final rel = target.directoryRelative ?? 'downloads/$taskId';
        if (!rel.contains('..')) {
          final folder = Directory('$supportRoot/$rel');
          if (await folder.exists()) {
            await folder.delete(recursive: true);
          }
        }
      } catch (_) {}
    }
  }

  Future<void> autoDeleteWatchedForMedia(String mediaId) async {
    final completedMatches = state.downloads
        .where(
          (d) => d.mediaId == mediaId && d.status == DownloadStatus.completed,
        )
        .map((d) => d.id)
        .toList();
    for (final id in completedMatches) {
      await cancelOrDeleteDownload(id);
    }
  }

  Future<void> _handleStatusUpdate(DownloadStatusUpdateEvent event) async {
    if (_disposed) return;
    final target = state.downloads
        .where((d) => d.id == event.taskId)
        .firstOrNull;
    if (target == null) return;

    if (event.status == DownloadStatus.completed) {
      final engine = ref.read(prisvaDownloadEngineProvider);
      var resolvedPath = event.filePath;
      if (resolvedPath == null || resolvedPath.isEmpty) {
        try {
          final root = await engine.appSupportPath();
          final rel = target.directoryRelative ?? 'downloads/${target.id}';
          final fname = (target.filename != null && target.filename!.isNotEmpty)
              ? target.filename!
              : (target.format == 'm3u8'
                    ? 'playlist.m3u8'
                    : '${_sanitizeSlug(target.title)}.${target.format}');
          resolvedPath = '$root/$rel/$fname';
        } catch (_) {}
      }
      if (_disposed) return;
      unawaited(_clearEncryptedHeaders(event.taskId));
      _lastPersistedProgress.remove(event.taskId);

      _updateTask(
        event.taskId,
        (t) => t.copyWith(
          status: DownloadStatus.completed,
          progress: 1.0,
          speedLabel: 'Saved Offline',
          localFilePath: resolvedPath,
        ),
      );

      if (resolvedPath != null && resolvedPath.isNotEmpty) {
        final localId = 'offline-${target.id}';
        final fileName = resolvedPath.split(RegExp(r'[/\\]')).last;
        final offlineEntry = LocalMediaFile(
          id: localId,
          fileName: fileName.isEmpty
              ? '${target.title}.${target.format}'
              : fileName,
          folderLabel: resolvedPath,
          codecBadge: target.format.toUpperCase(),
          sizeLabel: target.sizeLabel,
          accentColors: target.accentColors,
          cleanTitle: target.title,
          year: target.year,
          category: target.category ?? 'Movie',
          fileUri: Uri.file(resolvedPath).toString(),
          posterUrl: target.posterUrl,
          backdropUrl: target.posterUrl,
          matchedMediaId: target.mediaId,
        );
        final nextLocal = [
          offlineEntry,
          ...state.localFiles.where((f) => f.id != localId),
        ];
        state = state.copyWith(localFiles: nextLocal);
        _persistLocalFiles(nextLocal);
      }
      PrisvaLogger.log(
        'Offline',
        'Completed offline download: ${target.title}',
      );
      return;
    }

    final speedMsg = switch (event.status) {
      DownloadStatus.queued => 'Queued…',
      DownloadStatus.downloading => 'Downloading…',
      DownloadStatus.paused => 'Paused',
      DownloadStatus.failed =>
        event.errorMessage != null && event.errorMessage!.isNotEmpty
            ? PrisvaSecurityGuard.sanitizeText(
                event.errorMessage!,
                maxLength: 48,
              )
            : 'Failed · Tap Retry',
      DownloadStatus.completed => 'Saved Offline',
    };
    _updateTask(
      event.taskId,
      (t) => t.copyWith(status: event.status, speedLabel: speedMsg),
    );
  }

  void _handleProgressUpdate(DownloadProgressUpdateEvent event) {
    if (_disposed) return;
    final idx = state.downloads.indexWhere((d) => d.id == event.taskId);
    if (idx < 0) return;
    final current = state.downloads[idx];
    final speedText = event.networkSpeedMbPerSec > 0
        ? (event.networkSpeedMbPerSec >= 1
              ? '${event.networkSpeedMbPerSec.toStringAsFixed(1)} MB/s'
              : '${(event.networkSpeedMbPerSec * 1000).round()} KB/s')
        : current.speedLabel;
    final nextSize = _formatBytes(event.expectedFileSize);
    final updated = List<DownloadTask>.from(state.downloads);
    final nextProgress = event.progress.clamp(0.0, 1.0);
    updated[idx] = current.copyWith(
      status: DownloadStatus.downloading,
      progress: nextProgress,
      speedLabel: speedText,
      sizeLabel: nextSize ?? current.sizeLabel,
    );
    state = state.copyWith(downloads: updated);
    final lastPersisted = _lastPersistedProgress[event.taskId] ?? -0.1;
    if ((nextProgress - lastPersisted).abs() >= 0.05) {
      _lastPersistedProgress[event.taskId] = nextProgress;
      _persistDownloads(updated);
    }
  }

  void _updateTask(String taskId, DownloadTask Function(DownloadTask) mutate) {
    if (_disposed) return;
    var changed = false;
    final next = state.downloads.map((d) {
      if (d.id != taskId) return d;
      changed = true;
      return mutate(d);
    }).toList();
    if (!changed) return;
    state = state.copyWith(downloads: next);
    _persistDownloads(next);
  }

  static String _sanitizeSlug(String raw) {
    final cleaned = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (cleaned.isEmpty) return 'media';
    return cleaned.length > 64 ? cleaned.substring(0, 64) : cleaned;
  }

  static String? _formatBytes(int? bytes) {
    if (bytes == null || bytes <= 0) return null;
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).round()} KB';
  }

  void _persistDownloads(List<DownloadTask> downloads) {
    if (ref.read(useDemoCatalogSeedProvider)) return;
    ref
        .read(sharedPreferencesProvider)
        .setString(
          _downloadsKey,
          jsonEncode(
            downloads
                .map(
                  (d) => {
                    'id': d.id,
                    'mediaId': d.mediaId,
                    'title': d.title,
                    'subtitle': d.subtitle,
                    'status': d.status.name,
                    'progress': d.progress,
                    'speedLabel': d.speedLabel,
                    'sizeLabel': d.sizeLabel,
                    if (d.posterUrl != null) 'posterUrl': d.posterUrl,
                    if (d.streamUrl != null) 'streamUrl': d.streamUrl,
                    'format': d.format,
                    if (d.filename != null) 'filename': d.filename,
                    if (d.localFilePath != null)
                      'localFilePath': d.localFilePath,
                    if (d.directoryRelative != null)
                      'directoryRelative': d.directoryRelative,
                    if (d.year != null) 'year': d.year,
                    if (d.category != null) 'category': d.category,
                  },
                )
                .toList(),
          ),
        );
  }

  static List<DownloadTask> _decodeDownloads(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final tasks = <DownloadTask>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final id = (m['id'] ?? '').toString();
        final mediaId = (m['mediaId'] ?? '').toString();
        final title = (m['title'] ?? '').toString();
        if (id.isEmpty || mediaId.isEmpty || title.isEmpty) continue;
        tasks.add(
          DownloadTask(
            id: id,
            mediaId: mediaId,
            title: title,
            subtitle: (m['subtitle'] ?? 'Offline').toString(),
            status: DownloadStatus.values.firstWhere(
              (s) => s.name == m['status']?.toString(),
              orElse: () => DownloadStatus.paused,
            ),
            progress: ((m['progress'] as num?)?.toDouble() ?? 0.0).clamp(
              0.0,
              1.0,
            ),
            speedLabel: (m['speedLabel'] ?? 'Paused').toString(),
            sizeLabel: (m['sizeLabel'] ?? 'Offline').toString(),
            accentColors: const [Color(0xFF282B36), Color(0xFF101218)],
            posterUrl: m['posterUrl']?.toString(),
            streamUrl: m['streamUrl']?.toString(),
            format: (m['format'] ?? 'mp4').toString(),
            filename: m['filename']?.toString(),
            localFilePath: m['localFilePath']?.toString(),
            directoryRelative: m['directoryRelative']?.toString(),
            year: (m['year'] as num?)?.toInt(),
            category: m['category']?.toString(),
          ),
        );
      }
      return tasks;
    } catch (_) {
      return const [];
    }
  }

  LocalMediaFile addLocalFile({
    required String path,
    required String fileName,
    String sizeLabel = 'Local Video',
    String? fileUri,
  }) {
    if (path.contains('..')) {
      return LocalMediaFile(
        id: 'invalid',
        fileName: fileName,
        folderLabel: 'Invalid Path',
        codecBadge: 'VIDEO',
        sizeLabel: sizeLabel,
        accentColors: MediaItem.defaultArtworkColors,
      );
    }

    final parsed = LocalMediaParser.parse(fileName);
    final normalizedName = fileName.trim().toLowerCase();
    final existingIdx = state.localFiles.indexWhere(
      (f) => f.fileName.trim().toLowerCase() == normalizedName,
    );

    final entry = existingIdx >= 0
        ? state.localFiles[existingIdx].copyWith(
            folderLabel: path,
            sizeLabel: sizeLabel,
            codecBadge: parsed.codecBadge,
            cleanTitle:
                state.localFiles[existingIdx].cleanTitle ?? parsed.cleanTitle,
            year: state.localFiles[existingIdx].year ?? parsed.year,
            category: parsed.category,
            fileUri: fileUri ?? path,
          )
        : LocalMediaFile(
            id: 'local-picked-${DateTime.now().millisecondsSinceEpoch}',
            fileName: fileName,
            folderLabel: path,
            codecBadge: parsed.codecBadge,
            sizeLabel: sizeLabel,
            accentColors: MediaItem.defaultArtworkColors,
            cleanTitle: parsed.cleanTitle,
            year: parsed.year,
            category: parsed.category,
            fileUri: fileUri ?? path,
          );

    final updated = [entry, ...state.localFiles.where((f) => f.id != entry.id)];
    state = state.copyWith(localFiles: updated);
    _persistLocalFiles(updated);
    PrisvaLogger.log(
      'Offline',
      'Added local video: ${entry.displayTitle} ($fileName)',
    );

    if (entry.posterUrl == null && !ref.read(useDemoCatalogSeedProvider)) {
      _enrichLocalMetadata(entry.id);
    }
    return entry;
  }

  void renameLocalFile(String fileId, String newTitle) {
    final trimmed = newTitle.trim();
    if (trimmed.isEmpty) return;
    final updated = state.localFiles
        .map((f) => f.id == fileId ? f.copyWith(cleanTitle: trimmed) : f)
        .toList();
    state = state.copyWith(localFiles: updated);
    _persistLocalFiles(updated);
    ref
        .read(libraryControllerProvider.notifier)
        .updateMediaAppearance(mediaId: 'local-$fileId', title: trimmed);
  }

  Future<bool> rematchSingleFile(String fileId, {String? overrideTitle}) async {
    return _enrichLocalMetadata(fileId, overrideTitle: overrideTitle);
  }

  Future<int> rematchAllUnmatched() async {
    var matchedCount = 0;
    final targets = state.localFiles
        .where((f) => f.posterUrl == null || f.posterUrl!.isEmpty)
        .map((f) => f.id)
        .toList();
    for (final id in targets) {
      if (await _enrichLocalMetadata(id)) {
        matchedCount += 1;
      }
    }
    return matchedCount;
  }

  Future<bool> _enrichLocalMetadata(
    String fileId, {
    String? overrideTitle,
  }) async {
    final targetIdx = state.localFiles.indexWhere((f) => f.id == fileId);
    if (targetIdx < 0) return false;
    final file = state.localFiles[targetIdx];
    final queryTitle = (overrideTitle ?? file.displayTitle).trim();
    if (queryTitle.isEmpty) return false;

    try {
      final creds = ref.read(metadataCredentialsProvider);
      final candidates = <MediaItem>[];

      if (file.category == 'Anime') {
        final ani = await ref
            .read(anilistJikanServiceProvider)
            .searchAnime(queryTitle, includeAdult: creds.includeAdult)
            .timeout(const Duration(seconds: 6), onTimeout: () => const []);
        candidates.addAll(ani);
      }

      if (candidates.isEmpty && creds.hasTmdbKey) {
        final tmdb = await ref
            .read(tmdbMetadataServiceProvider)
            .searchMulti(
              query: queryTitle,
              apiKey: creds.tmdbApiKey,
              proxyUrl: creds.tmdbProxyUrl,
              language: creds.metadataLanguage,
              includeAdult: creds.includeAdult,
            )
            .timeout(const Duration(seconds: 6), onTimeout: () => const []);
        candidates.addAll(tmdb);
      }

      if (candidates.isEmpty) {
        final aniFallback = await ref
            .read(anilistJikanServiceProvider)
            .searchAnime(queryTitle, includeAdult: creds.includeAdult)
            .timeout(const Duration(seconds: 6), onTimeout: () => const []);
        candidates.addAll(aniFallback);
      }

      if (candidates.isEmpty) return false;

      MediaItem best = candidates.first;
      if (file.year != null) {
        for (final c in candidates) {
          if (c.year == file.year && c.posterUrl != null) {
            best = c;
            break;
          }
        }
      } else {
        for (final c in candidates) {
          if (c.posterUrl != null) {
            best = c;
            break;
          }
        }
      }

      final currentIdx = state.localFiles.indexWhere((f) => f.id == fileId);
      if (currentIdx < 0) return false;
      final current = state.localFiles[currentIdx];
      final enriched = current.copyWith(
        cleanTitle: overrideTitle?.trim().isNotEmpty == true
            ? overrideTitle!.trim()
            : (best.title.isNotEmpty ? best.title : current.cleanTitle),
        year: current.year ?? (best.year > 0 ? best.year : null),
        posterUrl: best.posterUrl ?? current.posterUrl,
        backdropUrl: best.backdropUrl ?? best.posterUrl ?? current.backdropUrl,
        matchedMediaId: best.id,
        accentColors: best.accentColors,
      );
      final updated = List<LocalMediaFile>.from(state.localFiles);
      updated[currentIdx] = enriched;
      state = state.copyWith(localFiles: updated);
      _persistLocalFiles(updated);

      ref
          .read(libraryControllerProvider.notifier)
          .updateMediaAppearance(
            mediaId: 'local-${enriched.id}',
            title: enriched.displayTitle,
            posterUrl: enriched.backdropUrl ?? enriched.posterUrl,
          );
      return enriched.posterUrl != null;
    } catch (e) {
      PrisvaLogger.log('Offline', 'Local artwork match skipped: $e');
      return false;
    }
  }

  Future<void> removeLocalFile(String fileId) async {
    final target = state.localFiles.cast<LocalMediaFile?>().firstWhere(
      (f) => f?.id == fileId,
      orElse: () => null,
    );
    final updated = state.localFiles.where((f) => f.id != fileId).toList();
    state = state.copyWith(localFiles: updated);
    _persistLocalFiles(updated);

    if (target != null) {
      final path = target.folderLabel.toLowerCase();
      if (path.contains('/cache/file_picker') ||
          path.contains('\\cache\\file_picker')) {
        try {
          final ioFile = File(target.folderLabel);
          if (await ioFile.exists()) {
            await ioFile.delete();
          }
        } catch (_) {}
      }
    }
  }

  void _persistLocalFiles(List<LocalMediaFile> files) {
    if (ref.read(useDemoCatalogSeedProvider)) return;
    ref
        .read(sharedPreferencesProvider)
        .setString(
          _filesKey,
          jsonEncode(
            files
                .map(
                  (f) => {
                    'id': f.id,
                    'fileName': f.fileName,
                    'folderLabel': f.folderLabel,
                    'codecBadge': f.codecBadge,
                    'sizeLabel': f.sizeLabel,
                    if (f.cleanTitle != null) 'cleanTitle': f.cleanTitle,
                    if (f.year != null) 'year': f.year,
                    'category': f.category,
                    if (f.fileUri != null) 'fileUri': f.fileUri,
                    if (f.posterUrl != null) 'posterUrl': f.posterUrl,
                    if (f.backdropUrl != null) 'backdropUrl': f.backdropUrl,
                    if (f.matchedMediaId != null)
                      'matchedMediaId': f.matchedMediaId,
                  },
                )
                .toList(),
          ),
        );
  }

  static List<LocalMediaFile> _decodeLocalFiles(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final files = <LocalMediaFile>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          final m = Map<String, dynamic>.from(item);
          final rawName = (m['fileName'] ?? '').toString();
          final id = (m['id'] ?? '').toString();
          if (id.isEmpty || rawName.isEmpty) continue;
          final savedClean = m['cleanTitle']?.toString();
          final parsed =
              (savedClean == null || savedClean.trim().isEmpty) &&
                  rawName.isNotEmpty
              ? LocalMediaParser.parse(rawName)
              : null;
          final rawYear = m['year'];
          final parsedYear = rawYear is int
              ? rawYear
              : (rawYear is num
                    ? rawYear.toInt()
                    : (rawYear is String
                          ? int.tryParse(rawYear.trim())
                          : null));
          files.add(
            LocalMediaFile(
              id: id,
              fileName: rawName,
              folderLabel: (m['folderLabel'] ?? '').toString(),
              codecBadge: (m['codecBadge'] ?? parsed?.codecBadge ?? 'VIDEO')
                  .toString(),
              sizeLabel: (m['sizeLabel'] ?? 'Local').toString(),
              accentColors: const [Color(0xFF282B36), Color(0xFF101218)],
              cleanTitle: savedClean ?? parsed?.cleanTitle,
              year: parsedYear ?? parsed?.year,
              category:
                  (m['category']?.toString() ?? parsed?.category ?? 'Movie'),
              fileUri: m['fileUri']?.toString() ?? m['folderLabel']?.toString(),
              posterUrl: m['posterUrl']?.toString(),
              backdropUrl: m['backdropUrl']?.toString(),
              matchedMediaId: m['matchedMediaId']?.toString(),
            ),
          );
        } catch (_) {
          // Skip tampered entry safely.
        }
      }
      return files;
    } catch (_) {
      return const [];
    }
  }
}

final offlineControllerProvider =
    NotifierProvider<OfflineController, OfflineState>(OfflineController.new);
