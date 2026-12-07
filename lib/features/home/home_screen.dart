import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/detail_action_sheets.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/notifications/release_alerts_sign_in_sheet.dart';
import 'package:prisva_app/features/offline/local_player_launcher.dart';

final homeModeFilterProvider = StateProvider<MediaType>((ref) => MediaType.all);

/// Flagship iPhone-style Home screen with Notification-only top bar,
/// Apple iOS expandable category pill, crystal-clear Hero art, and Apple TV+ swimlanes.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _categoryExpanded = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final repo = ref.watch(mockCatalogRepositoryProvider);
    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
    final selectedMode = ref.watch(homeModeFilterProvider);
    final creds = ref.watch(metadataCredentialsProvider);
    final ambientGlow = ref.watch(
      themeControllerProvider.select((s) => s.ambientGlow),
    );

    final catalogAsync = ref.watch(liveCatalogProvider);
    final allItems =
        catalogAsync.valueOrNull ??
        (useDemoSeed ? repo.fetchCatalog() : const <MediaItem>[]);
    final filteredItems = selectedMode == MediaType.all
        ? allItems
        : allItems.where((i) => i.type == selectedMode).toList();

    final heroPool = filteredItems.isNotEmpty ? filteredItems : allItems;
    final heroItem = heroPool.isNotEmpty
        ? _pickBestHero(heroPool, includeAdult: creds.includeAdult)
        : null;

    final libState = ref.watch(libraryControllerProvider);
    final continueItems = useDemoSeed
        ? repo.fetchContinueWatching()
        : ref
              .read(libraryControllerProvider.notifier)
              .deriveContinueWatching(libState);

    final hasUnread = ref.watch(
      notificationsControllerProvider.select((s) => s.unreadCount > 0),
    );
    final isHeroReminded = heroItem == null
        ? false
        : ref.watch(
            notificationsControllerProvider.select(
              (s) => s.isReminded(heroItem.id),
            ),
          );

    final heroHeight = PrisvaLayout.heroHeight(context);
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final movieItems = allItems
        .where((i) => i.type == MediaType.movie && !i.isUpcoming())
        .toList();
    final seriesItems = allItems
        .where((i) => i.type == MediaType.series)
        .toList();
    final animeItems = allItems
        .where((i) => i.type == MediaType.anime)
        .toList();
    final upcomingItems = allItems
        .where((i) => i.isUpcoming() || i.nextEpisodeDate != null)
        .toList();

    final needsTmdbForActiveTab =
        !useDemoSeed &&
        !creds.hasTmdbKey &&
        (selectedMode == MediaType.movie || selectedMode == MediaType.series) &&
        filteredItems.isEmpty;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          final columns = PrisvaLayout.posterColumns(maxWidth);
          final continueWidth = PrisvaLayout.continueCardWidth(maxWidth);
          final posterWidth =
              ((maxWidth - tokens.gutterLg * 2 - tokens.gutterMd * 2) / 2.65)
                  .clamp(112.0, 148.0);
          final swimlaneHeight =
              (posterWidth * 1.5) +
              MediaQuery.textScalerOf(context).scale(42) +
              14;

          return RefreshIndicator(
            color: tokens.accentPrimary,
            backgroundColor: tokens.surfaceElevated,
            onRefresh: () =>
                ref.read(liveCatalogProvider.notifier).refreshCatalog(),
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: heroHeight + topInset,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (heroItem != null)
                          PrisvaArtworkSurface(
                            colors: heroItem.accentColors,
                            title: heroItem.title,
                            imageUrl:
                                heroItem.backdropUrl ?? heroItem.posterUrl,
                            memCacheWidth: 1280,
                            showVignette: false,
                            icon: heroItem.type == MediaType.anime
                                ? Icons.auto_awesome_outlined
                                : Icons.movie_filter_outlined,
                          )
                        else
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [tokens.surfaceElevated, tokens.canvas],
                              ),
                            ),
                          ),
                        if (ambientGlow)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: const Alignment(0, -0.2),
                                radius: 1.0,
                                colors: [
                                  tokens.accentPrimary.withValues(alpha: 0.12),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        // Ultra-clean multi-stop edge scrim: leaves middle artwork 100% clear.
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const [0.0, 0.18, 0.62, 0.84, 1.0],
                              colors: [
                                tokens.canvas.withValues(
                                  alpha: tokens.isDark ? 0.72 : 0.68,
                                ),
                                Colors.transparent,
                                Colors.transparent,
                                tokens.canvas.withValues(alpha: 0.86),
                                tokens.canvas,
                              ],
                            ),
                          ),
                        ),
                        if (_categoryExpanded)
                          GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTap: () =>
                                setState(() => _categoryExpanded = false),
                            child: const SizedBox.expand(),
                          ),
                        // Top Floating Header: Prisva + ONLY Notification Bell + Expandable Category Pill
                        Positioned(
                          top: topInset + tokens.gutterMd,
                          left: tokens.gutterLg,
                          right: tokens.gutterLg,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  GlassContainer(
                                    width: 34,
                                    height: 34,
                                    borderRadius: BorderRadius.circular(
                                      tokens.radiusSm,
                                    ),
                                    padding: const EdgeInsets.all(6),
                                    child: Image.asset(
                                      'assets/icon/icon_foreground.png',
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                  SizedBox(width: tokens.gutterSm),
                                  Expanded(
                                    child: Text(
                                      'Prisva',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: tokens.titleSection.copyWith(
                                        color: tokens.textPrimary,
                                      ),
                                    ),
                                  ),
                                  GlassCircleButton(
                                    size: 44,
                                    icon: Icons.notifications_outlined,
                                    semanticLabel: 'Release notifications',
                                    showBadgeDot: hasUnread,
                                    iconColor: tokens.textPrimary,
                                    onTap: () => context.push('/notifications'),
                                  ),
                                ],
                              ),
                              SizedBox(height: tokens.gutterMd),
                              _ExpandableCategoryPill(
                                selected: selectedMode,
                                expanded: _categoryExpanded,
                                onToggleExpand: () => setState(
                                  () => _categoryExpanded = !_categoryExpanded,
                                ),
                                onSelected: (mode) {
                                  ref
                                          .read(homeModeFilterProvider.notifier)
                                          .state =
                                      mode;
                                  setState(() => _categoryExpanded = false);
                                },
                              ),
                            ],
                          ),
                        ),
                        // Lower Hero Title, Metadata & Primary Action Row
                        if (heroItem != null)
                          Positioned(
                            left: tokens.gutterLg,
                            right: tokens.gutterLg,
                            bottom: tokens.gutterLg,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  heroItem.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.displayHero.copyWith(
                                    color: tokens.textPrimary,
                                  ),
                                ),
                                SizedBox(height: tokens.gutterXs),
                                Text(
                                  _heroMetadataLine(heroItem),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.metaLabel.copyWith(
                                    color: tokens.textSecondary,
                                  ),
                                ),
                                SizedBox(height: tokens.gutterMd),
                                Row(
                                  children: [
                                    Expanded(
                                      child: GlassPillButton(
                                        label: heroItem.isUpcoming()
                                            ? (isHeroReminded
                                                  ? 'Reminded · ${heroItem.formattedReleaseBadge()}'
                                                  : 'Notify Me · ${heroItem.formattedReleaseBadge()}')
                                            : 'Play',
                                        icon: heroItem.isUpcoming()
                                            ? (isHeroReminded
                                                  ? Icons
                                                        .notifications_active_rounded
                                                  : Icons
                                                        .notifications_active_outlined)
                                            : Icons.play_arrow_rounded,
                                        isPrimary: true,
                                        onTap: () {
                                          if (heroItem.isUpcoming()) {
                                            showReleaseAlertsSignInSheet(
                                              context,
                                              item: heroItem,
                                            );
                                          } else {
                                            context.push(
                                              '/detail/${heroItem.id}',
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                    SizedBox(width: tokens.gutterMd),
                                    GlassCircleButton(
                                      size: 48,
                                      icon: Icons.add_rounded,
                                      semanticLabel: 'Add to watchlist',
                                      onTap: () => showLibraryStatusSheet(
                                        context,
                                        item: heroItem,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                // Up Next / Continue Watching (User's Real History & Watching Items)
                if (continueItems.isNotEmpty) ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterSm,
                      tokens.gutterLg,
                      tokens.gutterMd,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _SectionHeader(
                        title: 'Up Next',
                        action: 'See All ›',
                        onActionTap: () => context.go('/library'),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height:
                          (continueWidth * 9 / 16) +
                          MediaQuery.textScalerOf(context).scale(42) +
                          16,
                      child: ListView.separated(
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.gutterLg,
                        ),
                        scrollDirection: Axis.horizontal,
                        itemCount: continueItems.length,
                        separatorBuilder: (_, _) =>
                            SizedBox(width: tokens.gutterMd),
                        itemBuilder: (context, index) {
                          final item = continueItems[index];
                          return ContinueCard(
                            item: item,
                            width: continueWidth,
                            onTap: () {
                              if (item.mediaId.startsWith('local-')) {
                                LocalPlayerLauncher.openLocalByMediaId(
                                  context,
                                  ref,
                                  mediaId: item.mediaId,
                                );
                              } else {
                                context.push('/detail/${item.mediaId}');
                              }
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ],

                if (catalogAsync.isLoading && allItems.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(
                      vertical: tokens.gutterXl * 2,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Center(
                        child: CircularProgressIndicator(
                          color: tokens.accentPrimary,
                        ),
                      ),
                    ),
                  )
                else if (selectedMode == MediaType.all) ...[
                  if (movieItems.isNotEmpty)
                    ..._buildSwimlaneSlivers(
                      context,
                      tokens: tokens,
                      title: 'Trending Movies',
                      categorySlug: 'movies',
                      items: movieItems,
                      posterWidth: posterWidth,
                      swimlaneHeight: swimlaneHeight,
                    ),
                  if (seriesItems.isNotEmpty)
                    ..._buildSwimlaneSlivers(
                      context,
                      tokens: tokens,
                      title: 'Top TV Series',
                      categorySlug: 'series',
                      items: seriesItems,
                      posterWidth: posterWidth,
                      swimlaneHeight: swimlaneHeight,
                    ),
                  if (animeItems.isNotEmpty)
                    ..._buildSwimlaneSlivers(
                      context,
                      tokens: tokens,
                      title: 'Airing & Trending Anime',
                      categorySlug: 'anime',
                      items: animeItems,
                      posterWidth: posterWidth,
                      swimlaneHeight: swimlaneHeight,
                    ),
                  if (upcomingItems.isNotEmpty)
                    ..._buildSwimlaneSlivers(
                      context,
                      tokens: tokens,
                      title: 'Upcoming Releases',
                      categorySlug: 'upcoming',
                      items: upcomingItems,
                      posterWidth: posterWidth,
                      swimlaneHeight: swimlaneHeight,
                    ),
                  if (!useDemoSeed && !creds.hasTmdbKey)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        tokens.gutterLg,
                        tokens.gutterXl,
                        tokens.gutterLg,
                        0,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _TmdbSetupBanner(tokens: tokens),
                      ),
                    ),
                  SliverPadding(
                    padding: EdgeInsets.only(bottom: bottomInset + 112),
                    sliver: const SliverToBoxAdapter(child: SizedBox.shrink()),
                  ),
                ] else if (needsTmdbForActiveTab) ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterLg,
                      tokens.gutterLg,
                      bottomInset + 112,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _TmdbSetupBanner(tokens: tokens),
                    ),
                  ),
                ] else ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterXl,
                      tokens.gutterLg,
                      tokens.gutterMd,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _SectionHeader(
                        title: _sectionTitleForMode(selectedMode),
                        action: 'See All ›',
                        onActionTap: () => context.push(
                          '/browse/${_slugForMode(selectedMode)}',
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      0,
                      tokens.gutterLg,
                      bottomInset + 108,
                    ),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: tokens.gutterMd,
                        mainAxisSpacing: tokens.gutterLg,
                        mainAxisExtent: _posterCardExtent(
                          context: context,
                          maxWidth: maxWidth,
                          columns: columns,
                          tokens: tokens,
                        ),
                      ),
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final item = filteredItems[index];
                        return PosterCard(
                          item: item,
                          onTap: () => context.push('/detail/${item.id}'),
                        );
                      }, childCount: filteredItems.length),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildSwimlaneSlivers(
    BuildContext context, {
    required PrisvaTokens tokens,
    required String title,
    required String categorySlug,
    required List<MediaItem> items,
    required double posterWidth,
    required double swimlaneHeight,
  }) {
    final visible = items.take(12).toList();
    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterXl,
          tokens.gutterLg,
          tokens.gutterMd,
        ),
        sliver: SliverToBoxAdapter(
          child: _SectionHeader(
            title: title,
            action: 'See All ›',
            onActionTap: () => context.push('/browse/$categorySlug'),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(
          height: swimlaneHeight,
          child: ListView.separated(
            padding: EdgeInsets.symmetric(horizontal: tokens.gutterLg),
            scrollDirection: Axis.horizontal,
            itemCount: visible.length,
            separatorBuilder: (_, _) => SizedBox(width: tokens.gutterMd),
            itemBuilder: (context, index) {
              final item = visible[index];
              return SizedBox(
                width: posterWidth,
                child: PosterCard(
                  item: item,
                  onTap: () => context.push('/detail/${item.id}'),
                ),
              );
            },
          ),
        ),
      ),
    ];
  }

  static MediaItem _pickBestHero(
    List<MediaItem> pool, {
    required bool includeAdult,
  }) {
    final scored = List<MediaItem>.from(pool)
      ..sort((a, b) {
        final aScore = _heroPriorityScore(a, includeAdult: includeAdult);
        final bScore = _heroPriorityScore(b, includeAdult: includeAdult);
        return bScore.compareTo(aScore);
      });
    return scored.first;
  }

  static double _heroPriorityScore(
    MediaItem item, {
    required bool includeAdult,
  }) {
    double score = item.rating;
    if (item.backdropUrl != null && item.backdropUrl!.isNotEmpty) {
      score += 4.0;
    }
    if (!includeAdult && item.genres.any((g) => g.toLowerCase() == 'ecchi')) {
      score -= 8.0;
    }
    if (item.rating > 0 && item.rating < 6.5) {
      score -= 3.0;
    }
    return score;
  }

  static String _sectionTitleForMode(MediaType mode) {
    switch (mode) {
      case MediaType.movie:
        return 'Trending Movies';
      case MediaType.series:
        return 'Top TV Series';
      case MediaType.anime:
        return 'Airing & Trending Anime';
      default:
        return 'Trending & Upcoming';
    }
  }

  static String _slugForMode(MediaType mode) {
    switch (mode) {
      case MediaType.movie:
        return 'movies';
      case MediaType.series:
        return 'series';
      case MediaType.anime:
        return 'anime';
      default:
        return 'all';
    }
  }

  static double _posterCardExtent({
    required BuildContext context,
    required double maxWidth,
    required int columns,
    required PrisvaTokens tokens,
  }) {
    final horizontalPadding = tokens.gutterLg * 2;
    final totalSpacing = tokens.gutterMd * (columns - 1);
    final cardWidth = (maxWidth - horizontalPadding - totalSpacing) / columns;
    final posterHeight = cardWidth * 1.5;
    final textHeight = MediaQuery.textScalerOf(context).scale(42) + 12;
    return posterHeight + textHeight;
  }

  static String _heroMetadataLine(MediaItem item) {
    if (item.isUpcoming()) {
      final days = item.daysUntilRelease();
      return '${item.year} · ${item.genres.join(' · ')} · Releases in ${days}d';
    }
    final genreLabel = item.genres.isNotEmpty ? item.genres.first : '';
    return [
      '${item.year}',
      if (genreLabel.isNotEmpty) genreLabel,
      if (item.durationLabel != null && item.durationLabel!.isNotEmpty)
        item.durationLabel!,
      if (item.rating > 0) '★ ${item.rating.toStringAsFixed(1)}',
      item.qualityBadge,
    ].join(' · ');
  }
}

/// Apple iOS-inspired single frosted category pill that expands cleanly into
/// [All | Movies | Series | Anime] on tap and collapses back after selection.
class _ExpandableCategoryPill extends StatelessWidget {
  const _ExpandableCategoryPill({
    required this.selected,
    required this.expanded,
    required this.onToggleExpand,
    required this.onSelected,
  });

  final MediaType selected;
  final bool expanded;
  final VoidCallback onToggleExpand;
  final ValueChanged<MediaType> onSelected;

  static const _modes = [
    (type: MediaType.all, label: 'All'),
    (type: MediaType.movie, label: 'Movies'),
    (type: MediaType.series, label: 'Series'),
    (type: MediaType.anime, label: 'Anime'),
  ];

  String get _activeLabel {
    for (final m in _modes) {
      if (m.type == selected) return m.label;
    }
    return 'All';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: PrisvaLayout.clampedChromeTextScaler(context)),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        alignment: Alignment.centerLeft,
        child: expanded
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: GlassContainer(
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  padding: EdgeInsets.all(tokens.gutterXs),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ..._modes.map((m) {
                        final active = m.type == selected;
                        return GestureDetector(
                          onTap: () => onSelected(m.type),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            constraints: const BoxConstraints(minHeight: 36),
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.gutterLg,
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
                            child: Center(
                              child: Text(
                                m.label,
                                maxLines: 1,
                                softWrap: false,
                                style: tokens.metaLabel.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? tokens.onAccent
                                      : tokens.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                      GestureDetector(
                        onTap: onToggleExpand,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.gutterSm,
                            vertical: 6,
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : GestureDetector(
                onTap: onToggleExpand,
                child: GlassContainer(
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  padding: EdgeInsets.fromLTRB(
                    tokens.gutterLg,
                    8,
                    tokens.gutterMd,
                    8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _activeLabel,
                        style: tokens.metaLabel.copyWith(
                          color: tokens.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(width: tokens.gutterXs),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: tokens.textPrimary,
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _TmdbSetupBanner extends StatelessWidget {
  const _TmdbSetupBanner({required this.tokens});

  final PrisvaTokens tokens;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: EdgeInsets.all(tokens.gutterLg),
      borderRadius: BorderRadius.circular(tokens.radiusSheet),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tokens.accentPrimary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(tokens.radiusCard),
            ),
            child: Icon(Icons.key_outlined, color: tokens.accentPrimary),
          ),
          SizedBox(width: tokens.gutterMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Connect TMDB for Movies & Series',
                  style: tokens.titleCard,
                ),
                Text(
                  'Anime streams live via AniList. Add your free TMDB key for Movies & TV.',
                  style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.gutterSm),
          GlassPillButton(
            label: 'Setup',
            isPrimary: true,
            minHeight: 38,
            horizontalPadding: 14,
            onTap: () => context.push('/settings/metadata'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.action,
    required this.onActionTap,
  });

  final String title;
  final String action;
  final VoidCallback onActionTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.titleSection,
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onActionTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Text(
              action,
              style: tokens.metaLabel.copyWith(
                color: tokens.accentPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
