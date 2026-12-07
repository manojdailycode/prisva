import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show Color;

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/anilist_jikan_service.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/data/metadata/tmdb_metadata_service.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/offline/local_media_parser.dart';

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

  @override
  OfflineState build() {
    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
    if (useDemoSeed) {
      final repo = ref.watch(mockCatalogRepositoryProvider);
      return OfflineState(
        downloads: repo.fetchInitialDownloads(),
        localFiles: repo.fetchLocalFiles(),
      );
    }
    final raw = ref.watch(sharedPreferencesProvider).getString(_filesKey);
    return OfflineState(
      downloads: const [],
      localFiles: _decodeLocalFiles(raw),
    );
  }

  LocalMediaFile? findByMediaId(String mediaId) {
    for (final file in state.localFiles) {
      if ('local-${file.id}' == mediaId || file.id == mediaId) {
        return file;
      }
    }
    return null;
  }

  void enqueueDownload(
    MediaItem item, {
    String quality = 'Auto',
    String sizeLabel = 'Queued',
  }) {
    if (item.isUpcoming()) return;
    final id = 'dl-${item.id}-$quality';
    if (state.downloads.any((d) => d.id == id)) return;
    final task = DownloadTask(
      id: id,
      mediaId: item.id,
      title: item.title,
      subtitle: quality,
      status: DownloadStatus.paused,
      progress: 0.0,
      speedLabel: 'Saved to Queue · Source Phase 2',
      sizeLabel: sizeLabel,
      accentColors: item.accentColors,
      posterUrl: item.posterUrl,
    );
    state = state.copyWith(downloads: [task, ...state.downloads]);
    PrisvaLogger.log('Offline', 'Queued offline item for ${item.title}');
  }

  void togglePauseResume(String taskId) {
    state = state.copyWith(
      downloads: state.downloads.map((d) {
        if (d.id != taskId) return d;
        final isPaused =
            d.status == DownloadStatus.paused ||
            d.status == DownloadStatus.failed;
        return d.copyWith(
          status: isPaused ? DownloadStatus.downloading : DownloadStatus.paused,
          speedLabel: isPaused ? 'Waiting for source stream' : 'Paused',
        );
      }).toList(),
    );
  }

  void cancelOrDeleteDownload(String taskId) {
    state = state.copyWith(
      downloads: state.downloads.where((d) => d.id != taskId).toList(),
    );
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
