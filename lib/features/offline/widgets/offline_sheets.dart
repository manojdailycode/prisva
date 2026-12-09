part of '../offline_screen.dart';

extension _OfflineSheets on _OfflineScreenState {
  Future<void> _rematchAll(BuildContext context) async {
    _mutate(() => _isMatchingArtwork = true);
    final count = await ref
        .read(offlineControllerProvider.notifier)
        .rematchAllUnmatched();
    if (!mounted) return;
    _mutate(() => _isMatchingArtwork = false);
    if (!context.mounted) return;
    PrisvaToast.show(
      context,
      count > 0 ? 'Matched posters & metadata for $count local file(s).' : 'No new artwork matches found. Long-press a file to edit its title.',
      icon: count > 0 ? Icons.auto_awesome_rounded : Icons.info_outline_rounded,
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
      final pathStr = picked.path?.trim() ?? '';
      final fileUriStr = pathStr.isNotEmpty
          ? Uri.file(pathStr).toString()
          : picked.uri.toString();
      final savedFile = ref
          .read(offlineControllerProvider.notifier)
          .addLocalFile(
            path: pathStr.isNotEmpty ? pathStr : 'Device Storage',
            fileName: picked.name,
            sizeLabel: sizeLabel,
            fileUri: fileUriStr,
          );
      ref.invalidate(permissionsStatusProvider);
      if (!context.mounted) return;
      final overrideUri = pathStr.isNotEmpty
          ? Uri.file(pathStr)
          : (picked.uri.toString().isNotEmpty ? picked.uri : null);
      if (overrideUri != null) {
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

  Future<void> _playOfflineTitle(
    BuildContext context, {
    required String mediaId,
    DownloadTask? task,
  }) async {
    if (task != null &&
        task.localFilePath != null &&
        task.localFilePath!.isNotEmpty) {
      final controllerState = ref.read(offlineControllerProvider);
      final local =
          controllerState.localFiles
              .where((f) => f.id == 'offline-${task.id}')
              .firstOrNull ??
          LocalMediaFile(
            id: 'offline-${task.id}',
            fileName: task.title,
            folderLabel: task.localFilePath!,
            codecBadge: task.format.toUpperCase(),
            sizeLabel: task.sizeLabel,
            accentColors: task.accentColors,
            cleanTitle: task.title,
            year: task.year,
            category: task.category ?? 'Movie',
            fileUri: Uri.file(task.localFilePath!).toString(),
            posterUrl: task.posterUrl,
            backdropUrl: task.posterUrl,
            matchedMediaId: task.mediaId,
          );
      await LocalPlayerLauncher.openFile(context, local);
      return;
    }
    await context.push('/detail/$mediaId');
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
