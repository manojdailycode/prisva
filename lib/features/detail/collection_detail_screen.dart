import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

/// Apple TV+ / Infuse-style Franchise Collection Screen showing every film in a
/// TMDB Collection (e.g. Spider-Man (MCU) Collection, Dune Collection) in release order.
class CollectionDetailScreen extends ConsumerWidget {
  const CollectionDetailScreen({super.key, required this.collectionId});

  final int collectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final asyncCollection = ref.watch(collectionDetailProvider(collectionId));
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: PrisvaAsyncFadeSwitcher(
        child: KeyedSubtree(
          key: ValueKey<String>(
            asyncCollection.isLoading && !asyncCollection.hasValue
                ? 'collection_loading'
                : (asyncCollection.hasError
                      ? 'collection_error'
                      : 'collection_data'),
          ),
          child: asyncCollection.when(
            loading: () => PrisvaCollectionDetailSkeleton(
              onBack: () =>
                  context.canPop() ? context.pop() : context.go('/home'),
            ),
            error: (_, _) => SafeArea(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(tokens.gutterLg),
                  child: PrisvaStatusView(
                    icon: Icons.wifi_off_rounded,
                    showBrandEmblem: true,
                    title: 'Collection Unavailable',
                    message: 'Check your internet connection or TMDB key and try again.',
                    primaryLabel: 'Try Again',
                    onPrimaryTap: () =>
                        ref.invalidate(collectionDetailProvider(collectionId)),
                    secondaryLabel: 'Go Back',
                    secondaryIcon: Icons.arrow_back_rounded,
                    onSecondaryTap: () =>
                        context.canPop() ? context.pop() : context.go('/home'),
                  ),
                ),
              ),
            ),
            data: (collection) {
              if (collection == null) {
                return SafeArea(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(tokens.gutterLg),
                      child: PrisvaStatusView(
                        icon: Icons.collections_bookmark_outlined,
                        showBrandEmblem: true,
                        title: 'Collection unavailable',
                        message: 'Check your TMDB API key or internet connection in Sources.',
                        primaryLabel: 'Retry',
                        onPrimaryTap: () => ref.invalidate(
                          collectionDetailProvider(collectionId),
                        ),
                        secondaryLabel: 'Go Back',
                        secondaryIcon: Icons.arrow_back_rounded,
                        onSecondaryTap: () => context.canPop()
                            ? context.pop()
                            : context.go('/home'),
                      ),
                    ),
                  ),
                );
              }

              final years = collection.parts
                  .map((p) => p.year)
                  .where((y) => y > 1900)
                  .toList();
              final yearSpan = years.isEmpty
                  ? ''
                  : (years.first == years.last
                        ? '${years.first}'
                        : '${years.first}–${years.last}');

              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 290 + topInset,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          PrisvaArtworkSurface(
                            colors: MediaItem.defaultArtworkColors,
                            title: collection.name,
                            imageUrl:
                                collection.backdropUrl ?? collection.posterUrl,
                            memCacheWidth: 1280,
                            showVignette: false,
                            icon: Icons.collections_bookmark_outlined,
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  tokens.canvas.withValues(alpha: 0.2),
                                  tokens.canvas.withValues(alpha: 0.78),
                                  tokens.canvas,
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            top: topInset + tokens.gutterMd,
                            left: tokens.gutterLg,
                            child: GlassCircleButton(
                              size: 44,
                              icon: Icons.arrow_back_ios_new_rounded,
                              semanticLabel: 'Back',
                              iconColor: tokens.textPrimary,
                              onTap: () => context.canPop()
                                  ? context.pop()
                                  : context.go('/home'),
                            ),
                          ),
                          Positioned(
                            left: tokens.gutterLg,
                            right: tokens.gutterLg,
                            bottom: tokens.gutterMd,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  collection.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.displayHero,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  yearSpan.isEmpty
                                      ? '${collection.parts.length} Films'
                                      : '${collection.parts.length} Films · $yearSpan',
                                  style: tokens.metaLabel.copyWith(
                                    color: tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterSm,
                      tokens.gutterLg,
                      bottomInset + tokens.gutterXl,
                    ),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        if (collection.overview.isNotEmpty) ...[
                          Text(
                            collection.overview,
                            style: tokens.bodyPrimary.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                          SizedBox(height: tokens.gutterLg),
                        ],
                        Text('In Release Order', style: tokens.titleSection),
                        SizedBox(height: tokens.gutterMd),
                        ...collection.parts.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final part = entry.value;
                          return Padding(
                            padding: EdgeInsets.only(bottom: tokens.gutterMd),
                            child: PrisvaStaggerEntrance(
                              index: idx,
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
                                  onTap: () =>
                                      context.push('/detail/${part.id}'),
                                  child: Padding(
                                    padding: EdgeInsets.all(tokens.gutterMd),
                                    child: Row(
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            tokens.radiusSm,
                                          ),
                                          child: SizedBox(
                                            width: 56,
                                            height: 84,
                                            child: PrisvaArtworkSurface(
                                              colors: part.accentColors,
                                              title: part.title,
                                              imageUrl: part.posterUrl,
                                              memCacheWidth: 280,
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
                                                'Part ${idx + 1} · ${part.year}',
                                                style: tokens.badgeMicro
                                                    .copyWith(
                                                      color:
                                                          tokens.accentPrimary,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                part.title,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: tokens.titleCard,
                                              ),
                                              if (part.synopsis.isNotEmpty) ...[
                                                const SizedBox(height: 4),
                                                Text(
                                                  part.synopsis,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: tokens.metaLabel
                                                      .copyWith(
                                                        color: tokens
                                                            .textSecondary,
                                                      ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          color: tokens.textSecondary,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ]),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
