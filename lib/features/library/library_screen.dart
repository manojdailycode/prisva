import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/firebase/prisva_firebase_service.dart';
import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/profile_avatar_button.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/detail_action_sheets.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/offline/local_player_launcher.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

/// Library & Chronological Watch History screen aligned with `library_liquid_platinum/code.html`.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final ScrollController _scrollController = ScrollController();
  int _tabIndex = 0; // 0: Watching, 1: Planning, 2: Completed, 3: History
  MediaType _typeFilter = MediaType.all;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  static const _tabs = ['Watching', 'Planning', 'Completed', 'History'];
  static const _types = [
    (type: MediaType.all, label: 'All'),
    (type: MediaType.movie, label: 'Movies'),
    (type: MediaType.series, label: 'Series'),
    (type: MediaType.anime, label: 'Anime'),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final libState = ref.watch(libraryControllerProvider);
    final account = ref.watch(accountSessionProvider);
    final pendingSyncRetry = ref.watch(cloudSyncPendingRetryProvider);
    final incognito = ref.watch(
      featureFlagsProvider.select((f) => f.incognitoMode),
    );
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          final columns = PrisvaLayout.posterColumns(maxWidth);

          final targetStatus = _tabIndex == 0
              ? LibraryStatus.watching
              : (_tabIndex == 1
                    ? LibraryStatus.planning
                    : LibraryStatus.completed);

          final gridEntries = libState.entries.where((e) {
            if (e.status != targetStatus) return false;
            if (_typeFilter != MediaType.all && e.item.type != _typeFilter) {
              return false;
            }
            return true;
          }).toList();

          final historyList = libState.history.where((h) {
            if (_typeFilter != MediaType.all && h.type != _typeFilter) {
              return false;
            }
            return true;
          }).toList();

          return CustomScrollView(
            key: const PageStorageKey<String>('prisva_library_scroll'),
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
                              'Library',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.displayHero,
                            ),
                          ),
                          SizedBox(width: tokens.gutterSm),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 152),
                            child: MediaQuery(
                              data: MediaQuery.of(context).copyWith(
                                textScaler:
                                    PrisvaLayout.clampedChromeTextScaler(
                                      context,
                                    ),
                              ),
                              child: GestureDetector(
                                onTap: () => context.push(
                                  account.isSignedIn
                                      ? '/account-sync'
                                      : '/signin',
                                ),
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
                                      color: tokens.borderHairline,
                                    ),
                                  ),
                                  child: Text(
                                    !account.isSignedIn
                                        ? 'Local · Cloud'
                                        : ((pendingSyncRetry ||
                                                  account.lastSyncedLabel ==
                                                      'Sync Retry Needed')
                                              ? 'Sync Retry'
                                              : (account.lastSyncedLabel ==
                                                        'Syncing…'
                                                    ? 'Syncing…'
                                                    : 'Cloud Synced ✓')),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tokens.badgeMicro.copyWith(
                                      color: !account.isSignedIn
                                          ? tokens.textSecondary
                                          : ((pendingSyncRetry ||
                                                    account.lastSyncedLabel ==
                                                        'Sync Retry Needed')
                                                ? tokens.warning
                                                : tokens.success),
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
                      MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          textScaler: PrisvaLayout.clampedChromeTextScaler(
                            context,
                          ),
                        ),
                        child: GlassContainer(
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                          padding: const EdgeInsets.all(4),
                          child: Row(
                            children: List.generate(_tabs.length, (i) {
                              final active = _tabIndex == i;
                              return Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() => _tabIndex = i);
                                  },
                                  child: AnimatedContainer(
                                    duration: PrisvaMotion.resolveDuration(
                                      context,
                                      PrisvaMotion.stateShift,
                                    ),
                                    curve: PrisvaMotion.standardCurve,
                                    constraints: const BoxConstraints(
                                      minHeight: 44,
                                    ),
                                    alignment: Alignment.center,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? tokens.accentPrimary
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(
                                        tokens.radiusPill,
                                      ),
                                    ),
                                    child: Text(
                                      _tabs[i],
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tokens.badgeMicro.copyWith(
                                        color: active
                                            ? tokens.onAccent
                                            : tokens.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                      ),
                      SizedBox(height: tokens.gutterMd),
                      MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          textScaler: PrisvaLayout.clampedChromeTextScaler(
                            context,
                          ),
                        ),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _types.map((t) {
                              final active = _typeFilter == t.type;
                              return Padding(
                                padding: EdgeInsets.only(
                                  right: tokens.gutterSm,
                                ),
                                child: GestureDetector(
                                  onTap: () =>
                                      setState(() => _typeFilter = t.type),
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minHeight: 34,
                                    ),
                                    padding: EdgeInsets.symmetric(
                                      horizontal: tokens.gutterMd,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? tokens.surfaceElevated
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
                                      t.label,
                                      style: tokens.badgeMicro.copyWith(
                                        color: active
                                            ? tokens.textPrimary
                                            : tokens.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_tabIndex == 3) ...[
                if (incognito)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      0,
                      tokens.gutterLg,
                      tokens.gutterMd,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Container(
                        padding: EdgeInsets.all(tokens.gutterMd),
                        decoration: BoxDecoration(
                          color: tokens.warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(
                            tokens.radiusCard,
                          ),
                          border: Border.all(
                            color: tokens.warning.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              CupertinoIcons.eye_slash,
                              color: tokens.warning,
                            ),
                            SizedBox(width: tokens.gutterSm),
                            Expanded(
                              child: Text(
                                'Incognito Active · New watch history is paused',
                                style: tokens.metaLabel.copyWith(
                                  color: tokens.warning,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (historyList.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _emptyState(
                      tokens,
                      'No Watch History Yet',
                      'Titles you start watching will appear chronologically here.',
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      0,
                      tokens.gutterLg,
                      bottomInset + 108,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        if (index == historyList.length) {
                          return Center(
                            child: TextButton(
                              onPressed: () async {
                                final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Clear Watch History?'),
                                    content: const Text(
                                      'This will remove all chronological watch progress from this device.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(false),
                                        child: const Text('Cancel'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(true),
                                        child: Text(
                                          'Clear',
                                          style: TextStyle(
                                            color: tokens.danger,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirmed == true && context.mounted) {
                                  ref
                                      .read(libraryControllerProvider.notifier)
                                      .clearHistory();
                                }
                              },
                              child: Text(
                                'Clear Watch History',
                                style: tokens.metaLabel.copyWith(
                                  color: tokens.danger,
                                ),
                              ),
                            ),
                          );
                        }
                        final h = historyList[index];
                        return Padding(
                          padding: EdgeInsets.only(bottom: tokens.gutterMd),
                          child: Dismissible(
                            key: ValueKey('hist-${h.id}'),
                            direction: DismissDirection.endToStart,
                            onDismissed: (_) => ref
                                .read(libraryControllerProvider.notifier)
                                .removeHistoryEntry(h.id),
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
                            child: _HistoryRowCard(
                              entry: h,
                              onTap: () {
                                if (h.mediaId.startsWith('local-')) {
                                  LocalPlayerLauncher.openLocalByMediaId(
                                    context,
                                    ref,
                                    mediaId: h.mediaId,
                                  );
                                } else {
                                  context.push('/detail/${h.mediaId}');
                                }
                              },
                            ),
                          ),
                        );
                      }, childCount: historyList.length + 1),
                    ),
                  ),
              ] else if (gridEntries.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _emptyState(
                    tokens,
                    'Nothing in ${_tabs[_tabIndex]}',
                    'Tap + on any Movie, Series, or Anime to track it here.',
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
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: tokens.gutterMd,
                      mainAxisSpacing: tokens.gutterLg,
                      mainAxisExtent:
                          ((maxWidth -
                                      tokens.gutterLg * 2 -
                                      tokens.gutterMd * (columns - 1)) /
                                  columns) *
                              1.5 +
                          MediaQuery.textScalerOf(context).scale(42) +
                          12,
                    ),
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final entry = gridEntries[index];
                      final heroTag = 'hero_lib_${entry.mediaId}';
                      return PrisvaStaggerEntrance(
                        index: index,
                        child: PosterCard(
                          item: entry.item,
                          heroTag: heroTag,
                          badgeOverride: entry.progressLabel,
                          progressFraction: entry.progressFraction,
                          onLongPress: () =>
                              showLibraryStatusSheet(context, item: entry.item),
                          onTap: () {
                            if (entry.mediaId.startsWith('local-')) {
                              LocalPlayerLauncher.openLocalByMediaId(
                                context,
                                ref,
                                mediaId: entry.mediaId,
                              );
                            } else {
                              context.push(
                                Uri(
                                  path: '/detail/${entry.mediaId}',
                                  queryParameters: {'heroTag': heroTag},
                                ).toString(),
                              );
                            }
                          },
                        ),
                      );
                    }, childCount: gridEntries.length),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _emptyState(PrisvaTokens tokens, String title, String subtitle) {
    return Padding(
      padding: EdgeInsets.all(tokens.gutterLg),
      child: Center(
        child: GlassContainer(
          padding: EdgeInsets.all(tokens.gutterXl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                CupertinoIcons.square_stack_3d_up,
                size: 36,
                color: tokens.accentPrimary,
              ),
              SizedBox(height: tokens.gutterMd),
              Text(
                title,
                style: tokens.titleSection,
                textAlign: TextAlign.center,
              ),
              SizedBox(height: tokens.gutterXs),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
              SizedBox(height: tokens.gutterLg),
              GlassPillButton(
                label: 'Explore Discover',
                icon: CupertinoIcons.compass,
                isPrimary: true,
                onTap: () => context.go('/discover'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryRowCard extends StatelessWidget {
  const _HistoryRowCard({required this.entry, required this.onTap});

  final WatchHistoryEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusCard),
        side: BorderSide(color: tokens.borderHairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(tokens.gutterMd),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(tokens.radiusSm),
                child: SizedBox(
                  width: 96,
                  height: 54,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PrisvaArtworkSurface(
                        colors: entry.accentColors,
                        title: entry.title,
                        imageUrl: entry.posterUrl,
                        icon: Icons.play_circle_outline_rounded,
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: entry.progressFraction.clamp(0.05, 1.0),
                          minHeight: 3,
                          backgroundColor: tokens.scrimTop,
                          color: tokens.accentPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: tokens.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.titleCard,
                    ),
                    Text(
                      '${entry.episodeLabel} · ${entry.stoppedLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.metaLabel.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.play_arrow_rounded, color: tokens.accentPrimary),
            ],
          ),
        ),
      ),
    );
  }
}
