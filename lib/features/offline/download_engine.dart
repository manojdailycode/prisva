import 'dart:async';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart' as bd;
import 'package:background_downloader/hls.dart' as bd_hls;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/domain/entities/media_details.dart';

typedef DownloadStatusUpdateEvent = ({
  String taskId,
  DownloadStatus status,
  String? filePath,
  String? errorMessage,
});

typedef DownloadProgressUpdateEvent = ({
  String taskId,
  double progress,
  double networkSpeedMbPerSec,
  int expectedFileSize,
});

/// Pluggable background download engine abstraction supporting direct MP4/MKV,
/// HLS `.m3u8` offline playlists, subtitles, and deterministic headless testing.
abstract class PrisvaDownloadEngine {
  Future<void> initialize({
    required void Function(DownloadStatusUpdateEvent event) onStatus,
    required void Function(DownloadProgressUpdateEvent event) onProgress,
  });

  Future<bool> isOnWifi();

  Future<String> appSupportPath();

  Future<bool> enqueueVideo({
    required String taskId,
    required String title,
    required String url,
    required String format,
    required String relativeDirectory,
    required String filename,
    required Map<String, String> headers,
    required bool requiresWiFi,
  });

  Future<bool> enqueueSubtitle({
    required String taskId,
    required String url,
    required String relativeDirectory,
    required String filename,
    required Map<String, String> headers,
  });

  Future<bool> pause(String taskId);

  Future<bool> resume(String taskId);

  Future<bool> cancel(String taskId);

  Future<void> dispose();
}

/// Production download engine backed by `background_downloader` (Android WorkManager)
/// and its built-in pure-Dart HLS `.m3u8` handler (`HlsDownloadTask`).
class BackgroundDownloaderEngine implements PrisvaDownloadEngine {
  static const String _group = 'prisva_offline';

  bool _initialized = false;
  void Function(DownloadStatusUpdateEvent)? _onStatus;
  void Function(DownloadProgressUpdateEvent)? _onProgress;

  @override
  Future<void> initialize({
    required void Function(DownloadStatusUpdateEvent event) onStatus,
    required void Function(DownloadProgressUpdateEvent event) onProgress,
  }) async {
    _onStatus = onStatus;
    _onProgress = onProgress;
    if (_initialized) return;
    _initialized = true;

    try {
      await bd_hls.registerHlsLogicalTaskHandler();
      bd.FileDownloader()
          .configureNotificationForGroup(
            _group,
            running: const bd.TaskNotification(
              'Downloading {displayName}',
              '{progress} · {networkSpeed}',
            ),
            complete: const bd.TaskNotification(
              '{displayName}',
              'Saved for offline playback',
            ),
            paused: const bd.TaskNotification(
              '{displayName}',
              'Download paused',
            ),
            error: const bd.TaskNotification(
              'Download failed',
              '{displayName}',
            ),
            progressBar: true,
          )
          .registerCallbacks(
            group: _group,
            taskStatusCallback: _handleStatusUpdate,
            taskProgressCallback: _handleProgressUpdate,
          );
      await bd.FileDownloader().resumeFromBackground();
    } catch (e) {
      PrisvaLogger.error('Offline', 'Downloader init failed', e);
    }
  }

  Future<void> _handleStatusUpdate(bd.TaskStatusUpdate update) async {
    // Ignore secondary subtitle sidecar status notifications on the primary queue.
    if (update.task.taskId.startsWith('sub-')) return;
    final mapped = switch (update.status) {
      bd.TaskStatus.enqueued ||
      bd.TaskStatus.waitingToRetry => DownloadStatus.queued,
      bd.TaskStatus.running => DownloadStatus.downloading,
      bd.TaskStatus.complete => DownloadStatus.completed,
      bd.TaskStatus.paused => DownloadStatus.paused,
      bd.TaskStatus.failed || bd.TaskStatus.notFound => DownloadStatus.failed,
      bd.TaskStatus.canceled => DownloadStatus.paused,
    };
    String? filePath;
    if (mapped == DownloadStatus.completed) {
      try {
        filePath = await update.task.filePath();
      } catch (_) {}
    }
    _onStatus?.call((
      taskId: update.task.taskId,
      status: mapped,
      filePath: filePath,
      errorMessage: update.exception?.description,
    ));
  }

  void _handleProgressUpdate(bd.TaskProgressUpdate update) {
    if (update.task.taskId.startsWith('sub-')) return;
    final p = update.progress;
    if (p < 0 || p > 1.0) return;
    _onProgress?.call((
      taskId: update.task.taskId,
      progress: p,
      networkSpeedMbPerSec: update.networkSpeed,
      expectedFileSize: update.expectedFileSize,
    ));
  }

  @override
  Future<bool> isOnWifi() async {
    try {
      await bd.FileDownloader().ready;
      return bd.FileDownloader().isWiFi;
    } catch (_) {
      return true;
    }
  }

  @override
  Future<String> appSupportPath() async {
    final dir = await getApplicationSupportDirectory();
    return dir.path;
  }

