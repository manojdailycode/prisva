import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/network/prisva_network_check.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/mock/mock_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/offline/local_player_launcher.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/search/search_controller.dart';

/// Universal Search screen aligned with `universal_search_liquid_platinum/code.html`.
class UniversalSearchScreen extends ConsumerStatefulWidget {
  const UniversalSearchScreen({super.key});

  @override
  ConsumerState<UniversalSearchScreen> createState() =>
      _UniversalSearchScreenState();
}

class _UniversalSearchScreenState extends ConsumerState<UniversalSearchScreen> {
  late final TextEditingController _textController;
  String? _activeGenrePreset;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(
      text: ref.read(universalSearchControllerProvider).query,
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _applyQuery(String value) {
    _textController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    ref.read(universalSearchControllerProvider.notifier).setQuery(value);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final state = ref.watch(universalSearchControllerProvider);
    final controller = ref.read(universalSearchControllerProvider.notifier);
    final repo = ref.watch(mockCatalogRepositoryProvider);
    final useDemoSeed = ref.watch(useDemoCatalogSeedProvider);
    final catalog =
        ref.watch(liveCatalogProvider).valueOrNull ??
        (useDemoSeed ? repo.fetchCatalog() : const <MediaItem>[]);
    final localFiles = ref.watch(offlineControllerProvider).localFiles;

    final normalizedQuery = state.query.trim().toLowerCase();
    final remoteAsync =
        normalizedQuery.length >= 2 && state.filter != MediaType.local
        ? ref.watch(liveRemoteSearchProvider(state.query.trim()))
        : (_activeGenrePreset != null && state.filter != MediaType.local
              ? ref.watch(liveGenreDiscoveryProvider(_activeGenrePreset!))
              : const AsyncData<List<MediaItem>>([]));
    final remoteItems = remoteAsync.valueOrNull ?? const <MediaItem>[];

    final combinedCatalog = <MediaItem>[];
    final seenIds = <String>{};
    for (final item in [...remoteItems, ...catalog]) {
      if (seenIds.add(item.id)) combinedCatalog.add(item);
    }

    final showBrowseLanding =
        normalizedQuery.isEmpty &&
        state.filter == MediaType.all &&
        _activeGenrePreset == null;

    final matchingCatalog = state.filter == MediaType.local
        ? const <MediaItem>[]
        : combinedCatalog.where((item) {
            final matchesType =
                state.filter == MediaType.all || item.type == state.filter;
            if (!matchesType) return false;
            if (_activeGenrePreset != null && normalizedQuery.isEmpty) {
              if (remoteItems.any((r) => r.id == item.id)) return true;
              final presetLower = _activeGenrePreset!.toLowerCase();
              if (presetLower.contains('4k') || presetLower.contains('top')) {
                return item.rating >= 7.2 || item.qualityBadge.contains('4K');
              }
              return item.genres.any(
                (g) => g.toLowerCase().contains(presetLower),
              );
            }
            if (normalizedQuery.isEmpty) return true;
            return item.title.toLowerCase().contains(normalizedQuery) ||
                item.genres.any(
                  (g) => g.toLowerCase().contains(normalizedQuery),
                ) ||
                item.qualityBadge.toLowerCase().contains(normalizedQuery);
          }).toList();

    final matchingFiles =
        (state.filter == MediaType.all || state.filter == MediaType.local)
        ? localFiles.where((f) {
            if (state.filter == MediaType.local && normalizedQuery.isEmpty) {
              return true;
            }
            if (normalizedQuery.isEmpty) return false;
            final tokensQuery = normalizedQuery.split(RegExp(r'\s+'));
            final haystack = '${f.fileName} ${f.folderLabel} ${f.codecBadge}'
                .toLowerCase();
            return tokensQuery.every(haystack.contains);
          }).toList()
        : const <LocalMediaFile>[];

    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          final columns = PrisvaLayout.posterColumns(maxWidth);

          return CustomScrollView(
            primary: false,
            scrollCacheExtent: const ScrollCacheExtent.pixels(600.0),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: _SearchHeader(
                  textController: _textController,
                  query: state.query,
                  selectedFilter: state.filter,
                  onQueryChanged: (v) {
                    if (v.trim().isNotEmpty && _activeGenrePreset != null) {
                      setState(() => _activeGenrePreset = null);
                    }
                    controller.setQuery(v);
                  },
                  onSubmitted: controller.submitQuery,
                  onClear: () {
                    setState(() => _activeGenrePreset = null);
                    _applyQuery('');
                  },
                  onCancel: () {
                    setState(() => _activeGenrePreset = null);
                    controller.resetAll();
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/home');
                    }
                  },
                  onFilterChanged: (f) {
                    setState(() => _activeGenrePreset = null);
                    controller.setFilter(f);
                  },
                ),
              ),
              if (showBrowseLanding)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    tokens.gutterLg,
                    tokens.gutterSm,
                    tokens.gutterLg,
                    bottomInset + tokens.gutterXl,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      if (state.recentSearches.isNotEmpty) ...[
                        Text('Recent Searches', style: tokens.titleSection),
                        SizedBox(height: tokens.gutterMd),
                        Wrap(
                          spacing: tokens.gutterSm,
                          runSpacing: tokens.gutterSm,
                          children: state.recentSearches
                              .map(
                                (chip) => _RecentSearchChip(
                                  label: chip,
                                  onTap: () => _applyQuery(chip),
                                  onRemove: () => controller.removeRecent(chip),
                                ),
                              )
                              .toList(),
                        ),
                        SizedBox(height: tokens.gutterXl),
                      ],
                      Text(
                        'Browse by Mood & Genre',
                        style: tokens.titleSection,
                      ),
                      SizedBox(height: tokens.gutterMd),
                      _GenreBentoGrid(
                        gradients: repo.searchBentoGradients(),
                        catalog: catalog,
                        localFiles: ref
                            .watch(offlineControllerProvider)
                            .localFiles,
                        onGenreTap: ({String? preset, MediaType? filter}) {
                          setState(() => _activeGenrePreset = preset);
                          if (filter != null) {
                            controller.setFilter(filter);
                          }
                        },
                      ),
                    ]),
                  ),
                )
              else if (remoteAsync.isLoading &&
                  matchingCatalog.isEmpty &&
                  matchingFiles.isEmpty)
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
                      mainAxisExtent: _posterExtent(
                        context: context,
                        maxWidth: maxWidth,
                        columns: columns,
                        tokens: tokens,
                      ),
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (_, _) => PrisvaPosterSkeleton(
                        width:
                            (maxWidth -
                                tokens.gutterLg * 2 -
                                tokens.gutterMd * (columns - 1)) /
                            columns,
                      ),
                      childCount: columns * 3,
                    ),
                  ),
                )
              else if (matchingCatalog.isEmpty && matchingFiles.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.all(tokens.gutterLg),
                    child: Center(
                      child: PrisvaStatusView(
                        icon: remoteAsync.hasError
                            ? Icons.wifi_off_rounded
                            : Icons.search_off_rounded,
                        showBrandEmblem: remoteAsync.hasError,
                        title: remoteAsync.hasError
                            ? 'Check Your Internet Connection'
                            : 'No matches found',
                        message: remoteAsync.hasError
                            ? 'Prisva couldn\'t reach online search feeds right now. Check Wi-Fi or mobile data and try again.'
                            : 'Try another title, genre, or switch filter pills.',
                        primaryLabel: remoteAsync.hasError
                            ? 'Check & Retry'
                            : 'Retry Search',
                        onPrimaryTap: () async {
                          final online = await PrisvaNetworkCheck.hasInternet();
                          if (normalizedQuery.length >= 2) {
                            ref.invalidate(
                              liveRemoteSearchProvider(state.query.trim()),
                            );
                          } else if (_activeGenrePreset != null) {
                            ref.invalidate(
                              liveGenreDiscoveryProvider(_activeGenrePreset!),
                            );
                          }
                          if (context.mounted && !online) {
                            PrisvaToast.show(
                              context,
                              'No internet connection — check Wi-Fi or mobile data.',
                              icon: Icons.wifi_off_rounded,
                              isError: true,
                            );
                          }
                        },
                        secondaryLabel: 'Reset Search',
                        secondaryIcon: Icons.clear_all_rounded,
                        onSecondaryTap: () {
                          _applyQuery('');
                          setState(() => _activeGenrePreset = null);
                          controller.setFilter(MediaType.all);
                        },
                      ),
                    ),
                  ),
                )
              else ...[
                if (remoteAsync.isLoading)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      0,
                      tokens.gutterLg,
                      tokens.gutterSm,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: PrisvaSkeletonBlock(
                        width: double.infinity,
                        height: 6,
                        borderRadius: tokens.radiusPill,
                      ),
                    ),
                  ),
                if (_activeGenrePreset != null)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterSm,
                      tokens.gutterLg,
                      tokens.gutterXs,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Exploring: $_activeGenrePreset',
                              style: tokens.titleSection,
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                setState(() => _activeGenrePreset = null),
                            child: Text(
                              'Clear',
                              style: tokens.metaLabel.copyWith(
                                color: tokens.accentPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (matchingFiles.isNotEmpty) ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterSm,
                      tokens.gutterLg,
                      tokens.gutterMd,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Text('Device Files', style: tokens.titleSection),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: tokens.gutterLg),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final file = matchingFiles[index];
                        return Padding(
                          padding: EdgeInsets.only(bottom: tokens.gutterMd),
                          child: _LocalFileResultCard(
                            file: file,
                            onTap: () =>
                                LocalPlayerLauncher.openFile(context, file),
                          ),
                        );
                      }, childCount: matchingFiles.length),
                    ),
                  ),
                ],
                if (matchingCatalog.isNotEmpty) ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterSm,
                      tokens.gutterLg,
                      tokens.gutterMd,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Catalog Matches',
                              style: tokens.titleSection,
                            ),
                          ),
                          Text(
                            '${matchingCatalog.length} found',
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      0,
                      tokens.gutterLg,
                      bottomInset + tokens.gutterXl,
                    ),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: tokens.gutterMd,
                        mainAxisSpacing: tokens.gutterLg,
                        mainAxisExtent: _posterExtent(
                          context: context,
                          maxWidth: maxWidth,
                          columns: columns,
                          tokens: tokens,
                        ),
                      ),
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final item = matchingCatalog[index];
                        final heroTag = 'hero_search_${item.id}';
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
                      }, childCount: matchingCatalog.length),
                    ),
                  ),
                ] else
                  SliverToBoxAdapter(
                    child: SizedBox(height: bottomInset + tokens.gutterXl),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  static double _posterExtent({
    required BuildContext context,
    required double maxWidth,
    required int columns,
    required PrisvaTokens tokens,
  }) {
    final cardWidth =
        (maxWidth - (tokens.gutterLg * 2) - (tokens.gutterMd * (columns - 1))) /
        columns;
    final posterHeight = cardWidth * 1.5;
    final textHeight = MediaQuery.textScalerOf(context).scale(42) + 12;
    return posterHeight + textHeight;
  }
}

