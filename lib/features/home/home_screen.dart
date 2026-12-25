import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/network/prisva_network_check.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/core/widgets/profile_avatar_button.dart';
import 'package:prisva_app/data/metadata/home_sections_repository.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/domain/entities/home_section_config.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/home/widgets/featured_hero_carousel.dart';
import 'package:prisva_app/features/home/widgets/home_swimlane_section.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/personalization/content_preferences_controller.dart';
import 'package:prisva_app/features/personalization/edit_home_sheet.dart';
import 'package:prisva_app/features/personalization/home_personalization_engine.dart';

final homeModeFilterProvider = StateProvider<MediaType>((ref) => MediaType.all);

/// Personalized Liquid Glass Home tab supporting dedicated Universal (`All`),
/// `Movies`, `Series`, and `Anime` discovery modes with lazy horizontal swimlanes.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<Color?> _ambientColorNotifier = ValueNotifier<Color?>(
    null,
  );
  bool _checkingInternet = false;

  @override
  void dispose() {
    _ambientColorNotifier.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _editHome() async {
    final result = await showEditHomeSheet(context);
    if (!mounted || result == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Home preferences updated'),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            ref
                .read(contentPreferencesProvider.notifier)
                .restoreHomeConfiguration(
                  disabledSectionIds: result.previousDisabledSectionIds,
                  presetId: result.previousPreset,
                );
            ref
                .read(contentPreferencesProvider.notifier)
                .setPreferredLanguages(
                  result.previousLanguages,
                  markPromptCompleted: false,
                );
          },
        ),
      ),
    );
  }

  Future<void> _checkAndRetryCatalog(List<HomeSectionConfig> sections) async {
    if (_checkingInternet) return;
    setState(() => _checkingInternet = true);
    final online = await PrisvaNetworkCheck.hasInternet();
    ref.read(homeSectionsRepositoryProvider).clearCache();
    await ref.read(liveCatalogProvider.notifier).refreshCatalog();
    for (final s in sections) {
      ref.invalidate(homeSectionItemsProvider(s));
    }
    if (!mounted) return;
    setState(() => _checkingInternet = false);
    if (!online) {
      PrisvaToast.show(
        context,
        'No internet connection — check Wi-Fi or mobile data.',
        icon: Icons.wifi_off_rounded,
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final repo = ref.watch(mockCatalogRepositoryProvider);
    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
    final selectedMode = ref.watch(homeModeFilterProvider);
    final creds = ref.watch(metadataCredentialsProvider);
    final contentPrefs = ref.watch(contentPreferencesProvider);
    final themeState = ref.watch(themeControllerProvider);
    final ambientGlow = themeState.ambientGlow;
    final catalogAsync = ref.watch(liveCatalogProvider);
    final liveItems = catalogAsync.valueOrNull ?? const <MediaItem>[];
    final isLoadingCatalog =
        catalogAsync.isLoading && liveItems.isEmpty && !useDemoSeed;
    final allCatalog = liveItems.isNotEmpty
        ? liveItems
        : (useDemoSeed ? repo.fetchCatalog() : const <MediaItem>[]);
    final libState = ref.watch(libraryControllerProvider);
    final allContinue = ref
        .read(libraryControllerProvider.notifier)
        .deriveContinueWatching(libState);
    final continueWatching = selectedMode == MediaType.all
        ? allContinue
        : allContinue.where((c) => c.type == selectedMode).toList();
    final hasUnread = ref.watch(
      notificationsControllerProvider.select((s) => s.unreadCount > 0),
    );

    final taste = UserTasteProfile.from(
      contentPrefs: contentPrefs,
      library: libState,
      catalogPool: allCatalog,
    );
    final heroSlides = HomePersonalizationEngine.buildHeroSlides(
      allCatalog,
      mode: selectedMode,
      profile: taste,
      includeAdult: creds.includeAdult,
      maxSlides: 5,
    );
    final sections = HomePersonalizationEngine.buildHomeSections(
      mode: selectedMode,
      contentPrefs: contentPrefs,
      taste: taste,
      hasTmdbKey: creds.hasTmdbKey,
    );
    final visibleSections = sections
        .take((continueWatching.isNotEmpty ? 7 : 8))
        .toList();

    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final posterWidth = PrisvaLayout.posterRailWidth(
      screenWidth,
      preset: themeState.cardSizePreset,
    );
    final posterHeight = posterWidth * 1.5;
    final textHeight = MediaQuery.textScalerOf(context).scale(42) + 14;
    final swimlaneHeight = posterHeight + textHeight;
    final continueWidth = PrisvaLayout.continueCardWidth(screenWidth);
    final continueHeight = (continueWidth * 9 / 16) + textHeight;
    final heroHeight = heroSlides.isNotEmpty || isLoadingCatalog
        ? PrisvaLayout.heroHeight(
            context,
            mode: themeState.heroHeightMode,
            style: themeState.heroStyle,
          )
        : (MediaQuery.paddingOf(context).top + 140.0);
    final quickShortcuts = _quickShortcutsForMode(
      selectedMode,
      primaryLang: contentPrefs.preferredLanguages.firstOrNull,
    );

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (ambientGlow)
            IgnorePointer(
              child: ValueListenableBuilder<Color?>(
                valueListenable: _ambientColorNotifier,
                builder: (context, posterColor, _) {
                  final effectiveAmbient =
                      (themeState.usePosterAmbientColor ? posterColor : null) ??
                      tokens.accentPrimary;
                  return RepaintBoundary(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 450),
                      curve: Curves.easeOutCubic,
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.75),
                          radius: 1.15,
                          colors: [
                            effectiveAmbient.withValues(
                              alpha: tokens.isDark ? 0.16 : 0.09,
                            ),
                            tokens.canvas.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          RefreshIndicator(
            color: tokens.accentPrimary,
            backgroundColor: tokens.surfaceElevated,
            onRefresh: () async {
              ref.read(homeSectionsRepositoryProvider).clearCache();
              await ref.read(liveCatalogProvider.notifier).refreshCatalog();
              for (final s in sections) {
                ref.invalidate(homeSectionItemsProvider(s));
              }
            },
            child: CustomScrollView(
              key: const PageStorageKey<String>('prisva_home_scroll'),
              controller: _scrollController,
              primary: false,
              scrollCacheExtent: const ScrollCacheExtent.pixels(600.0),
              slivers: [
                SliverToBoxAdapter(
                  child: FeaturedHeroCarousel(
                    slides: heroSlides,
                    heroHeight: heroHeight,
                    selectedMode: selectedMode,
                    hasUnread: hasUnread,
                    isLoading: isLoadingCatalog,
                    showHeader: false,
                    onAmbientColorChanged: (color) {
                      if (mounted && _ambientColorNotifier.value != color) {
                        _ambientColorNotifier.value = color;
                      }
                    },
                    onSelectCategory: (mode) {
                      ref.read(homeModeFilterProvider.notifier).state = mode;
                    },
                  ),
                ),
                if (themeState.categoryBarPosition ==
                    PrisvaCategoryBarPosition.belowHero)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        tokens.gutterLg,
                        tokens.gutterSm,
                        tokens.gutterLg,
                        0,
                      ),
                      child: HeroCategoryPillBar(
                        selected: selectedMode,
                        onSelected: (mode) {
                          ref.read(homeModeFilterProvider.notifier).state =
                              mode;
                        },
                      ),
                    ),
                  ),
                if (catalogAsync.hasError && liveItems.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        tokens.gutterLg,
                        tokens.gutterSm,
                        tokens.gutterLg,
                        0,
                      ),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.gutterMd,
                          vertical: tokens.gutterSm,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.surface,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusCard,
                          ),
                          border: Border.all(color: tokens.borderHairline),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.wifi_off_rounded,
                              size: 18,
                              color: tokens.warning,
                            ),
                            SizedBox(width: tokens.gutterSm),
                            Expanded(
                              child: Text(
                                'Offline — showing previously loaded titles',
                                style: tokens.metaLabel.copyWith(
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => _checkAndRetryCatalog(sections),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterSm,
                      tokens.gutterLg,
                      0,
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _QuickFilterChip(
                            icon: Icons.translate_rounded,
                            label: contentPrefs.isUniversalMode
                                ? 'Universal Feed'
                                : contentPrefs.formattedLanguagesSummary(),
                            highlighted: !contentPrefs.isUniversalMode,
                            onTap: () =>
                                context.push('/settings/content-preferences'),
                          ),
                          for (final sc in quickShortcuts) ...[
                            SizedBox(width: tokens.gutterSm),
                            _QuickFilterChip(
                              icon: sc.icon,
                              label: sc.label,
                              onTap: () => context.push(
                                '/browse/${sc.query.categorySlug}',
                                extra: sc.query,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                if (continueWatching.isNotEmpty &&
                    contentPrefs.isSectionEnabled('up_next')) ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterXl,
                      tokens.gutterLg,
                      tokens.gutterMd,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _SectionHeader(
                        title: 'Up Next',
                        action: 'History ›',
                        onActionTap: () => context.go('/library'),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: RepaintBoundary(
                      child: SizedBox(
                        height: continueHeight,
                        child: ListView.separated(
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.gutterLg,
                          ),
                          scrollDirection: Axis.horizontal,
                          itemCount: continueWatching.length,
                          separatorBuilder: (_, _) =>
                              SizedBox(width: tokens.gutterMd),
                          itemBuilder: (context, index) {
                            final item = continueWatching[index];
                            return ContinueCard(
                              item: item,
                              width: continueWidth,
                              onTap: () =>
                                  context.push('/detail/${item.mediaId}'),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ],
                if (!creds.hasTmdbKey && !useDemoSeed)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterLg,
                      tokens.gutterLg,
                      0,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _TmdbSetupBanner(tokens: tokens),
                    ),
                  ),
                if (isLoadingCatalog)
                  SliverList.builder(
                    itemCount: 3,
                    itemBuilder: (context, index) => _HomeLoadingRail(
                      title: [
                        'Trending now',
                        'Popular picks',
                        'Coming soon',
                      ][index],
                      posterWidth: posterWidth,
                      swimlaneHeight: swimlaneHeight,
                    ),
                  )
                else if (!catalogAsync.isLoading &&
                    allCatalog.isEmpty &&
                    !useDemoSeed)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterLg,
                      tokens.gutterLg,
                      0,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: PrisvaStatusView(
                        icon: Icons.wifi_off_rounded,
                        showBrandEmblem: true,
                        title: 'Check Your Internet Connection',
                        message: 'Prisva couldn\'t load live catalog feeds right now. Check Wi-Fi or mobile data and try again, or watch saved videos in Downloads.',
                        primaryLabel: 'Check & Retry',
                        isChecking: _checkingInternet,
                        onPrimaryTap: () => _checkAndRetryCatalog(sections),
                        secondaryLabel: 'Open Downloads',
                        secondaryIcon: Icons.download_done_rounded,
                        onSecondaryTap: () => context.go('/offline'),
                      ),
                    ),
                  )
                else
                  SliverList.builder(
                    itemCount: visibleSections.length,
                    itemBuilder: (context, index) => HomeSwimlaneSection(
                      config: visibleSections[index],
                      posterWidth: posterWidth,
                      swimlaneHeight: swimlaneHeight,
                      railStyle: index == 0
                          ? HomeRailVisualStyle.top10Ranked
                          : (index == 2
                                ? HomeRailVisualStyle.spotlight169
                                : HomeRailVisualStyle.poster23),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterLg,
                      tokens.gutterLg,
                      0,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: GlassPillButton(
                        label: 'Edit Home',
                        icon: Icons.tune_rounded,
                        onTap: _editHome,
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(child: SizedBox(height: bottomInset + 108)),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _HomePinnedGlassHeader(
              scrollController: _scrollController,
              showTopSearch:
                  themeState.navSearchPlacement ==
                  PrisvaNavSearchPlacement.topHeader,
              hasUnread: hasUnread,
              reduceTransparency: themeState.reduceTransparency,
            ),
          ),
        ],
      ),
    );
  }

  static List<_QuickShortcut> _quickShortcutsForMode(
    MediaType mode, {
    String? primaryLang,
  }) {
    final season = HomePersonalizationEngine.currentAnimeSeason();
    switch (mode) {
      case MediaType.movie:
        return [
          _QuickShortcut(
            label: 'Action',
            icon: Icons.local_fire_department_outlined,
            query: BrowseQueryConfig.fromSlug(
              'movies',
              titleOverride: 'Action Movies',
              genre: 'Action',
            ),
          ),
          if (primaryLang != null)
            _QuickShortcut(
              label: ContentPreferencesState.languageNameForCode(primaryLang),
              icon: Icons.language_rounded,
              query: BrowseQueryConfig.fromSlug(
                'movies',
                titleOverride:
                    '${ContentPreferencesState.languageNameForCode(primaryLang)} Movies',
                languageCode: primaryLang,
              ),
            ),
          _QuickShortcut(
            label: 'Upcoming',
            icon: Icons.event_outlined,
            query: BrowseQueryConfig(
              id: 'movie_upcoming_q',
              title: 'Upcoming Movies',
              categorySlug: 'movies',
              sourceKind: BrowseSourceKind.tmdbUpcomingMovie,
              mediaType: MediaType.movie,
              sort: BrowseSortMode.upcoming,
            ),
          ),
          _QuickShortcut(
            label: 'Top Rated',
            icon: Icons.star_outline_rounded,
            query: BrowseQueryConfig.fromSlug(
              'movies',
              titleOverride: 'Top Rated Movies',
              sortOverride: BrowseSortMode.topRated,
            ),
          ),
        ];
      case MediaType.series:
        return [
          _QuickShortcut(
            label: 'Airing',
            icon: Icons.live_tv_outlined,
            query: BrowseQueryConfig(
              id: 'series_airing_q',
              title: 'New Episodes This Week',
              categorySlug: 'series',
              sourceKind: BrowseSourceKind.tmdbOnTheAirTv,
              mediaType: MediaType.series,
              sort: BrowseSortMode.trending,
            ),
          ),
          _QuickShortcut(
            label: 'Completed',
            icon: Icons.done_all_rounded,
            query: BrowseQueryConfig(
              id: 'series_completed_q',
              title: 'Completed Series',
              categorySlug: 'series',
              sourceKind: BrowseSourceKind.tmdbDiscoverTv,
              mediaType: MediaType.series,
              sort: BrowseSortMode.topRated,
              withStatus: '3',
            ),
          ),
          _QuickShortcut(
            label: 'Mini Series',
            icon: Icons.view_carousel_outlined,
            query: BrowseQueryConfig(
              id: 'series_mini_q',
              title: 'Mini Series',
              categorySlug: 'series',
              sourceKind: BrowseSourceKind.tmdbDiscoverTv,
              mediaType: MediaType.series,
              sort: BrowseSortMode.topRated,
              withType: '2',
            ),
          ),
          _QuickShortcut(
            label: 'Top Rated',
            icon: Icons.star_outline_rounded,
            query: BrowseQueryConfig.fromSlug(
              'series',
              titleOverride: 'Top Rated Series',
              sortOverride: BrowseSortMode.topRated,
            ),
          ),
        ];
      case MediaType.anime:
        return [
          _QuickShortcut(
            label: 'Simulcasts',
            icon: Icons.bolt_outlined,
            query: BrowseQueryConfig(
              id: 'anime_simulcast_q',
              title: 'Simulcasts (Releasing)',
              categorySlug: 'anime',
              sourceKind: BrowseSourceKind.anilistQuery,
              mediaType: MediaType.anime,
              animeStatus: 'RELEASING',
            ),
          ),
          _QuickShortcut(
            label: '${season.label} ${season.year}',
            icon: Icons.calendar_today_outlined,
            query: BrowseQueryConfig(
              id: 'anime_season_q',
              title: '${season.label} ${season.year} Anime',
              categorySlug: 'anime',
              sourceKind: BrowseSourceKind.anilistQuery,
              mediaType: MediaType.anime,
              animeSeason: season.season,
              animeYear: season.year,
            ),
          ),
          _QuickShortcut(
            label: 'Anime Movies',
            icon: Icons.movie_filter_outlined,
            query: BrowseQueryConfig(
              id: 'anime_movies_q',
              title: 'Anime Movies',
              categorySlug: 'anime',
              sourceKind: BrowseSourceKind.anilistQuery,
              mediaType: MediaType.anime,
              animeFormat: 'MOVIE',
              sort: BrowseSortMode.topRated,
            ),
          ),
          _QuickShortcut(
            label: 'Top Rated',
            icon: Icons.star_outline_rounded,
            query: BrowseQueryConfig.fromSlug(
              'anime',
              titleOverride: 'Top Rated Anime',
              sortOverride: BrowseSortMode.topRated,
            ),
          ),
        ];
      case MediaType.all:
      case MediaType.local:
        return const [];
    }
  }
}

class _HomeLoadingRail extends StatelessWidget {
  const _HomeLoadingRail({
    required this.title,
    required this.posterWidth,
    required this.swimlaneHeight,
  });

  final String title;
  final double posterWidth;
  final double swimlaneHeight;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterXl,
            tokens.gutterLg,
            tokens.gutterMd,
          ),
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.titleSection,
          ),
        ),
        SizedBox(
          height: swimlaneHeight,
          child: ListView.separated(
            padding: EdgeInsets.symmetric(horizontal: tokens.gutterLg),
            scrollDirection: Axis.horizontal,
            itemCount: 4,
            separatorBuilder: (_, _) => SizedBox(width: tokens.gutterMd),
            itemBuilder: (context, index) =>
                PrisvaPosterSkeleton(width: posterWidth),
          ),
        ),
      ],
    );
  }
}

class _QuickShortcut {
  const _QuickShortcut({
    required this.label,
    required this.icon,
    required this.query,
  });

  final String label;
  final IconData icon;
  final BrowseQueryConfig query;
}

class _QuickFilterChip extends StatelessWidget {
  const _QuickFilterChip({
    required this.label,
    required this.icon,
    required this.onTap,
    this.highlighted = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: highlighted
          ? tokens.accentPrimary.withValues(alpha: 0.14)
          : tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusPill),
        side: BorderSide(
          color: highlighted ? tokens.accentPrimary : tokens.borderHairline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 38),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: highlighted
                      ? tokens.accentPrimary
                      : tokens.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.metaLabel.copyWith(
                    color: highlighted
                        ? tokens.accentPrimary
                        : tokens.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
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

class _HomePinnedGlassHeader extends StatefulWidget {
  const _HomePinnedGlassHeader({
    required this.scrollController,
    required this.showTopSearch,
    required this.hasUnread,
    required this.reduceTransparency,
  });

  final ScrollController scrollController;
  final bool showTopSearch;
  final bool hasUnread;
  final bool reduceTransparency;

  @override
  State<_HomePinnedGlassHeader> createState() => _HomePinnedGlassHeaderState();
}

class _HomePinnedGlassHeaderState extends State<_HomePinnedGlassHeader> {
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_onScrollChanged);
    _scrolled =
        widget.scrollController.hasClients &&
        widget.scrollController.offset > 18.0;
  }

  @override
  void didUpdateWidget(covariant _HomePinnedGlassHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_onScrollChanged);
      widget.scrollController.addListener(_onScrollChanged);
      _scrolled =
          widget.scrollController.hasClients &&
          widget.scrollController.offset > 18.0;
    }
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScrollChanged);
    super.dispose();
  }

  void _onScrollChanged() {
    if (!widget.scrollController.hasClients) return;
    final next = widget.scrollController.offset > 18.0;
    if (next != _scrolled && mounted) {
      setState(() => _scrolled = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final topInset = MediaQuery.paddingOf(context).top;

    final headerBar = Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.gutterLg,
        topInset + tokens.gutterSm,
        tokens.gutterLg,
        tokens.gutterSm,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            height: 32,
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
                shadows: !tokens.isDark
                    ? [
                        Shadow(
                          color: Colors.white.withValues(alpha: 0.65),
                          blurRadius: 10,
                        ),
                      ]
                    : null,
              ),
            ),
          ),
          PrisvaGlassActionCluster(
            onSearchTap: widget.showTopSearch
                ? () => context.push('/search')
                : null,
            showUnreadDot: widget.hasUnread,
            onNotificationsTap: () => context.push('/notifications'),
            onProfileTap: () => showPrisvaProfileSheet(context),
          ),
        ],
      ),
    );

    return Stack(
      children: [
        if (_scrolled)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: ClipRect(
                  child: widget.reduceTransparency
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                tokens.canvas.withValues(alpha: 0.88),
                                tokens.canvas.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        )
                      : BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 16.0, sigmaY: 16.0),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  tokens.canvas.withValues(alpha: 0.72),
                                  tokens.canvas.withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
        headerBar,
      ],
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
