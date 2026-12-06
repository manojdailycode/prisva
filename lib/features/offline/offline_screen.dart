import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/offline/local_player_launcher.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';

/// Offline Downloads & Infuse-style Device Local Cinema Player Hub
/// aligned with `device_files_liquid_platinum/code.html`.
class OfflineScreen extends ConsumerStatefulWidget {
  const OfflineScreen({super.key});

  @override
  ConsumerState<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends ConsumerState<OfflineScreen> {
  int _segmentIndex = 0; // 0: Downloads, 1: Device Files
  String _fileFilter = 'All';
  bool _isMatchingArtwork = false;

  static const _fileFilters = ['All', 'Movies', 'Anime', 'MKV / 4K'];

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final state = ref.watch(offlineControllerProvider);
    final controller = ref.read(offlineControllerProvider.notifier);
    final autoDelete = ref.watch(
      featureFlagsProvider.select((f) => f.autoDeleteWatched),
    );
    final mediaAccess = ref
        .watch(permissionsStatusProvider)
        .valueOrNull?[PrisvaPermissionScope.mediaStorage];
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final activeTasks = state.downloads
        .where(
          (d) =>
              d.status == DownloadStatus.downloading ||
              d.status == DownloadStatus.queued,
        )
        .toList();
    final completedTasks = state.downloads
        .where((d) => d.status == DownloadStatus.completed)
        .toList();
    final pausedTasks = state.downloads
        .where(
          (d) =>
              d.status == DownloadStatus.paused ||
              d.status == DownloadStatus.failed,
        )
        .toList();

    final filteredFiles = state.localFiles.where((f) {
      return switch (_fileFilter) {
        'Movies' => f.category == 'Movie' || f.category == 'Series',
        'Anime' => f.category == 'Anime',
        'MKV / 4K' =>
          f.codecBadge.toUpperCase().contains('MKV') ||
              f.codecBadge.toUpperCase().contains('4K'),
        _ => true,
      };
    }).toList();

    final matchedCinema = filteredFiles
        .where((f) => f.posterUrl != null && f.posterUrl!.isNotEmpty)
        .toList();
    final otherLocalFiles = filteredFiles
        .where((f) => f.posterUrl == null || f.posterUrl!.isEmpty)
        .toList();

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                tokens.gutterLg,
                topInset + tokens.gutterMd,
                tokens.gutterLg,
                tokens.gutterMd,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Offline',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.displayHero,
                        ),
                      ),
                      SizedBox(width: tokens.gutterSm),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 164),
                        child: MediaQuery(
                          data: MediaQuery.of(context).copyWith(
                            textScaler: PrisvaLayout.clampedChromeTextScaler(
                              context,
                            ),
                          ),
                          child: GestureDetector(
                            onTap: () => ref
                                .read(featureFlagsProvider.notifier)
                                .toggleAutoDeleteWatched(!autoDelete),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: tokens.gutterMd,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.surface,
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusPill,
                                ),
                                border: Border.all(
                                  color: autoDelete
                                      ? tokens.accentPrimary
                                      : tokens.borderHairline,
                                ),
                              ),
                              child: Text(
                                autoDelete
                                    ? 'Auto-Delete On'
                                    : 'Auto-Delete Off',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.badgeMicro.copyWith(
                                  color: autoDelete
                                      ? tokens.accentPrimary
                                      : tokens.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.gutterMd),
                  Container(
                    padding: EdgeInsets.all(tokens.gutterMd),
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(tokens.radiusCard),
                      border: Border.all(color: tokens.borderHairline),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${state.downloads.length} ${state.downloads.length == 1 ? 'Download' : 'Downloads'} · ${state.localFiles.length} ${state.localFiles.length == 1 ? 'Device File' : 'Device Files'}',
                                style: tokens.metaLabel.copyWith(
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.sd_storage_outlined,
                              size: 16,
                              color: tokens.textSecondary,
                            ),
                          ],
                        ),
                        SizedBox(height: tokens.gutterXs),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                          child: LinearProgressIndicator(
                            value:
                                (state.downloads.length +
                                        state.localFiles.length) ==
                                    0
                                ? 0.0
                                : ((state.downloads.length +
                                              state.localFiles.length) /
                                          10)
                                      .clamp(0.08, 1.0),
                            minHeight: 4,
                            backgroundColor: tokens.surfaceElevated,
                            color: tokens.accentPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: tokens.gutterMd),
                  MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: PrisvaLayout.clampedChromeTextScaler(context),
                    ),
                    child: GlassContainer(
                      borderRadius: BorderRadius.circular(tokens.radiusPill),
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        children: [
                          _segmentTab(tokens, 'Downloads', 0),
                          _segmentTab(tokens, 'Device Files', 1),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_segmentIndex == 0)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                tokens.gutterLg,
                tokens.gutterSm,
                tokens.gutterLg,
                bottomInset + 108,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (activeTasks.isNotEmpty) ...[
                    Text('Active Downloads', style: tokens.titleSection),
                    SizedBox(height: tokens.gutterMd),
                    ...activeTasks.map(
                      (task) => Padding(
                        padding: EdgeInsets.only(bottom: tokens.gutterMd),
                        child: Container(
                          padding: EdgeInsets.all(tokens.gutterMd),
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusCard,
                            ),
                            border: Border.all(color: tokens.borderHairline),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      tokens.radiusSm,
                                    ),
                                    child: SizedBox(
                                      width: 52,
                                      height: 52,
                                      child: PrisvaArtworkSurface(
                                        colors: task.accentColors,
                                        title: task.title,
                                        imageUrl: task.posterUrl,
                                        memCacheWidth: 240,
                                        showVignette: false,
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: tokens.gutterMd),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          task.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: tokens.titleCard,
                                        ),
                                        Text(
                                          '${task.subtitle} · ${task.speedLabel}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: tokens.metaLabel.copyWith(
                                            color: tokens.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      task.status == DownloadStatus.downloading
                                          ? Icons.pause_circle_outline_rounded
                                          : Icons.play_circle_outline_rounded,
                                      color: tokens.textPrimary,
                                    ),
                                    onPressed: () =>
                                        controller.togglePauseResume(task.id),
                                  ),
                                ],
                              ),
                              SizedBox(height: tokens.gutterSm),
                              LinearProgressIndicator(
                                value: task.progress,
                                minHeight: 3,
                                backgroundColor: tokens.surfaceElevated,
                                color: tokens.accentPrimary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: tokens.gutterMd),
                  ],
                  if (completedTasks.isNotEmpty) ...[
                    Text('Ready for Offline', style: tokens.titleSection),
                    SizedBox(height: tokens.gutterMd),
                    ...completedTasks.map(
                      (task) => Padding(
                        padding: EdgeInsets.only(bottom: tokens.gutterMd),
                        child: Container(
                          padding: EdgeInsets.all(tokens.gutterMd),
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusCard,
                            ),
                            border: Border.all(color: tokens.borderHairline),
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusSm,
                                ),
                                child: SizedBox(
                                  width: 48,
                                  height: 68,
                                  child: PrisvaArtworkSurface(
                                    colors: task.accentColors,
                                    title: task.title,
                                    imageUrl: task.posterUrl,
                                    memCacheWidth: 240,
                                    showVignette: false,
                                  ),
                                ),
                              ),
                              SizedBox(width: tokens.gutterMd),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      task.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tokens.titleCard,
                                    ),
                                    Text(
                                      task.subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tokens.metaLabel.copyWith(
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              GlassPillButton(
                                label: 'Play',
                                icon: Icons.play_arrow_rounded,
                                isPrimary: true,
                                minHeight: 38,
                                horizontalPadding: 14,
                                onTap: () => _playOfflineTitle(
                                  context,
                                  mediaId: task.mediaId,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: tokens.gutterMd),
                  ],
                  if (activeTasks.isEmpty &&
                      completedTasks.isEmpty &&
                      pausedTasks.isEmpty)
                    Padding(
                      padding: EdgeInsets.only(top: tokens.gutterXl),
                      child: GlassContainer(
                        padding: EdgeInsets.all(tokens.gutterXl),
                        child: Column(
                          children: [
                            Icon(
                              Icons.download_for_offline_outlined,
                              size: 36,
                              color: tokens.accentPrimary,
                            ),
                            SizedBox(height: tokens.gutterMd),
                            Text(
                              'No Offline Downloads Yet',
                              style: tokens.titleSection,
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: tokens.gutterXs),
                            Text(
                              'Switch to Device Files to play local .MKV / .MP4 videos right now, or add a streaming source in Sources.',
                              textAlign: TextAlign.center,
                              style: tokens.metaLabel.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (pausedTasks.isNotEmpty) ...[
                    Text('Paused Downloads', style: tokens.titleSection),
                    SizedBox(height: tokens.gutterMd),
                    ...pausedTasks.map(
                      (task) => Padding(
                        padding: EdgeInsets.only(bottom: tokens.gutterMd),
                        child: Container(
                          padding: EdgeInsets.all(tokens.gutterMd),
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusCard,
                            ),
                            border: Border.all(color: tokens.borderHairline),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  task.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.titleCard,
                                ),
                              ),
                              GlassPillButton(
                                label: 'Retry',
                                icon: Icons.refresh_rounded,
                                minHeight: 38,
                                horizontalPadding: 14,
                                onTap: () =>
                                    controller.togglePauseResume(task.id),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ]),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                tokens.gutterLg,
                tokens.gutterSm,
                tokens.gutterLg,
                bottomInset + 108,
              ),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  GlassPillButton(
                    label: '+ Open Video File (.mkv / .mp4)',
                    icon: Icons.video_file_outlined,
                    isPrimary: true,
                    onTap: () => _pickLocalVideo(context),
                  ),
                  if (mediaAccess == PrisvaPermissionAccess.permanentlyDenied ||
                      mediaAccess == PrisvaPermissionAccess.restricted) ...[
                    SizedBox(height: tokens.gutterSm),
                    Container(
                      padding: EdgeInsets.all(tokens.gutterMd),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(tokens.radiusCard),
                        border: Border.all(
                          color: tokens.warning.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.folder_off_outlined,
                            color: tokens.warning,
                            size: 20,
                          ),
                          SizedBox(width: tokens.gutterSm),
                          Expanded(
                            child: Text(
                              'Video storage permission is off in System Settings.',
                              style: tokens.metaLabel.copyWith(
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                          SizedBox(width: tokens.gutterSm),
                          GlassPillButton(
                            label: 'Settings',
                            minHeight: 36,
                            horizontalPadding: 12,
                            onTap: () async {
                              await ref
                                  .read(prisvaPermissionServiceProvider)
                                  .openSystemSettings();
                              ref.invalidate(permissionsStatusProvider);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (state.localFiles.isNotEmpty) ...[
                    SizedBox(height: tokens.gutterSm),
                    GlassPillButton(
                      label: _isMatchingArtwork
                          ? 'Matching Artwork...'
                          : 'Auto-Match Posters & Metadata',
                      icon: Icons.auto_awesome_outlined,
                      onTap: _isMatchingArtwork
                          ? () {}
                          : () => _rematchAll(context),
                    ),
                  ],
                  SizedBox(height: tokens.gutterMd),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _fileFilters.map((filter) {
                        final active = _fileFilter == filter;
                        return Padding(
                          padding: EdgeInsets.only(right: tokens.gutterSm),
                          child: GestureDetector(
                            onTap: () => setState(() => _fileFilter = filter),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 34),
                              padding: EdgeInsets.symmetric(
                                horizontal: tokens.gutterMd,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: active
                                    ? tokens.accentPrimary
                                    : tokens.surface,
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusPill,
                                ),
                                border: Border.all(
                                  color: active
                                      ? tokens.accentPrimary
                                      : tokens.borderHairline,
                                ),
                              ),
                              child: Text(
                                filter,
                                style: tokens.badgeMicro.copyWith(
                                  color: active
                                      ? tokens.onAccent
                                      : tokens.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  SizedBox(height: tokens.gutterLg),
                  if (matchedCinema.isNotEmpty) ...[
                    Text('Matched Local Cinema', style: tokens.titleSection),
                    SizedBox(height: tokens.gutterMd),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: matchedCinema.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: tokens.gutterMd,
                        mainAxisSpacing: tokens.gutterMd,
                        childAspectRatio: 0.56,
                      ),
                      itemBuilder: (context, index) {
                        final file = matchedCinema[index];
                        return _MatchedLocalPosterCard(
                          file: file,
                          onTap: () => LocalPlayerLauncher.openFile(context, file),
                          onMoreTap: () => _showFileDetailsSheet(context, file),
                        );
                      },
                    ),
                    SizedBox(height: tokens.gutterLg),
                  ],
                  Text(
                    matchedCinema.isEmpty ? 'Device Cinema Files' : 'Local Videos',
                    style: tokens.titleSection,
                  ),
                  SizedBox(height: tokens.gutterMd),
                  if (filteredFiles.isEmpty)
                    GlassContainer(
                      padding: EdgeInsets.all(tokens.gutterLg),
                      child: Text(
                        state.localFiles.isEmpty
                            ? 'Tap "+ Open Video File (.mkv / .mp4)" to import a local movie or anime episode.'
                            : 'No local files match $_fileFilter.',
                        textAlign: TextAlign.center,
                        style: tokens.metaLabel.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    )
                  else
                    ...(matchedCinema.isEmpty ? filteredFiles : otherLocalFiles)
                        .map(
                          (file) => Padding(
                            padding: EdgeInsets.only(bottom: tokens.gutterMd),
                            child: Dismissible(
                              key: ValueKey('local-file-${file.id}'),
                              direction: DismissDirection.endToStart,
                              onDismissed: (_) =>
                                  controller.removeLocalFile(file.id),
                              background: Container(
                                alignment: Alignment.centerRight,
                                padding: EdgeInsets.symmetric(
                                  horizontal: tokens.gutterLg,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.danger.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(
                                    tokens.radiusCard,
                                  ),
                                ),
                                child: Icon(
                                  Icons.delete_outline_rounded,
                                  color: tokens.danger,
                                ),
                              ),
                              child: Material(
                                color: tokens.surface,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    tokens.radiusCard,
                                  ),
                                  side: BorderSide(
                                    color: tokens.borderHairline,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () => LocalPlayerLauncher.openFile(
                                    context,
                                    file,
                                  ),
                                  onLongPress: () =>
                                      _showFileDetailsSheet(context, file),
                                  child: Padding(
                                    padding: EdgeInsets.all(tokens.gutterMd),
                                    child: Row(
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            tokens.radiusSm,
                                          ),
                                          child: SizedBox(
                                            width: 96,
                                            height: 54,
                                            child: PrisvaArtworkSurface(
                                              colors: file.accentColors,
                                              title: file.displayTitle,
                                              imageUrl:
                                                  file.backdropUrl ??
                                                  file.posterUrl,
                                              memCacheWidth: 320,
                                              showVignette: false,
                                              icon: Icons.movie_creation_outlined,
                                            ),
                                          ),
                                        ),
                                        SizedBox(width: tokens.gutterMd),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                file.year != null
                                                    ? '${file.displayTitle} (${file.year})'
                                                    : file.displayTitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: tokens.titleCard,
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                '${file.cleanFolderDisplay} · ${file.sizeLabel}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: tokens.metaLabel
                                                    .copyWith(
                                                      color: tokens.textSecondary,
                                                    ),
                                              ),
                                              const SizedBox(height: 4),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: tokens.surfaceElevated,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  border: Border.all(
                                                    color: tokens.borderHairline,
                                                  ),
                                                ),
                                                child: Text(
                                                  file.codecBadge,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: tokens.badgeMicro
                                                      .copyWith(
                                                        color:
                                                            tokens.textSecondary,
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          icon: Icon(
                                            Icons.more_horiz_rounded,
                                            color: tokens.textSecondary,
                                          ),
                                          tooltip: 'File details & actions',
                                          onPressed: () =>
                                              _showFileDetailsSheet(
                                                context,
                                                file,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _segmentTab(PrisvaTokens tokens, String label, int index) {
    final active = _segmentIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _segmentIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          constraints: const BoxConstraints(minHeight: 38),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? tokens.accentPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(tokens.radiusPill),
          ),
          child: Text(
            label,
            style: tokens.metaLabel.copyWith(
              color: active ? tokens.onAccent : tokens.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _rematchAll(BuildContext context) async {
    setState(() => _isMatchingArtwork = true);
    final count = await ref
        .read(offlineControllerProvider.notifier)
        .rematchAllUnmatched();
    if (!mounted) return;
    setState(() => _isMatchingArtwork = false);
    if (!context.mounted) return;
    PrisvaToast.show(
      context,
      count > 0
          ? 'Matched posters & metadata for $count local file(s).'
          : 'No new artwork matches found. Long-press a file to edit its title.',
      icon: count > 0
          ? Icons.auto_awesome_rounded
          : Icons.info_outline_rounded,
    );
  }

  Future<void> _pickLocalVideo(BuildContext context) async {
    final allowed = await ref
        .read(prisvaPermissionServiceProvider)
        .ensurePermission(context, PrisvaPermissionScope.mediaStorage);
    if (!allowed || !context.mounted) return;
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['mkv', 'mp4', 'mov', 'avi', 'webm'],
      );
      if (picked == null) return;
      final byteLen = picked.lengthSync() ?? (await picked.length()) ?? 0;
      final sizeLabel = byteLen > 0
          ? '${(byteLen / (1024 * 1024)).toStringAsFixed(1)} MB'
          : 'Local Video';
      final savedFile = ref
          .read(offlineControllerProvider.notifier)
          .addLocalFile(
            path: picked.path ?? 'Device Storage',
            fileName: picked.name,
            sizeLabel: sizeLabel,
            fileUri: picked.path ?? picked.uri.toString(),
          );
      ref.invalidate(permissionsStatusProvider);
      if (!context.mounted) return;
      final overrideUri = picked.uri.toString().isNotEmpty
          ? picked.uri
          : (picked.path != null ? Uri.file(picked.path!) : null);
      if (picked.path != null || overrideUri != null) {
        await LocalPlayerLauncher.openFile(
          context,
          savedFile,
          overrideUri: overrideUri,
        );
      }
    } catch (_) {
      // Headless tests may omit file picker platform channel.
    }
  }

  void _playOfflineTitle(
    BuildContext context, {
    required String mediaId,
  }) {
    context.push('/detail/$mediaId');
  }

  void _showFileDetailsSheet(BuildContext context, LocalMediaFile file) {
    final tokens = context.tokens;
    final controller = ref.read(offlineControllerProvider.notifier);

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: tokens.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusSheet),
        ),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterMd,
            tokens.gutterLg,
            tokens.gutterLg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.borderHairline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              SizedBox(height: tokens.gutterMd),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                    child: SizedBox(
                      width: 56,
                      height: 82,
                      child: PrisvaArtworkSurface(
                        colors: file.accentColors,
                        title: file.displayTitle,
                        imageUrl: file.posterUrl ?? file.backdropUrl,
                        memCacheWidth: 240,
                        showVignette: false,
                        icon: Icons.movie_creation_outlined,
                      ),
                    ),
                  ),
                  SizedBox(width: tokens.gutterMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          file.year != null
                              ? '${file.displayTitle} (${file.year})'
                              : file.displayTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.titleSection,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          file.fileName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.badgeMicro.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: tokens.gutterMd),
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(tokens.gutterMd),
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(tokens.radiusCard),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DetailInfoRow(
                      label: 'Location',
                      value: file.cleanFolderDisplay,
                    ),
                    const SizedBox(height: 6),
                    _DetailInfoRow(label: 'Format', value: file.codecBadge),
                    const SizedBox(height: 6),
                    _DetailInfoRow(label: 'File Size', value: file.sizeLabel),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            file.folderLabel,
                            style: tokens.badgeMicro.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.copy_rounded,
                            size: 18,
                            color: tokens.accentPrimary,
                          ),
                          tooltip: 'Copy full path',
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: file.folderLabel),
                            );
                            Navigator.of(sheetCtx).pop();
                            PrisvaToast.show(
                              context,
                              'Copied file path to clipboard.',
                              icon: Icons.copy_rounded,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(height: tokens.gutterMd),
              Material(
                type: MaterialType.transparency,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.play_circle_filled_rounded,
                        color: tokens.accentPrimary,
                      ),
                      title: Text(
                        'Play in Prisva Cinema Player',
                        style: tokens.titleCard,
                      ),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        LocalPlayerLauncher.openFile(context, file);
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.auto_fix_high_rounded,
                        color: tokens.textPrimary,
                      ),
                      title: Text(
                        'Edit Title & Re-Match Poster',
                        style: tokens.titleCard,
                      ),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _promptRenameAndRematch(context, file);
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.open_in_new_rounded,
                        color: tokens.textPrimary,
                      ),
                      title: Text(
                        'Open in External Player (VLC / MX)',
                        style: tokens.titleCard,
                      ),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        LocalPlayerLauncher.openExternal(context, file);
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.delete_outline_rounded,
                        color: tokens.danger,
                      ),
                      title: Text(
                        'Remove from Device Files',
                        style: tokens.titleCard.copyWith(color: tokens.danger),
                      ),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        controller.removeLocalFile(file.id);
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _promptRenameAndRematch(
    BuildContext context,
    LocalMediaFile file,
  ) async {
    final tokens = context.tokens;
    final updatedTitle = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: tokens.scrimTop,
      builder: (_) => _RenameLocalTitleSheet(initialTitle: file.displayTitle),
    );
    if (updatedTitle == null || updatedTitle.isEmpty || !context.mounted) {
      return;
    }

    final notifier = ref.read(offlineControllerProvider.notifier);
    notifier.renameLocalFile(file.id, updatedTitle);
    final matched = await notifier.rematchSingleFile(
      file.id,
      overrideTitle: updatedTitle,
    );
    if (!context.mounted) return;
    PrisvaToast.show(
      context,
      matched
          ? 'Matched poster & details for "$updatedTitle".'
          : 'Updated title to "$updatedTitle". Add a TMDB key in Sources for posters.',
      icon: matched ? Icons.auto_awesome_rounded : Icons.edit_outlined,
    );
  }
}

class _MatchedLocalPosterCard extends StatelessWidget {
  const _MatchedLocalPosterCard({
    required this.file,
    required this.onTap,
    required this.onMoreTap,
  });

  final LocalMediaFile file;
  final VoidCallback onTap;
  final VoidCallback onMoreTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onMoreTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PrisvaArtworkSurface(
                    colors: file.accentColors,
                    title: file.displayTitle,
                    imageUrl: file.posterUrl ?? file.backdropUrl,
                    memCacheWidth: 420,
                    showVignette: true,
                  ),
                  Positioned(
                    top: tokens.gutterXs,
                    left: tokens.gutterXs,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xBD141418),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        file.sizeLabel,
                        style: tokens.badgeMicro.copyWith(
                          color: tokens.heroTextPrimary,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: tokens.gutterXs,
                    right: tokens.gutterXs,
                    child: GestureDetector(
                      onTap: onMoreTap,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xBD141418),
                        ),
                        child: Icon(
                          Icons.more_horiz_rounded,
                          size: 16,
                          color: tokens.heroTextPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            file.year != null
                ? '${file.displayTitle} (${file.year})'
                : file.displayTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.titleCard,
          ),
          const SizedBox(height: 2),
          Text(
            file.codecBadge,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.badgeMicro.copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _DetailInfoRow extends StatelessWidget {
  const _DetailInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: tokens.badgeMicro.copyWith(color: tokens.textSecondary),
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.metaLabel.copyWith(color: tokens.textPrimary),
          ),
        ),
      ],
    );
  }
}

class _RenameLocalTitleSheet extends StatefulWidget {
  const _RenameLocalTitleSheet({required this.initialTitle});

  final String initialTitle;

  @override
  State<_RenameLocalTitleSheet> createState() => _RenameLocalTitleSheetState();
}

class _RenameLocalTitleSheetState extends State<_RenameLocalTitleSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialTitle);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomInset =
        MediaQuery.viewInsetsOf(context).bottom +
        MediaQuery.paddingOf(context).bottom;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: GlassContainer(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(tokens.radiusHero),
          ),
          fillColor: tokens.surfaceElevated.withValues(
            alpha: tokens.isDark ? 0.94 : 0.97,
          ),
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterMd,
            tokens.gutterLg,
            tokens.gutterLg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: EdgeInsets.only(bottom: tokens.gutterMd),
                  decoration: BoxDecoration(
                    color: tokens.textMuted.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(tokens.radiusPill),
                  ),
                ),
              ),
              Text('Match Movie or Anime Title', style: tokens.titleSection),
              SizedBox(height: tokens.gutterXs),
              Text(
                'Clean up the filename to fetch the exact poster and details.',
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
              SizedBox(height: tokens.gutterMd),
              TextField(
                controller: _controller,
                autofocus: true,
                style: tokens.bodyPrimary,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Clean Title',
                  hintText: 'e.g. Ghost Train',
                ),
                onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
              ),
              SizedBox(height: tokens.gutterLg),
              Row(
                children: [
                  Expanded(
                    child: GlassPillButton(
                      label: 'Cancel',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                  SizedBox(width: tokens.gutterMd),
                  Expanded(
                    child: GlassPillButton(
                      label: 'Save & Match',
                      icon: Icons.auto_awesome_rounded,
                      isPrimary: true,
                      onTap: () =>
                          Navigator.of(context).pop(_controller.text.trim()),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
