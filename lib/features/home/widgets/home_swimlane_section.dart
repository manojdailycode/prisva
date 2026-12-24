import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/data/metadata/home_sections_repository.dart';
import 'package:prisva_app/domain/entities/home_section_config.dart';
import 'package:prisva_app/features/detail/in_app_trailer_sheet.dart';

enum HomeRailVisualStyle { poster23, top10Ranked, spotlight169 }

/// Lazy horizontal discovery swimlane backed by [homeSectionItemsProvider].
/// Supports standard 2:3 posters, 3:4 Top 10 Ranked cards, and 16:9 Spotlight
/// cards with collision-safe Hero tags and staggered entrance animations.
class HomeSwimlaneSection extends ConsumerWidget {
  const HomeSwimlaneSection({
    super.key,
    required this.config,
    required this.posterWidth,
    required this.swimlaneHeight,
    this.railStyle = HomeRailVisualStyle.poster23,
  });

  final HomeSectionConfig config;
  final double posterWidth;
  final double swimlaneHeight;
  final HomeRailVisualStyle railStyle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final asyncItems = ref.watch(homeSectionItemsProvider(config));
    final themeState = ref.watch(themeControllerProvider);
    final noMotion = MediaQuery.disableAnimationsOf(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final textHeight = MediaQuery.textScalerOf(context).scale(42) + 14;

    return asyncItems.when(
      loading: () => _buildLoadingPlaceholder(context, tokens),
      error: (_, _) => _buildRetryRow(context, ref, tokens),
      data: (items) {
        if (items.isEmpty) {
          return const SizedBox.shrink();
        }
        final isTop10 =
            railStyle == HomeRailVisualStyle.top10Ranked && items.length >= 5;
        final isSpotlight = railStyle == HomeRailVisualStyle.spotlight169;
        final visible = items.take(isTop10 ? 10 : 14).toList();

        final double effectiveHeight;
        if (isTop10) {
          final w = PrisvaLayout.top10CardWidth(
            screenWidth,
            preset: themeState.cardSizePreset,
          );
          effectiveHeight = (w * 4 / 3) + textHeight;
        } else if (isSpotlight) {
          final w = PrisvaLayout.spotlightCardWidth(screenWidth);
          effectiveHeight = (w * 9 / 16) + textHeight * 0.72;
        } else {
          effectiveHeight = swimlaneHeight;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                tokens.gutterLg,
                tokens.gutterXl,
                tokens.gutterLg,
                tokens.gutterMd,
              ),
              child: _SwimlaneHeader(
                title: isTop10 ? 'Top 10 · ${config.title}' : config.title,
                subtitle: config.subtitleBadge,
                onActionTap: () => context.push(
                  '/browse/${config.browseQuery.categorySlug}',
                  extra: config.browseQuery,
                ),
              ),
            ),
            RepaintBoundary(
              child: SizedBox(
                height: effectiveHeight,
                child: ListView.separated(
                  padding: EdgeInsets.symmetric(horizontal: tokens.gutterLg),
                  scrollDirection: Axis.horizontal,
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => SizedBox(width: tokens.gutterMd),
                  itemBuilder: (context, index) {
                    final item = visible[index];
                    final heroTag = themeState.enableHeroTransitions
                        ? 'hero_${config.id}_${item.id}'
                        : null;

                    void openDetail() {
                      final uri = heroTag != null
                          ? Uri(
                              path: '/detail/${item.id}',
                              queryParameters: {'heroTag': heroTag},
                            ).toString()
                          : '/detail/${item.id}';
                      context.push(uri);
                    }

                    Widget card;
                    if (isTop10) {
                      final w = PrisvaLayout.top10CardWidth(
                        screenWidth,
                        preset: themeState.cardSizePreset,
                      );
                      card = SizedBox(
                        width: w,
                        child: Top10RankedCard(
                          item: item,
                          rank: index + 1,
                          heroTag: heroTag,
                          onTap: openDetail,
                        ),
                      );
                    } else if (isSpotlight) {
                      final w = PrisvaLayout.spotlightCardWidth(screenWidth);
                      card = SpotlightWideCard(
                        item: item,
                        width: w,
                        enable3dTilt: themeState.enable3dEffects,
                        onTap: openDetail,
                        onTrailerTap: () => showInAppTrailerSheet(
                          context,
                          item: item,
                          onWatchFull: openDetail,
                        ),
                      );
                    } else {
                      card = SizedBox(
                        width: posterWidth,
                        child: PosterCard(
                          item: item,
                          heroTag: heroTag,
                          onTap: openDetail,
                        ),
                      );
                    }

                    if (!noMotion && index < 6) {
                      return PrisvaStaggerEntrance(index: index, child: card);
                    }
                    return card;
                  },
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLoadingPlaceholder(BuildContext context, PrisvaTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterXl,
            tokens.gutterLg,
            tokens.gutterMd,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                config.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.titleSection,
              ),
              if (config.subtitleBadge != null &&
                  config.subtitleBadge!.isNotEmpty) ...[
                SizedBox(height: tokens.gutterXs),
                Text(
                  config.subtitleBadge!,
                  style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
                ),
              ],
            ],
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

  Widget _buildRetryRow(
    BuildContext context,
    WidgetRef ref,
    PrisvaTokens tokens,
  ) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.gutterLg,
        tokens.gutterXl,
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
          borderRadius: BorderRadius.circular(tokens.radiusCard),
          border: Border.all(color: tokens.borderHairline),
        ),
        child: Row(
          children: [
            Icon(Icons.wifi_off_rounded, size: 18, color: tokens.warning),
            SizedBox(width: tokens.gutterSm),
            Expanded(
              child: Text(
                '${config.title} unavailable',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.metaLabel.copyWith(color: tokens.textPrimary),
              ),
            ),
            SizedBox(width: tokens.gutterSm),
            GlassPillButton(
              label: 'Retry',
              icon: Icons.refresh_rounded,
              minHeight: 36,
              horizontalPadding: 12,
              onTap: () => ref.invalidate(homeSectionItemsProvider(config)),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwimlaneHeader extends StatelessWidget {
  const _SwimlaneHeader({
    required this.title,
    this.subtitle,
    required this.onActionTap,
  });

  final String title;
  final String? subtitle;
  final VoidCallback onActionTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.titleSection,
              ),
              if (subtitle != null && subtitle!.isNotEmpty)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
                ),
            ],
          ),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onActionTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Text(
              'See All ›',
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
