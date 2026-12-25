import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/core/widgets/profile_avatar_button.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/offline/local_player_launcher.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';

part 'widgets/offline_slivers.dart';
part 'widgets/offline_sheets.dart';
part 'widgets/offline_cards.dart';

/// Offline Downloads & Infuse-style Device Local Cinema Player Hub
/// aligned with `device_files_liquid_platinum/code.html`.
class OfflineScreen extends ConsumerStatefulWidget {
  const OfflineScreen({super.key});

  @override
  ConsumerState<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends ConsumerState<OfflineScreen> {
  final ScrollController _scrollController = ScrollController();
  int _segmentIndex = 0; // 0: Downloads, 1: Device Files
  String _fileFilter = 'All';
  bool _isMatchingArtwork = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  static const _fileFilters = ['All', 'Movies', 'Anime', 'MKV / 4K'];

  void _mutate(VoidCallback fn) {
    if (mounted) setState(fn);
  }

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
        key: const PageStorageKey<String>('prisva_offline_scroll'),
        controller: _scrollController,
        primary: false,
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
                          'Downloads',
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
                      SizedBox(width: tokens.gutterXs),
                      const ProfileAvatarButton(),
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
            _buildDownloadsSliver(
              context,
              tokens,
              controller,
              autoDelete,
              activeTasks,
              completedTasks,
              pausedTasks,
              bottomInset,
            )
          else
            _buildDeviceFilesSliver(
              context,
              tokens,
              state,
              controller,
              mediaAccess,
              filteredFiles,
              matchedCinema,
              otherLocalFiles,
              bottomInset,
            ),
        ],
      ),
    );
  }

  Widget _segmentTab(PrisvaTokens tokens, String label, int index) {
    final active = _segmentIndex == index;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _segmentIndex = index);
        },
        child: AnimatedContainer(
          duration: PrisvaMotion.resolveDuration(
            context,
            PrisvaMotion.stateShift,
          ),
          curve: PrisvaMotion.standardCurve,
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
}