  @override
  Future<bool> enqueueVideo({
    required String taskId,
    required String title,
    required String url,
    required String format,
    required String relativeDirectory,
    required String filename,
    required Map<String, String> headers,
    required bool requiresWiFi,
  }) async {
    final isHls = format.toLowerCase() == 'm3u8';
    final bd.Task task = isHls
        ? bd_hls.HlsDownloadTask.create(
            taskId: taskId,
            url: url,
            filename: filename,
            directory: relativeDirectory,
            baseDirectory: bd.BaseDirectory.applicationSupport,
            headers: headers.isEmpty ? null : headers,
            group: _group,
            requiresWiFi: requiresWiFi,
            retries: 2,
            allowPause: true,
            displayName: title,
            updates: bd.Updates.statusAndProgress,
            outputMode: bd_hls.HlsOutputMode.localPlaylist,
          ).task
        : bd.DownloadTask(
            taskId: taskId,
            url: url,
            filename: filename,
            directory: relativeDirectory,
            baseDirectory: bd.BaseDirectory.applicationSupport,
            headers: headers.isEmpty ? null : headers,
            group: _group,
            requiresWiFi: requiresWiFi,
            retries: 2,
            allowPause: true,
            displayName: title,
            updates: bd.Updates.statusAndProgress,
          );
    return bd.FileDownloader().enqueue(task);
  }

  @override
  Future<bool> enqueueSubtitle({
    required String taskId,
    required String url,
    required String relativeDirectory,
    required String filename,
    required Map<String, String> headers,
  }) async {
    final task = bd.DownloadTask(
      taskId: taskId,
      url: url,
      filename: filename,
      directory: relativeDirectory,
      baseDirectory: bd.BaseDirectory.applicationSupport,
      headers: headers.isEmpty ? null : headers,
      group: _group,
      retries: 1,
      updates: bd.Updates.none,
    );
    return bd.FileDownloader().enqueue(task);
  }

  @override
  Future<bool> pause(String taskId) async {
    final task = await bd.FileDownloader().taskForId(taskId);
    if (task == null) return false;
    return bd.FileDownloader().pause(task);
  }

  @override
  Future<bool> resume(String taskId) async {
    final task = await bd.FileDownloader().taskForId(taskId);
    if (task == null) return false;
    return bd.FileDownloader().resume(task);
  }

  @override
  Future<bool> cancel(String taskId) {
    return bd.FileDownloader().cancelTaskWithId(taskId);
  }

  @override
  Future<void> dispose() async {
    if (!_initialized) return;
    _initialized = false;
    bd.FileDownloader().unregisterCallbacks(group: _group);
    _onStatus = null;
    _onProgress = null;
  }
}

/// Deterministic in-memory download engine used in headless unit & widget tests.
class FakeDownloadEngine implements PrisvaDownloadEngine {
  FakeDownloadEngine({this.mockSupportPath, this.wifiConnected = true});

  final String? mockSupportPath;
  bool wifiConnected;

  void Function(DownloadStatusUpdateEvent event)? _onStatus;
  void Function(DownloadProgressUpdateEvent event)? _onProgress;

  final List<
    ({
      String taskId,
      String url,
      String format,
      String filename,
      bool requiresWiFi,
    })
  >
  enqueuedVideos = [];
  final List<({String taskId, String url, String filename})> enqueuedSubtitles =
      [];
  final List<String> pausedIds = [];
  final List<String> resumedIds = [];
  final List<String> canceledIds = [];
  Directory? _tempDir;

  @override
  Future<void> initialize({
    required void Function(DownloadStatusUpdateEvent event) onStatus,
    required void Function(DownloadProgressUpdateEvent event) onProgress,
  }) async {
    _onStatus = onStatus;
    _onProgress = onProgress;
  }

  @override
  Future<bool> isOnWifi() async => wifiConnected;

  @override
  Future<String> appSupportPath() async {
    if (mockSupportPath != null) return mockSupportPath!;
    _tempDir ??= Directory.systemTemp.createTempSync('prisva_dl_test_');
    return _tempDir!.path;
  }

  @override
  Future<bool> enqueueVideo({
    required String taskId,
    required String title,
    required String url,
    required String format,
    required String relativeDirectory,
    required String filename,
    required Map<String, String> headers,
    required bool requiresWiFi,
  }) async {
    enqueuedVideos.add((
      taskId: taskId,
      url: url,
      format: format,
      filename: filename,
      requiresWiFi: requiresWiFi,
    ));
    return true;
  }

  @override
  Future<bool> enqueueSubtitle({
    required String taskId,
    required String url,
    required String relativeDirectory,
    required String filename,
    required Map<String, String> headers,
  }) async {
    enqueuedSubtitles.add((taskId: taskId, url: url, filename: filename));
    return true;
  }

  void emitProgress(
    String taskId,
    double progress, {
    double networkSpeedMbPerSec = 4.5,
    int expectedFileSize = 1024 * 1024 * 400,
  }) {
    _onProgress?.call((
      taskId: taskId,
      progress: progress,
      networkSpeedMbPerSec: networkSpeedMbPerSec,
      expectedFileSize: expectedFileSize,
    ));
  }

  void emitStatus(
    String taskId,
    DownloadStatus status, {
    String? filePath,
    String? errorMessage,
  }) {
    _onStatus?.call((
      taskId: taskId,
      status: status,
      filePath: filePath,
      errorMessage: errorMessage,
    ));
  }

  @override
  Future<bool> pause(String taskId) async {
    pausedIds.add(taskId);
    return true;
  }

  @override
  Future<bool> resume(String taskId) async {
    resumedIds.add(taskId);
    return true;
  }

  @override
  Future<bool> cancel(String taskId) async {
    canceledIds.add(taskId);
    return true;
  }

  @override
  Future<void> dispose() async {
    _onStatus = null;
    _onProgress = null;
    try {
      if (_tempDir != null && _tempDir!.existsSync()) {
        _tempDir!.deleteSync(recursive: true);
      }
    } catch (_) {}
  }
}

final prisvaDownloadEngineProvider = Provider<PrisvaDownloadEngine>((ref) {
  final engine = BackgroundDownloaderEngine();
  ref.onDispose(() => unawaited(engine.dispose()));
  return engine;
});
