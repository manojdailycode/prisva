import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/offline/loopback_header_proxy.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/player/adaptive_player_screen.dart';

/// Shared helper to launch [AdaptivePlayerScreen] on the **root navigator**
/// and safely open external video players (VLC / MX Player) via Android
/// `FileProvider` (`content://`) so local `.mkv`/`.mp4` files never trigger
/// `FileUriExposedException`.
class LocalPlayerLauncher {
  static const MethodChannel _externalPlayerChannel = MethodChannel(
    'com.prisva.prisva/external_player',
  );

  static Future<bool> canOpenExternalPlayer() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return true;
    }
    try {
      final supported = await _externalPlayerChannel.invokeMethod<bool>(
        'canOpenExternalVideo',
      );
      return supported ?? false;
    } catch (_) {
      return true;
    }
  }

  static Future<void> openFile(
    BuildContext context,
    LocalMediaFile file, {
    Uri? overrideUri,
  }) async {
    final playableUri = overrideUri ?? file.resolvePlayableUri();
    final localItem = MediaItem(
      id: 'local-${file.id}',
      title: file.displayTitle,
      type: MediaType.local,
      year: file.year ?? DateTime.now().year,
      rating: 0,
      genres: [file.category, 'Local Video'],
      qualityBadge: file.codecBadge,
      accentColors: file.accentColors,
      posterUrl: file.posterUrl,
      backdropUrl: file.backdropUrl ?? file.posterUrl,
    );
    final bundle = MediaDetailBundle(
      item: localItem,
      techSummary: '${file.codecBadge} · ${file.sizeLabel}',
    );

    Duration? resumePos;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      resumePos = container
          .read(libraryControllerProvider.notifier)
          .resumePositionFor(localItem.id);
    } catch (_) {}

    final sidecarSubs = await _findSidecarSubtitles(playableUri);
    if (!context.mounted) return;

    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => AdaptivePlayerScreen(
          request: PlayerLaunchRequest(
            mode: PlayerMode.local,
            item: localItem,
            title: file.displayTitle,
            episodeLabel: file.year != null ? '${file.year}' : null,
            bundle: bundle,
            localFileUri: playableUri,
            externalSubtitles: sidecarSubs,
            initialPosition: resumePos,
          ),
        ),
      ),
    );
  }

  static Future<void> pickAndOpenLocalFile(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final allowed = await ref
        .read(prisvaPermissionServiceProvider)
        .ensurePermission(context, PrisvaPermissionScope.mediaStorage);
    if (!allowed || !context.mounted) return;

    PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['mkv', 'mp4', 'mov', 'avi', 'webm'],
      );
    } on MissingPluginException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File selection is unavailable here.')),
        );
      }
      return;
    } on PlatformException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.message ?? 'Could not open the device file picker.',
            ),
          ),
        );
      }
      return;
    } on UnimplementedError {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File selection is unavailable here.')),
        );
      }
      return;
    }

    if (picked == null || !context.mounted) return;
    final byteLen = picked.lengthSync() ?? (await picked.length()) ?? 0;
    if (!context.mounted) return;
    final sizeLabel = byteLen > 0
        ? '${(byteLen / (1024 * 1024)).toStringAsFixed(1)} MB'
        : 'Local Video';
    final path = picked.path?.trim() ?? '';
    final Uri fileUri;
    if (path.isNotEmpty) {
      fileUri = Uri.file(path);
    } else if (picked.uri.toString().isNotEmpty) {
      fileUri = picked.uri;
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The selected video has no playable path.'),
        ),
      );
      return;
    }

    final savedFile = ref
        .read(offlineControllerProvider.notifier)
        .addLocalFile(
          path: path.isNotEmpty ? path : 'Device Storage',
          fileName: picked.name,
          sizeLabel: sizeLabel,
          fileUri: fileUri.toString(),
        );
    ref.invalidate(permissionsStatusProvider);
    await openFile(context, savedFile, overrideUri: fileUri);
  }

  static Future<List<SubtitleOption>> _findSidecarSubtitles(
    Uri? mediaUri,
  ) async {
    if (mediaUri == null || mediaUri.scheme.toLowerCase() != 'file') {
      return const [];
    }
    try {
      final file = File(mediaUri.toFilePath());
      final dir = file.parent;
      if (!await dir.exists()) return const [];
      final baseName = file.uri.pathSegments.last.replaceAll(
        RegExp(r'\.[^.]+$'),
        '',
      );
      final isDownloadDir = dir.path.toLowerCase().contains('downloads');
      final subs = <SubtitleOption>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final lower = entity.path.toLowerCase();
        if (!lower.endsWith('.srt') &&
            !lower.endsWith('.ass') &&
            !lower.endsWith('.vtt')) {
          continue;
        }
        final subName = entity.uri.pathSegments.last;
        if (!isDownloadDir &&
            baseName.isNotEmpty &&
            !subName.toLowerCase().startsWith(baseName.toLowerCase())) {
          continue;
        }
        subs.add(
          SubtitleOption(
            id: 'sidecar-${subs.length}',
            label: subName,
            languageCode: 'und',
            url: entity.path,
          ),
        );
      }
      return subs;
    } catch (_) {
      return const [];
    }
  }

  static Future<void> openLocalByMediaId(
    BuildContext context,
    WidgetRef ref, {
    required String mediaId,
  }) async {
    final file = ref
        .read(offlineControllerProvider.notifier)
        .findByMediaId(mediaId);
    if (file == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Local video entry not found. Re-open it from Offline → Device Files.',
          ),
        ),
      );
      return;
    }
    await openFile(context, file);
  }

  static Future<void> openExternal(
    BuildContext context,
    LocalMediaFile file,
  ) async {
    final rawPathOrUri =
        file.resolvePlayableUri()?.toString() ?? file.folderLabel;
    await openExternalUriString(
      context,
      rawPathOrUri,
      title: file.displayTitle,
    );
  }

  static Future<void> openExternalUriString(
    BuildContext context,
    String rawUriOrPath, {
    String title = 'Prisva Video',
    Map<String, String> headers = const {},
    bool allowLocalNetwork = false,
  }) async {
    var target = rawUriOrPath.trim();
    if (target.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No valid file path or stream URL available for VLC.',
            ),
          ),
        );
      }
      return;
    }

    if (headers.isNotEmpty &&
        (target.startsWith('http://') || target.startsWith('https://'))) {
      final parsedUpstream = PrisvaSecurityGuard.validateMediaUri(
        target,
        allowLocalNetwork: allowLocalNetwork,
      );
      if (parsedUpstream == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Blocked unsafe external stream URL.'),
            ),
          );
        }
        return;
      }
      final proxy = await LoopbackHeaderProxy.start(
        targetUri: parsedUpstream,
        headers: headers,
        allowLocalNetwork: allowLocalNetwork,
      );
      if (proxy != null) {
        target = proxy.entryUri.toString();
      }
    } else if (target.startsWith('http://') || target.startsWith('https://')) {
      final parsed = PrisvaSecurityGuard.validateMediaUri(
        target,
        allowLocalNetwork: allowLocalNetwork,
      );
      if (parsed == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Blocked unsafe external stream URL.'),
            ),
          );
        }
        return;
      }
      target = parsed.toString();
    }

    var launched = false;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final ok = await _externalPlayerChannel.invokeMethod<bool>(
          'openExternalVideo',
          <String, String>{'uri': target, 'title': title},
        );
        launched = ok ?? false;
      } on MissingPluginException {
        launched = false;
      } on PlatformException {
        launched = false;
      }
    }

    if (!launched &&
        (target.startsWith('http://') || target.startsWith('https://'))) {
      final parsed = Uri.tryParse(target);
      if (parsed != null) {
        try {
          launched = await launchUrl(
            parsed,
            mode: LaunchMode.externalApplication,
          );
        } on PlatformException {
          launched = false;
        }
      }
    }

    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No external video player (VLC / MX Player) could open this media.',
          ),
        ),
      );
    }
  }

  /// Launches an external torrent client cleanly for explicit `magnet:` links.
  static Future<void> openMagnetIntent(
    BuildContext context,
    String rawMagnetUri,
  ) async {
    final safeMagnet = PrisvaSecurityGuard.validateMagnetUri(rawMagnetUri);
    if (safeMagnet == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Invalid or unsupported magnet link.')),
        );
      }
      return;
    }

    var launched = false;
    try {
      launched = await launchUrl(
        safeMagnet,
        mode: LaunchMode.externalApplication,
      );
    } on PlatformException {
      launched = false;
    }

    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'No torrent app installed — try Flud or LibreTorrent.',
          ),
          action: SnackBarAction(
            label: 'Copy Magnet',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: safeMagnet.toString()));
            },
          ),
        ),
      );
    }
  }
}
