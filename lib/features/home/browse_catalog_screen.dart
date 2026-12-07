import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

enum _BrowseSort { trending, topRated, newest, upcoming }

/// Full responsive catalog grid opened when tapping `See All` on Home rails.
class BrowseCatalogScreen extends ConsumerStatefulWidget {
  const BrowseCatalogScreen({super.key, required this.category});

  final String category;

  @override
  ConsumerState<BrowseCatalogScreen> createState() =>
      _BrowseCatalogScreenState();
}

class _BrowseCatalogScreenState extends ConsumerState<BrowseCatalogScreen> {
  late _BrowseSort _sort;

  @override
  void initState() {
    super.initState();
    _sort = widget.category == 'upcoming'
        ? _BrowseSort.upcoming
        : _BrowseSort.trending;
  }

  String get _title {
    switch (widget.category) {
      case 'movies':
        return 'Trending Movies';
      case 'series':
        return 'Top TV Series';
      case 'anime':
        return 'Trending & Airing Anime';
      case 'upcoming':
        return 'Upcoming Releases';
      default:
        return 'Explore Catalog';
    }
  }

  List<MediaItem> _filterAndSort(List<MediaItem> all) {
    Iterable<MediaItem> filtered = all;
    switch (widget.category) {
      case 'movies':
        filtered = all.where((i) => i.type == MediaType.movie);
      case 'series':
        filtered = all.where((i) => i.type == MediaType.series);
      case 'anime':
        filtered = all.where((i) => i.type == MediaType.anime);
      case 'upcoming':
        filtered = all.where(
          (i) => i.isUpcoming() || i.nextEpisodeDate != null,
        );
      default:
        filtered = all;
    }

    final list = filtered.toList();
    switch (_sort) {
      case _BrowseSort.topRated:
        list.sort((a, b) => b.rating.compareTo(a.rating));
      case _BrowseSort.newest:
        list.sort((a, b) => b.year.compareTo(a.year));
      case _BrowseSort.upcoming:
        list.sort((a, b) {
          final da = a.releaseDate ?? a.nextEpisodeDate ?? DateTime(2099);
          final db = b.releaseDate ?? b.nextEpisodeDate ?? DateTime(2099);
          return da.compareTo(db);
        });
      case _BrowseSort.trending:
        break;
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final catalogAsync = ref.watch(liveCatalogProvider);
    final creds = ref.watch(metadataCredentialsProvider);
    final allItems = catalogAsync.valueOrNull ?? const <MediaItem>[];
    final items = _filterAndSort(allItems);
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final needsTmdbSetup =
        (widget.category == 'movies' || widget.category == 'series') &&
        !creds.hasTmdbKey &&
        items.isEmpty;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          final columns = PrisvaLayout.posterColumns(maxWidth);

          return CustomScrollView(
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
                          GlassCircleButton(
                            size: 44,
                            icon: Icons.arrow_back_ios_new_rounded,
                            semanticLabel: 'Back',
                            onTap: () => context.canPop()
                                ? context.pop()
                                : context.go('/home'),
                          ),
                          SizedBox(width: tokens.gutterMd),
                          Expanded(
                            child: Text(
                              _title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.titleSection,
                            ),
                          ),
                          GlassCircleButton(
                            size: 44,
                            icon: Icons.search_rounded,
                            semanticLabel: 'Search',
                            onTap: () => context.push('/search'),
                          ),
                        ],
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
                            children: [
                              _sortChip(
                                tokens,
                                'Trending',
                                _BrowseSort.trending,
                              ),
                              _sortChip(
                                tokens,
                                'Top Rated',
                                _BrowseSort.topRated,
                              ),
                              _sortChip(tokens, 'Newest', _BrowseSort.newest),
                              _sortChip(
                                tokens,
                                'Upcoming',
                                _BrowseSort.upcoming,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (catalogAsync.isLoading && allItems.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: CircularProgressIndicator(
                      color: tokens.accentPrimary,
                    ),
                  ),
                )
              else if (needsTmdbSetup)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.all(tokens.gutterLg),
                    child: Center(
                      child: GlassContainer(
                        padding: EdgeInsets.all(tokens.gutterXl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.key_outlined,
                              size: 36,
                              color: tokens.accentPrimary,
                            ),
                            SizedBox(height: tokens.gutterMd),
                            Text(
                              'Connect TMDB API Key',
                              style: tokens.titleSection,
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: tokens.gutterXs),
                            Text(
                              'Add your own free TMDB key in Settings to load real-time Movies, TV Series, Cast & Upcoming dates.',
                              textAlign: TextAlign.center,
                              style: tokens.metaLabel.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                            SizedBox(height: tokens.gutterLg),
                            GlassPillButton(
                              label: 'Open Metadata Settings',
                              icon: Icons.settings_outlined,
                              isPrimary: true,
                              onTap: () => context.push('/settings/metadata'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else if (items.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.all(tokens.gutterLg),
                    child: Center(
                      child: GlassContainer(
                        padding: EdgeInsets.all(tokens.gutterXl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.movie_filter_outlined,
                              size: 36,
                              color: tokens.textSecondary,
                            ),
                            SizedBox(height: tokens.gutterMd),
                            Text(
                              'No items available',
                              style: tokens.titleSection,
                            ),
                            SizedBox(height: tokens.gutterXs),
                            Text(
                              'Pull to refresh or switch sort options.',
                              style: tokens.metaLabel.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else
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
                        context,
                        maxWidth,
                        columns,
                        tokens,
                      ),
                    ),
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final item = items[index];
                      return PosterCard(
                        item: item,
                        onTap: () => context.push('/detail/${item.id}'),
                      );
                    }, childCount: items.length),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _sortChip(PrisvaTokens tokens, String label, _BrowseSort sort) {
    final active = _sort == sort;
    return Padding(
      padding: EdgeInsets.only(right: tokens.gutterSm),
      child: GestureDetector(
        onTap: () => setState(() => _sort = sort),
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
}
