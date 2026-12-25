import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/network/prisva_network_check.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/core/widgets/profile_avatar_button.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/domain/entities/home_section_config.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/home/browse_pagination_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/personalization/content_preferences_controller.dart';
import 'package:prisva_app/features/personalization/home_personalization_engine.dart';

/// Destination-aware, filterable, infinite-scrolling catalog grid opened from
/// any Home swimlane `See All ›` button or category shortcut.
class BrowseCatalogScreen extends ConsumerStatefulWidget {
  const BrowseCatalogScreen({
    super.key,
    required this.category,
    this.initialQuery,
    this.isRootDestination = false,
  });

  final String category;
  final BrowseQueryConfig? initialQuery;
  final bool isRootDestination;

  @override
  ConsumerState<BrowseCatalogScreen> createState() =>
      _BrowseCatalogScreenState();
}

class _BrowseCatalogScreenState extends ConsumerState<BrowseCatalogScreen> {
  late final BrowseQueryConfig _baseQuery;
  late final ScrollController _scrollController;
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  bool _showSearchBar = false;
  bool _checkingInternet = false;

  Future<void> _checkAndRetry(BrowsePaginationNotifier notifier) async {
    if (_checkingInternet) return;
    setState(() => _checkingInternet = true);
    final online = await PrisvaNetworkCheck.hasInternet();
    await notifier.refresh();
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

  static const _commonGenres = [
    'Action',
    'Adventure',
    'Comedy',
    'Drama',
    'Thriller',
    'Mystery',
    'Sci-Fi',
    'Fantasy',
    'Romance',
    'Crime',
    'Animation',
  ];

  static const _decades = [2020, 2010, 2000, 1990, 1980];

  @override
  void initState() {
    super.initState();
    _baseQuery =
        widget.initialQuery ?? BrowseQueryConfig.fromSlug(widget.category);
    _scrollController = ScrollController()..addListener(_handleScroll);
  }

  void _handleScroll() {
    if (_scrollController.positions.length != 1) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 420) {
      ref.read(browsePaginationProvider(_baseQuery).notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final state = ref.watch(browsePaginationProvider(_baseQuery));
    final notifier = ref.read(browsePaginationProvider(_baseQuery).notifier);
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final activeQuery = state.activeQuery;
    final items = state.items;

    final cardPreset = ref.watch(
      themeControllerProvider.select((s) => s.cardSizePreset),
    );
    final navSearchPlacement = ref.watch(
      themeControllerProvider.select((s) => s.navSearchPlacement),
    );
    final showHeaderSearch =
        !widget.isRootDestination ||
        navSearchPlacement != PrisvaNavSearchPlacement.detachedCircle;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: RefreshIndicator(
        color: tokens.accentPrimary,
        backgroundColor: tokens.surfaceElevated,
        onRefresh: notifier.refresh,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth;
            final columns = PrisvaLayout.posterColumns(
              maxWidth,
              preset: cardPreset,
            );
            final extent = _posterExtent(context, maxWidth, columns, tokens);
            final posterWidth =
                (maxWidth -
                    tokens.gutterLg * 2 -
                    tokens.gutterMd * (columns - 1)) /
                columns;

            return CustomScrollView(
              key: PageStorageKey<String>(
                'prisva_browse_${widget.category}_${widget.isRootDestination}',
              ),
              controller: _scrollController,
              primary: false,
              scrollCacheExtent: const ScrollCacheExtent.pixels(600.0),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    tokens.gutterLg,
                    topInset + tokens.gutterMd,
                    tokens.gutterLg,
                    tokens.gutterSm,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (!widget.isRootDestination) ...[
                              GlassCircleButton(
                                size: 40,
                                icon: CupertinoIcons.chevron_back,
                                semanticLabel: 'Back',
                                crystalClear: true,
                                onTap: () => context.canPop()
                                    ? context.pop()
                                    : context.go('/home'),
                              ),
                              SizedBox(width: tokens.gutterMd),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    activeQuery.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tokens.titleSection,
                                  ),
                                  Text(
                                    '${items.length} ${items.length == 1 ? 'title' : 'titles'}',
                                    style: tokens.metaLabel.copyWith(
                                      color: tokens.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (widget.isRootDestination)
                              PrisvaGlassActionCluster(
                                searchIcon: _showSearchBar
                                    ? Icons.close_rounded
                                    : Icons.search_rounded,
                                searchSemanticLabel: 'Search in category',
                                onSearchTap: showHeaderSearch
                                    ? () {
                                        setState(
                                          () =>
                                              _showSearchBar = !_showSearchBar,
                                        );
                                        if (!_showSearchBar &&
                                            _searchController.text.isNotEmpty) {
                                          _searchController.clear();
                                          notifier.setSearchQuery('');
                                        }
                                      }
                                    : null,
                                showUnreadDot: ref.watch(
                                  notificationsControllerProvider.select(
                                    (s) => s.unreadCount > 0,
                                  ),
                                ),
                                onNotificationsTap: () =>
                                    context.push('/notifications'),
                                onProfileTap: () =>
                                    showPrisvaProfileSheet(context),
                              )
                            else if (showHeaderSearch)
                              GlassCircleButton(
                                size: 44,
                                icon: _showSearchBar
                                    ? Icons.close_rounded
                                    : Icons.search_rounded,
                                semanticLabel: 'Search in category',
                                crystalClear: true,
                                iconColor: tokens.textPrimary,
                                onTap: () {
                                  setState(
                                    () => _showSearchBar = !_showSearchBar,
                                  );
                                  if (!_showSearchBar &&
                                      _searchController.text.isNotEmpty) {
                                    _searchController.clear();
                                    notifier.setSearchQuery('');
                                  }
                                },
                              ),
                          ],
                        ),
                        if (_showSearchBar && showHeaderSearch) ...[
                          SizedBox(height: tokens.gutterMd),
                          TextField(
                            controller: _searchController,
                            style: tokens.bodyPrimary,
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: 'Filter ${activeQuery.title}...',
                              hintStyle: tokens.metaLabel.copyWith(
                                color: tokens.textMuted,
                              ),
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                size: 20,
                                color: tokens.textSecondary,
                              ),
                              filled: true,
                              fillColor: tokens.surface,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusPill,
                                ),
                                borderSide: BorderSide(
                                  color: tokens.borderHairline,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusPill,
                                ),
                                borderSide: BorderSide(
                                  color: tokens.borderHairline,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusPill,
                                ),
                                borderSide: BorderSide(
                                  color: tokens.accentPrimary,
                                ),
                              ),
                            ),
                            onChanged: (value) {
                              _searchDebounce?.cancel();
                              _searchDebounce = Timer(
                                const Duration(milliseconds: 350),
                                () => notifier.setSearchQuery(value),
                              );
                            },
                            onSubmitted: notifier.setSearchQuery,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.only(bottom: tokens.gutterSm),
                  sliver: SliverToBoxAdapter(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.gutterLg,
                      ),
                      child: Row(
                        children: [
                          for (final mode in BrowseSortMode.values)
                            _filterChip(
                              tokens: tokens,
                              label: mode.label,
                              active: activeQuery.sort == mode,
                              onTap: () => notifier.updateSort(mode),
                            ),
                          _pickerChip(
                            tokens: tokens,
                            label: activeQuery.genre ?? 'Genre',
                            active: activeQuery.genre != null,
                            onTap: () => _openGenreSheet(
                              context,
                              activeQuery.genre,
                              notifier,
                            ),
                          ),
                          _pickerChip(
                            tokens: tokens,
                            label: activeQuery.languageCode != null
                                ? ContentPreferencesState.languageNameForCode(
                                    activeQuery.languageCode!,
                                  )
                                : 'Language',
                            active: activeQuery.languageCode != null,
                            onTap: () => _openLanguageSheet(
                              context,
                              activeQuery.languageCode,
                              notifier,
                            ),
                          ),
                          if (activeQuery.mediaType == MediaType.anime)
                            _pickerChip(
                              tokens: tokens,
                              label: activeQuery.animeSeason != null
                                  ? '${activeQuery.animeSeason} ${activeQuery.animeYear ?? ''}'
                                        .trim()
                                  : 'Season',
                              active: activeQuery.animeSeason != null,
                              onTap: () => _openSeasonSheet(
                                context,
                                activeQuery.animeSeason,
                                notifier,
                              ),
                            )
                          else
                            _pickerChip(
                              tokens: tokens,
                              label: activeQuery.decadeStart != null
                                  ? '${activeQuery.decadeStart}s'
                                  : 'Decade',
                              active: activeQuery.decadeStart != null,
                              onTap: () => _openDecadeSheet(
                                context,
                                activeQuery.decadeStart,
                                notifier,
                              ),
                            ),
                          if (state.hasCustomFilters)
                            _filterChip(
                              tokens: tokens,
                              label: 'Clear',
                              active: false,
                              onTap: () {
                                _searchController.clear();
                                notifier.clearFilters();
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (state.isInitialLoading && items.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterSm,
                      tokens.gutterLg,
                      bottomInset + tokens.gutterXl,
                    ),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: tokens.gutterMd,
                        mainAxisSpacing: tokens.gutterLg,
                        mainAxisExtent: extent,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) =>
                            PrisvaPosterSkeleton(width: posterWidth),
                        childCount: columns * 3,
                      ),
                    ),
                  )
                else if (items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.all(tokens.gutterLg),
                        child: _buildEmptyOrOfflineCard(
                          context,
                          state: state,
                          notifier: notifier,
                          activeQuery: activeQuery,
                        ),
                      ),
                    ),
                  )
                else ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterSm,
                      tokens.gutterLg,
                      tokens.gutterMd,
                    ),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: tokens.gutterMd,
                        mainAxisSpacing: tokens.gutterLg,
                        mainAxisExtent: extent,
                      ),
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final item = items[index];
                        final heroTag = 'hero_browse_${item.id}';
                        return PrisvaStaggerEntrance(
                          index: index,
                          child: PosterCard(
                            item: item,
                            heroTag: heroTag,
                            onTap: () => context.push(
                              Uri(
                                path: '/detail/${item.id}',
                                queryParameters: {'heroTag': heroTag},
                              ).toString(),
                            ),
                          ),
                        );
                      }, childCount: items.length),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterSm,
                      tokens.gutterLg,
                      bottomInset + tokens.gutterXl,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Center(
                        child: _buildFooter(tokens, state, notifier),
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildFooter(
    PrisvaTokens tokens,
    BrowsePaginatedState state,
    BrowsePaginationNotifier notifier,
  ) {
    if (state.isLoadingMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'Loading more titles...',
          style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
        ),
      );
    }
    if (state.loadMoreError != null) {
      return OutlinedButton.icon(
        onPressed: notifier.retryLoadMore,
        icon: const Icon(Icons.refresh_rounded, size: 16),
        label: Text(state.loadMoreError!),
      );
    }
    if (!state.hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'End of Catalog',
          style: tokens.metaLabel.copyWith(color: tokens.textMuted),
        ),
      );
    }
    return TextButton(
      onPressed: notifier.loadMore,
      child: Text(
        'Load More',
        style: tokens.metaLabel.copyWith(color: tokens.accentPrimary),
      ),
    );
  }

  Widget _filterChip({
    required PrisvaTokens tokens,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: EdgeInsets.only(right: tokens.gutterSm),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 36),
          padding: EdgeInsets.symmetric(
            horizontal: tokens.gutterMd,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: active ? tokens.accentPrimary : tokens.surface,
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            border: Border.all(
              color: active ? tokens.accentPrimary : tokens.borderHairline,
            ),
          ),
          child: Text(
            label,
            style: tokens.badgeMicro.copyWith(
              color: active ? tokens.onAccent : tokens.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _pickerChip({
    required PrisvaTokens tokens,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: EdgeInsets.only(right: tokens.gutterSm),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 36),
          padding: EdgeInsets.symmetric(
            horizontal: tokens.gutterMd,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: active ? tokens.accentPrimary : tokens.surface,
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            border: Border.all(
              color: active ? tokens.accentPrimary : tokens.borderHairline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: tokens.badgeMicro.copyWith(
                  color: active ? tokens.onAccent : tokens.textSecondary,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 14,
                color: active ? tokens.onAccent : tokens.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openGenreSheet(
    BuildContext context,
    String? currentGenre,
    BrowsePaginationNotifier notifier,
  ) {
    _showChoiceSheet(
      context,
      title: 'Filter by Genre',
      options: [
        (
          label: 'All Genres',
          selected: currentGenre == null,
          onSelect: () => notifier.setGenre(null),
        ),
        for (final g in _commonGenres)
          (
            label: g,
            selected: currentGenre == g,
            onSelect: () => notifier.setGenre(g),
          ),
      ],
    );
  }

  void _openLanguageSheet(
    BuildContext context,
    String? currentLang,
    BrowsePaginationNotifier notifier,
  ) {
    _showChoiceSheet(
      context,
      title: 'Filter by Language',
      options: [
        (
          label: 'All Languages',
          selected: currentLang == null,
          onSelect: () => notifier.setLanguage(null),
        ),
        for (final lang in kSupportedContentLanguages)
          (
            label: lang.nativeLabel == lang.name
                ? lang.name
                : '${lang.nativeLabel} · ${lang.name}',
            selected: currentLang == lang.code,
            onSelect: () => notifier.setLanguage(lang.code),
          ),
      ],
    );
  }

  void _openDecadeSheet(
    BuildContext context,
    int? currentDecade,
    BrowsePaginationNotifier notifier,
  ) {
    _showChoiceSheet(
      context,
      title: 'Filter by Decade',
      options: [
        (
          label: 'All Years',
          selected: currentDecade == null,
          onSelect: () => notifier.setDecade(null),
        ),
        for (final d in _decades)
          (
            label: '${d}s',
            selected: currentDecade == d,
            onSelect: () => notifier.setDecade(d),
          ),
      ],
    );
  }

  void _openSeasonSheet(
    BuildContext context,
    String? currentSeason,
    BrowsePaginationNotifier notifier,
  ) {
    final nowSeason = HomePersonalizationEngine.currentAnimeSeason();
    final year = nowSeason.year;
    final seasons = ['WINTER', 'SPRING', 'SUMMER', 'FALL'];
    _showChoiceSheet(
      context,
      title: 'Filter by Anime Season ($year)',
      options: [
        (
          label: 'All Seasons',
          selected: currentSeason == null,
          onSelect: () => notifier.setAnimeSeason(null, null),
        ),
        for (final s in seasons)
          (
            label: '${s[0]}${s.substring(1).toLowerCase()} $year',
            selected: currentSeason == s,
            onSelect: () => notifier.setAnimeSeason(s, year),
          ),
      ],
    );
  }

  void _showChoiceSheet(
    BuildContext context, {
    required String title,
    required List<({String label, bool selected, VoidCallback onSelect})>
    options,
  }) {
    final tokens = context.tokens;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: tokens.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusSheet),
        ),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterSm,
            tokens.gutterLg,
            tokens.gutterLg,
          ),
          child: SingleChildScrollView(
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
                      color: tokens.borderHairline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(title, style: tokens.titleSection),
                SizedBox(height: tokens.gutterMd),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterSm,
                  children: options.map((opt) {
                    return ChoiceChip(
                      label: Text(opt.label),
                      selected: opt.selected,
                      selectedColor: tokens.accentPrimary,
                      labelStyle: tokens.metaLabel.copyWith(
                        color: opt.selected
                            ? tokens.onAccent
                            : tokens.textPrimary,
                      ),
                      onSelected: (_) {
                        Navigator.of(ctx).pop();
                        opt.onSelect();
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static double _posterExtent(
    BuildContext context,
    double maxWidth,
    int columns,
    PrisvaTokens tokens,
  ) {
    final horizontalPadding = tokens.gutterLg * 2;
    final totalSpacing = tokens.gutterMd * (columns - 1);
    final cardWidth = (maxWidth - horizontalPadding - totalSpacing) / columns;
    final posterHeight = cardWidth * 1.5;
    final textHeight = MediaQuery.textScalerOf(context).scale(42) + 12;
    return posterHeight + textHeight;
  }

  Widget _buildEmptyOrOfflineCard(
    BuildContext context, {
    required BrowsePaginatedState state,
    required BrowsePaginationNotifier notifier,
    required BrowseQueryConfig activeQuery,
  }) {
    final creds = ref.watch(metadataCredentialsProvider);
    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);

    if (!useDemoSeed &&
        !creds.hasTmdbKey &&
        activeQuery.mediaType != MediaType.anime &&
        !state.hasCustomFilters) {
      return PrisvaStatusView(
        icon: Icons.key_outlined,
        showBrandEmblem: true,
        title: 'Connect TMDB Key',
        message: 'Add your free personal TMDB key in Sources → Metadata & API Keys to browse Movies and TV Series.',
        primaryLabel: 'Setup TMDB Key',
        primaryIcon: Icons.settings_outlined,
        onPrimaryTap: () => context.push('/settings/metadata'),
        secondaryLabel: 'Open Offline',
        secondaryIcon: Icons.download_done_rounded,
        onSecondaryTap: () => context.go('/offline'),
      );
    }

    if (state.hasCustomFilters) {
      return PrisvaStatusView(
        icon: Icons.filter_alt_off_outlined,
        title: 'No Titles Matched Filters',
        message: 'Try clearing active filters or searching another title.',
        primaryLabel: 'Reset Filters',
        primaryIcon: Icons.clear_all_rounded,
        onPrimaryTap: () {
          _searchController.clear();
          notifier.clearFilters();
        },
        secondaryLabel: 'Retry',
        secondaryIcon: Icons.refresh_rounded,
        onSecondaryTap: () => _checkAndRetry(notifier),
      );
    }

    return PrisvaStatusView(
      icon: Icons.wifi_off_rounded,
      showBrandEmblem: true,
      title: 'Check Your Internet Connection',
      message: state.errorMessage ?? 'Unable to load live titles right now. Check Wi-Fi or mobile data and try again.',
      primaryLabel: 'Check & Retry',
      isChecking: _checkingInternet,
      onPrimaryTap: () => _checkAndRetry(notifier),
      secondaryLabel: 'Open Offline',
      secondaryIcon: Icons.download_done_rounded,
      onSecondaryTap: () => context.go('/offline'),
    );
  }
}