class _SearchHeader extends StatelessWidget {
  const _SearchHeader({
    required this.textController,
    required this.query,
    required this.selectedFilter,
    required this.onQueryChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onCancel,
    required this.onFilterChanged,
  });

  final TextEditingController textController;
  final String query;
  final MediaType selectedFilter;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onCancel;
  final ValueChanged<MediaType> onFilterChanged;

  static const _filters = [
    (type: MediaType.all, label: 'All'),
    (type: MediaType.movie, label: 'Movies'),
    (type: MediaType.series, label: 'Series'),
    (type: MediaType.anime, label: 'Anime'),
    (type: MediaType.local, label: 'Device Files'),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final topInset = MediaQuery.paddingOf(context).top;

    return Container(
      color: tokens.canvas,
      padding: EdgeInsets.fromLTRB(
        tokens.gutterLg,
        topInset + tokens.gutterMd,
        tokens.gutterLg,
        tokens.gutterMd,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: GlassContainer(
                  height: 48,
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  padding: EdgeInsets.symmetric(horizontal: tokens.gutterMd),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: tokens.textSecondary,
                      ),
                      SizedBox(width: tokens.gutterSm),
                      Expanded(
                        child: TextField(
                          controller: textController,
                          onChanged: onQueryChanged,
                          onSubmitted: onSubmitted,
                          textInputAction: TextInputAction.search,
                          style: tokens.bodyPrimary,
                          decoration: InputDecoration(
                            isDense: true,
                            filled: false,
                            fillColor: Colors.transparent,
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            hintText: 'Movies, series, anime, files',
                            hintStyle: tokens.bodyPrimary.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                      ),
                      if (query.isNotEmpty)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: tokens.textSecondary,
                          ),
                          onPressed: onClear,
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: tokens.gutterSm),
              MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: PrisvaLayout.clampedChromeTextScaler(context),
                ),
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: EdgeInsets.symmetric(horizontal: tokens.gutterSm),
                  ),
                  onPressed: onCancel,
                  child: Text(
                    'Cancel',
                    style: tokens.titleCard.copyWith(color: tokens.textPrimary),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.gutterMd),
          MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: PrisvaLayout.clampedChromeTextScaler(context),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _filters.map((f) {
                  final active = f.type == selectedFilter;
                  return Padding(
                    padding: EdgeInsets.only(right: tokens.gutterSm),
                    child: GestureDetector(
                      onTap: () => onFilterChanged(f.type),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        constraints: const BoxConstraints(minHeight: 36),
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.gutterLg,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: active ? tokens.accentPrimary : tokens.surface,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                          border: active
                              ? null
                              : Border.all(color: tokens.borderHairline),
                        ),
                        child: Text(
                          f.label,
                          maxLines: 1,
                          softWrap: false,
                          style: tokens.metaLabel.copyWith(
                            fontWeight: FontWeight.w600,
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
          ),
        ],
      ),
    );
  }
}

class _RecentSearchChip extends StatelessWidget {
  const _RecentSearchChip({
    required this.label,
    required this.onTap,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GlassContainer(
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      padding: EdgeInsets.fromLTRB(tokens.gutterMd, 6, tokens.gutterSm, 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                label,
                style: tokens.metaLabel.copyWith(color: tokens.textPrimary),
              ),
            ),
          ),
          SizedBox(width: tokens.gutterXs),
          GestureDetector(
            onTap: onRemove,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.close_rounded,
                size: 16,
                color: tokens.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GenreBentoGrid extends StatelessWidget {
  const _GenreBentoGrid({
    required this.gradients,
    required this.catalog,
    required this.localFiles,
    required this.onGenreTap,
  });

  final List<List<Color>> gradients;
  final List<MediaItem> catalog;
  final List<LocalMediaFile> localFiles;
  final void Function({String? preset, MediaType? filter}) onGenreTap;

  String? _pickBackdrop({
    List<String> genreKeywords = const [],
    MediaType? type,
    int fallbackIdx = 0,
    required Set<String> usedUrls,
  }) {
    for (final item in catalog) {
      if (type != null && item.type != type) continue;
      if (genreKeywords.isNotEmpty &&
          !item.genres.any(
            (g) => genreKeywords.any(
              (kw) => g.toLowerCase().contains(kw.toLowerCase()),
            ),
          )) {
        continue;
      }
      final url = item.backdropUrl ?? item.posterUrl;
      if (url != null && url.isNotEmpty && !usedUrls.contains(url)) {
        usedUrls.add(url);
        return url;
      }
    }
    for (var i = 0; i < catalog.length; i++) {
      final candidate = catalog[(fallbackIdx + i) % catalog.length];
      final url = candidate.backdropUrl ?? candidate.posterUrl;
      if (url != null && url.isNotEmpty && !usedUrls.contains(url)) {
        usedUrls.add(url);
        return url;
      }
    }
    if (catalog.isNotEmpty) {
      final candidate = catalog[fallbackIdx % catalog.length];
      final url = candidate.backdropUrl ?? candidate.posterUrl;
      if (url != null && url.isNotEmpty) return url;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final usedUrls = <String>{};
    final sciFiImg = _pickBackdrop(
      genreKeywords: const ['Sci-Fi', 'Science Fiction'],
      fallbackIdx: 0,
      usedUrls: usedUrls,
    );
    final animeImg = _pickBackdrop(
      type: MediaType.anime,
      fallbackIdx: 1,
      usedUrls: usedUrls,
    );
    final fourKImg = _pickBackdrop(
      genreKeywords: const ['Action', 'Adventure'],
      type: MediaType.movie,
      fallbackIdx: 2,
      usedUrls: usedUrls,
    );
    final thrillerImg = _pickBackdrop(
      genreKeywords: const ['Thriller', 'Mystery', 'Crime', 'Drama'],
      fallbackIdx: 3,
      usedUrls: usedUrls,
    );
    String? localImg;
    for (final f in localFiles) {
      final u = f.backdropUrl ?? f.posterUrl;
      if (u != null && u.isNotEmpty) {
        localImg = u;
        break;
      }
    }
    localImg ??= _pickBackdrop(fallbackIdx: 4, usedUrls: usedUrls);

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _BentoCard(
                title: 'Sci-Fi',
                colors: gradients[0],
                imageUrl: sciFiImg,
                icon: CupertinoIcons.globe,
                onTap: () => onGenreTap(preset: 'Sci-Fi'),
              ),
            ),
            SizedBox(width: tokens.gutterMd),
            Expanded(
              child: _BentoCard(
                title: 'Anime Classics',
                colors: gradients[1],
                imageUrl: animeImg,
                icon: CupertinoIcons.sparkles,
                onTap: () => onGenreTap(filter: MediaType.anime),
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.gutterMd),
        Row(
          children: [
            Expanded(
              child: _BentoCard(
                title: '4K HDR',
                colors: gradients[2],
                imageUrl: fourKImg,
                icon: CupertinoIcons.tv,
                onTap: () => onGenreTap(preset: '4K HDR'),
              ),
            ),
            SizedBox(width: tokens.gutterMd),
            Expanded(
              child: _BentoCard(
                title: 'Thriller',
                colors: gradients[3],
                imageUrl: thrillerImg,
                icon: CupertinoIcons.film,
                onTap: () => onGenreTap(preset: 'Thriller'),
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.gutterMd),
        GestureDetector(
          onTap: () => onGenreTap(filter: MediaType.local),
          child: AspectRatio(
            aspectRatio: 21 / 9,
            child: Container(
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(tokens.radiusSheet),
                border: Border.all(color: tokens.borderHairline),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PrisvaArtworkSurface(
                    colors: gradients[4],
                    title: 'Local Device Files',
                    memCacheWidth: 800,
                    icon: Icons.folder_open_rounded,
                  ),
                  Positioned(
                    left: tokens.gutterMd,
                    right: tokens.gutterMd,
                    bottom: tokens.gutterMd,
                    child: Row(
                      children: [
                        Icon(
                          Icons.folder_open_rounded,
                          size: 20,
                          color: tokens.heroTextPrimary,
                        ),
                        SizedBox(width: tokens.gutterSm),
                        Expanded(
                          child: Text(
                            'Local Device Files',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.titleCard.copyWith(
                              color: tokens.heroTextPrimary,
                            ),
                          ),
                        ),
                        Text(
                          localFiles.isEmpty
                              ? 'MKV · HEVC'
                              : '${localFiles.length} ${localFiles.length == 1 ? 'File' : 'Files'} · MKV',
                          style: tokens.metaLabel.copyWith(
                            color: tokens.heroTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BentoCard extends StatelessWidget {
  const _BentoCard({
    required this.title,
    required this.colors,
    required this.icon,
    required this.onTap,
    this.imageUrl,
  });

  final String title;
  final List<Color> colors;
  final IconData icon;
  final VoidCallback onTap;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: Container(
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(tokens.radiusSheet),
            border: Border.all(color: tokens.borderHairline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PrisvaArtworkSurface(
                colors: colors,
                title: title,
                imageUrl: imageUrl,
                icon: icon,
              ),
              Positioned(
                left: tokens.gutterMd,
                right: tokens.gutterMd,
                bottom: tokens.gutterMd,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.titleCard.copyWith(
                          color: tokens.heroTextPrimary,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: tokens.heroTextSecondary,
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
}

class _LocalFileResultCard extends StatelessWidget {
  const _LocalFileResultCard({required this.file, required this.onTap});

  final LocalMediaFile file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusSheet),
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
                borderRadius: BorderRadius.circular(tokens.radiusCard),
                child: SizedBox(
                  width: 84,
                  height: 52,
                  child: PrisvaArtworkSurface(
                    colors: file.accentColors,
                    title: file.displayTitle,
                    imageUrl: file.backdropUrl ?? file.posterUrl,
                    memCacheWidth: 280,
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
                    const SizedBox(height: 2),
                    Text(
                      '${file.cleanFolderDisplay} · ${file.codecBadge} · ${file.sizeLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.metaLabel.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.play_circle_outline_rounded,
                color: tokens.accentPrimary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
