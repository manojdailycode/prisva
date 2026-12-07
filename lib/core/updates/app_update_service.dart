import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/config/app_release_config.dart';
import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';

enum UpdateCheckStatus { idle, checking, upToDate, updateAvailable, error }

@immutable
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.latestTag,
    required this.releaseNotes,
    required this.releasePageUrl,
    this.apkDownloadUrl,
    this.apkFileName,
    this.apkSizeMb,
    this.publishedAt,
  });

  final String latestTag;
  final String releaseNotes;
  final String releasePageUrl;
  final String? apkDownloadUrl;
  final String? apkFileName;
  final double? apkSizeMb;
  final DateTime? publishedAt;
}

@immutable
class AppUpdateState {
  const AppUpdateState({
    this.status = UpdateCheckStatus.idle,
    this.info,
    this.message,
  });

  final UpdateCheckStatus status;
  final AppUpdateInfo? info;
  final String? message;

  AppUpdateState copyWith({
    UpdateCheckStatus? status,
    AppUpdateInfo? info,
    String? message,
    bool clearMessage = false,
  }) {
    return AppUpdateState(
      status: status ?? this.status,
      info: info ?? this.info,
      message: clearMessage ? null : (message ?? this.message),
    );
  }
}

/// Checks GitHub Releases API (`releases/latest`) for signed APK updates.
class AppUpdateService {
  AppUpdateService(this._client);

  final ResilientDioClient _client;

  Future<AppUpdateState> checkForUpdates({
    String currentVersion = AppReleaseConfig.appVersion,
  }) async {
    try {
      final apiUri = Uri.parse(AppReleaseConfig.latestReleaseApiUrl);
      final res = await _client.getJson(
        apiUri,
        headers: const {'Accept': 'application/vnd.github+json'},
      );

      final data = res.data;
      if (res.statusCode == 404 ||
          data is! Map<String, dynamic> ||
          data['message'] == 'Not Found') {
        return const AppUpdateState(
          status: UpdateCheckStatus.error,
          message:
              'No GitHub Release published yet. Push tag v1.0.1 to go live.',
        );
      }

      final parsed = parseReleasePayload(data);
      if (parsed == null) {
        return const AppUpdateState(
          status: UpdateCheckStatus.error,
          message: 'No GitHub release tag found yet.',
        );
      }

      final hasUpdate = isRemoteVersionNewer(currentVersion, parsed.latestTag);
      return AppUpdateState(
        status: hasUpdate
            ? UpdateCheckStatus.updateAvailable
            : UpdateCheckStatus.upToDate,
        info: parsed,
        message: hasUpdate
            ? 'New version ${parsed.latestTag} is ready to download.'
            : 'You are on the latest version (v$currentVersion).',
      );
    } catch (e) {
      PrisvaLogger.error('Updates', 'Update check unavailable', e);
      return const AppUpdateState(
        status: UpdateCheckStatus.error,
        message:
            'Could not reach GitHub Releases (repository may be offline or unpublished yet).',
      );
    }
  }

  @visibleForTesting
  static AppUpdateInfo? parseReleasePayload(Map<String, dynamic> data) {
    final tag = (data['tag_name'] ?? '').toString().trim();
    if (tag.isEmpty) return null;

    final rawHtmlUrl = (data['html_url'] ?? AppReleaseConfig.releasesPageUrl)
        .toString();
    final safeHtmlUrl =
        PrisvaSecurityGuard.validateExternalUrl(rawHtmlUrl)?.toString() ??
        AppReleaseConfig.releasesPageUrl;

    String? apkUrl;
    String? apkName;
    double? apkSizeMb;
    var bestPriority = -1;
    final assets = data['assets'] as List? ?? const [];
    for (final rawAsset in assets.whereType<Map<String, dynamic>>()) {
      final name = (rawAsset['name'] ?? '').toString();
      final lower = name.toLowerCase();
      if (!lower.endsWith('.apk')) continue;
      final dlUrl = (rawAsset['browser_download_url'] ?? '').toString();
      final validated = PrisvaSecurityGuard.validateExternalUrl(dlUrl);
      if (validated == null) continue;

      final priority = lower.contains('arm64-v8a')
          ? 4
          : (lower.contains('universal')
                ? 3
                : (lower.contains('armeabi-v7a') ? 2 : 1));
      if (priority > bestPriority) {
        bestPriority = priority;
        apkUrl = validated.toString();
        apkName = name;
        final sizeBytes = (rawAsset['size'] as num?)?.toDouble();
        apkSizeMb = (sizeBytes != null && sizeBytes > 0)
            ? sizeBytes / (1024 * 1024)
            : null;
      }
    }

    return AppUpdateInfo(
      latestTag: tag,
      releaseNotes: (data['body'] ?? '').toString().trim(),
      releasePageUrl: safeHtmlUrl,
      apkDownloadUrl: apkUrl,
      apkFileName: apkName,
      apkSizeMb: apkSizeMb,
      publishedAt: DateTime.tryParse(data['published_at']?.toString() ?? ''),
    );
  }

  /// Compares semantic versions like `'1.0.0'` vs `'v1.0.1'` cleanly.
  @visibleForTesting
  static bool isRemoteVersionNewer(String current, String remoteTag) {
    List<int> parseParts(String raw) {
      final cleaned = raw
          .trim()
          .replaceFirst(RegExp(r'^[vV]'), '')
          .split('-')
          .first;
      return cleaned
          .split('.')
          .map((part) => int.tryParse(part.trim()) ?? 0)
          .toList();
    }

    final cur = parseParts(current);
    final rem = parseParts(remoteTag);
    final maxLen = cur.length > rem.length ? cur.length : rem.length;
    for (var i = 0; i < maxLen; i++) {
      final c = i < cur.length ? cur[i] : 0;
      final r = i < rem.length ? rem[i] : 0;
      if (r > c) return true;
      if (r < c) return false;
    }
    return false;
  }
}

class AppUpdateController extends Notifier<AppUpdateState> {
  @override
  AppUpdateState build() => const AppUpdateState();

  Future<void> checkNow() async {
    state = state.copyWith(
      status: UpdateCheckStatus.checking,
      clearMessage: true,
    );
    state = await ref.read(appUpdateServiceProvider).checkForUpdates();
  }
}

final appUpdateServiceProvider = Provider<AppUpdateService>(
  (ref) => AppUpdateService(ref.read(resilientDioClientProvider)),
);

final appUpdateControllerProvider =
    NotifierProvider<AppUpdateController, AppUpdateState>(
      AppUpdateController.new,
    );
