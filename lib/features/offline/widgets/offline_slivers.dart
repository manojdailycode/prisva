part of '../offline_screen.dart';

extension _OfflineSlivers on _OfflineScreenState {
  Widget _buildDownloadsSliver(
    BuildContext context,
    PrisvaTokens tokens,
    OfflineController controller,
    bool autoDelete,
    List<DownloadTask> activeTasks,
    List<DownloadTask> completedTasks,
    List<DownloadTask> pausedTasks,
    double bottomInset,
  ) {
    return SliverPadding(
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
            ...activeTasks.asMap().entries.map((entry) {
              final task = entry.value;
              return PrisvaStaggerEntrance(
                index: entry.key,
                child: Padding(
                  padding: EdgeInsets.only(bottom: tokens.gutterMd),
                  child: Container(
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
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                    ? CupertinoIcons.pause_circle
                                    : CupertinoIcons.play_circle,
                                color: tokens.textPrimary,
                              ),
                              tooltip: task.status == DownloadStatus.downloading
                                  ? 'Pause'
                                  : 'Resume',
                              onPressed: () =>
                                  controller.togglePauseResume(task.id),
                            ),
                            IconButton(
                              icon: Icon(
                                CupertinoIcons.xmark,
                                size: 18,
                                color: tokens.textSecondary,
                              ),
                              tooltip: 'Cancel download',
                              onPressed: () =>
                                  controller.cancelOrDeleteDownload(task.id),
                            ),
                          ],
                        ),
                        SizedBox(height: tokens.gutterSm),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                          child: LinearProgressIndicator(
                            value: task.progress,
                            minHeight: 3.5,
                            backgroundColor: tokens.surfaceElevated,
                            color: tokens.accentPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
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
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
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
                        icon: CupertinoIcons.play_fill,
                        isPrimary: true,
                        minHeight: 38,
                        horizontalPadding: 14,
                        onTap: () => _playOfflineTitle(
                          context,
                          mediaId: task.mediaId,
                          task: task,
                        ),
                      ),
                      SizedBox(width: tokens.gutterXs),
                      IconButton(
                        icon: Icon(
                          CupertinoIcons.trash,
                          size: 20,
                          color: tokens.textSecondary,
                        ),
                        tooltip: 'Delete download',
                        onPressed: () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Delete Offline Download?'),
                              content: Text(
                                'Remove "${task.title}" from offline storage on this device?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(false),
                                  child: const Text('Cancel'),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(true),
                                  child: Text(
                                    'Delete',
                                    style: TextStyle(color: tokens.danger),
                                  ),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true) {
                            await controller.cancelOrDeleteDownload(task.id);
                          }
                        },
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
                      CupertinoIcons.arrow_down_circle,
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
                    SizedBox(height: tokens.gutterLg),
                    GlassPillButton(
                      label: 'Browse Device Files',
                      icon: CupertinoIcons.folder_open,
                      isPrimary: true,
                      onTap: () => _mutate(() => _segmentIndex = 1),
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
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Row(
                    children: [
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
                              task.speedLabel,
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
                        label: 'Retry',
                        icon: Icons.refresh_rounded,
                        minHeight: 38,
                        horizontalPadding: 14,
                        onTap: () => controller.togglePauseResume(task.id),
                      ),
                      SizedBox(width: tokens.gutterXs),
                      IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          color: tokens.textSecondary,
                        ),
                        tooltip: 'Remove download',
                        onPressed: () =>
                            controller.cancelOrDeleteDownload(task.id),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _buildDeviceFilesSliver(
    BuildContext context,
    PrisvaTokens tokens,
    OfflineState state,
    OfflineController controller,
    PrisvaPermissionAccess? mediaAccess,
    List<LocalMediaFile> filteredFiles,
    List<LocalMediaFile> matchedCinema,
    List<LocalMediaFile> otherLocalFiles,
    double bottomInset,
  ) {
    return SliverPadding(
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
            icon: CupertinoIcons.film,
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
              onTap: _isMatchingArtwork ? () {} : () => _rematchAll(context),
            ),
          ],
          SizedBox(height: tokens.gutterMd),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _OfflineScreenState._fileFilters.map((filter) {
                final active = _fileFilter == filter;
                return Padding(
                  padding: EdgeInsets.only(right: tokens.gutterSm),
                  child: GestureDetector(
                    onTap: () => _mutate(() => _fileFilter = filter),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 34),
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.gutterMd,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: active ? tokens.accentPrimary : tokens.surface,
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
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
              primary: false,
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
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
            )
          else
            ...(matchedCinema.isEmpty ? filteredFiles : otherLocalFiles).map(
              (file) => Padding(
                padding: EdgeInsets.only(bottom: tokens.gutterMd),
                child: Dismissible(
                  key: ValueKey('local-file-${file.id}'),
                  direction: DismissDirection.endToStart,
                  onDismissed: (_) => controller.removeLocalFile(file.id),
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: EdgeInsets.symmetric(horizontal: tokens.gutterLg),
                    decoration: BoxDecoration(
                      color: tokens.danger.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(tokens.radiusCard),
                    ),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      color: tokens.danger,
                    ),
                  ),
                  child: Material(
                    color: tokens.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tokens.radiusCard),
                      side: BorderSide(color: tokens.borderHairline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => LocalPlayerLauncher.openFile(context, file),
                      onLongPress: () => _showFileDetailsSheet(context, file),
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
                                  imageUrl: file.backdropUrl ?? file.posterUrl,
                                  memCacheWidth: 320,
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
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tokens.titleCard,
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${file.cleanFolderDisplay} · ${file.sizeLabel}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tokens.metaLabel.copyWith(
                                      color: tokens.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.surfaceElevated,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: tokens.borderHairline,
                                      ),
                                    ),
                                    child: Text(
                                      file.codecBadge,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tokens.badgeMicro.copyWith(
                                        color: tokens.textSecondary,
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
                                  _showFileDetailsSheet(context, file),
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
    );
  }
}
