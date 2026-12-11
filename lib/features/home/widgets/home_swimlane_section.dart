import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/data/metadata/home_sections_repository.dart';
import 'package:prisva_app/domain/entities/home_section_config.dart';

/// Lazy horizontal discovery swimlane backed by [homeSectionItemsProvider].
/// Auto-hides when empty, shows subtle static skeleton while loading, and offers
/// a one-tap retry pill on transient network errors.
class HomeSwimlaneSection extends ConsumerWidget {
  const HomeSwimlaneSection({
    super.key,
    required this.config,
    required this.posterWidth,
    required this.swimlaneHeight,
  });

  final HomeSectionConfig config;
  final double posterWidth;
  final double swimlaneHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final asyncItems = ref.watch(homeSectionItemsProvider(config));

    return asyncItems.when(
      loading: () => _buildLoadingPlaceholder(context, tokens),
      error: (_, _) => _buildRetryRow(context, ref, tokens),
      data: (items) {
        if (items.isEmpty) {
          return const SizedBox.shrink();
        }
        final visible = items.take(14).toList();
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
                title: config.title,
                subtitle: config.subtitleBadge,
                onActionTap: () => context.push(
                  '/browse/${config.browseQuery.categorySlug}',
                  extra: config.browseQuery,
                ),
              ),
            ),
            RepaintBoundary(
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
