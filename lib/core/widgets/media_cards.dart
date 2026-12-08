import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/detail_action_sheets.dart';

/// Rich offline-safe cinema artwork surface used for mock/live posters & backdrops.
class PrisvaArtworkSurface extends StatelessWidget {
  const PrisvaArtworkSurface({
    super.key,
    required this.colors,
    required this.title,
    this.imageUrl,
    this.icon = Icons.movie_creation_outlined,
    this.memCacheWidth = 720,
    this.showVignette = true,
  });

  final List<Color> colors;
  final String title;
  final String? imageUrl;
  final IconData icon;
  final int memCacheWidth;
  final bool showVignette;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final validatedUri = imageUrl != null
        ? PrisvaSecurityGuard.validateMediaUri(imageUrl!)
        : null;

    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: const Alignment(0, -0.15),
            child: Icon(
              icon,
              size: 32,
              color: tokens.heroTextPrimary.withValues(alpha: 0.24),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  tokens.scrimTop.withValues(alpha: 0.72),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (validatedUri == null) return fallback;

    return Stack(
      fit: StackFit.expand,
      children: [
        fallback,
        CachedNetworkImage(
          imageUrl: validatedUri.toString(),
          fit: BoxFit.cover,
          memCacheWidth: memCacheWidth,
          filterQuality: FilterQuality.medium,
          fadeInDuration: const Duration(milliseconds: 220),
          placeholder: (_, _) => const SizedBox.shrink(),
          errorWidget: (_, _, _) => const SizedBox.shrink(),
        ),
        if (showVignette)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  tokens.scrimTop.withValues(alpha: 0.45),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// 2:3 vertical poster card with tactile press physics & strict badge limit (<= 1).
class PosterCard extends StatefulWidget {
  const PosterCard({
    super.key,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.enableLongPressMenu = true,
    this.badgeOverride,
    this.progressFraction,
  });

  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool enableLongPressMenu;
  final String? badgeOverride;
  final double? progressFraction;

  @override
  State<PosterCard> createState() => _PosterCardState();
}

class _PosterCardState extends State<PosterCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final upcoming = widget.item.isUpcoming();
    final hasOverride =
        widget.badgeOverride != null && widget.badgeOverride!.trim().isNotEmpty;
    final badgeText = hasOverride
        ? widget.badgeOverride!
        : (upcoming
              ? widget.item.formattedReleaseBadge()
              : widget.item.qualityBadge);
    final highlightUpcoming = !hasOverride && upcoming;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      onLongPress: widget.onLongPress != null
          ? () {
              HapticFeedback.mediumImpact();
              widget.onLongPress!();
            }
          : (widget.enableLongPressMenu
                ? () {
                    HapticFeedback.mediumImpact();
                    showMediaQuickActionsSheet(context, item: widget.item);
                  }
                : null),
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 2 / 3,
              child: Container(
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(tokens.radiusCard),
                  border: Border.all(color: tokens.borderHairline),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PrisvaArtworkSurface(
                      colors: widget.item.accentColors,
                      title: widget.item.title,
                      imageUrl:
                          widget.item.posterUrl ?? widget.item.backdropUrl,
                      icon: widget.item.type == MediaType.anime
                          ? Icons.auto_awesome_outlined
                          : Icons.movie_outlined,
                    ),
                    Positioned(
                      top: tokens.gutterSm,
                      right: tokens.gutterSm,
                      left: hasOverride ? tokens.gutterSm : null,
                      child: Align(
                        alignment: Alignment.topRight,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.gutterXs + 2,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: highlightUpcoming
                                ? tokens.accentPrimary
                                : tokens.scrimTop,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusSm,
                            ),
                            border: highlightUpcoming
                                ? null
                                : Border.all(
                                    color: tokens.heroTextPrimary.withValues(
                                      alpha: 0.16,
                                    ),
                                  ),
                          ),
                          child: Text(
                            badgeText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.badgeMicro.copyWith(
                              fontSize: 10.5,
                              color: highlightUpcoming
                                  ? tokens.onAccent
                                  : tokens.heroTextPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.progressFraction != null &&
                        widget.progressFraction! > 0)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          height: 3.5,
                          color: tokens.scrimTop,
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: widget.progressFraction!.clamp(
                              0.05,
                              1.0,
                            ),
                            child: Container(color: tokens.accentPrimary),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(height: tokens.gutterXs),
            Text(
              widget.item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.titleCard,
            ),
            Text(
              upcoming
                  ? '${widget.item.year} · Upcoming'
                  : '${widget.item.year} · ★ ${widget.item.rating.toStringAsFixed(1)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.metaLabel,
            ),
          ],
        ),
      ),
    );
  }
}

/// 16:9 Continue Watching card with crisp 3px accent progress bar.
class ContinueCard extends StatefulWidget {
  const ContinueCard({
    super.key,
    required this.item,
    required this.width,
    required this.onTap,
  });

  final ContinueWatchingItem item;
  final double width;
  final VoidCallback onTap;

  @override
  State<ContinueCard> createState() => _ContinueCardState();
}

class _ContinueCardState extends State<ContinueCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      width: widget.width,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _pressed ? 0.96 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PrisvaArtworkSurface(
                        colors: widget.item.accentColors,
                        title: widget.item.title,
                        imageUrl: widget.item.imageUrl,
                        memCacheWidth: 720,
                        icon: Icons.play_circle_outline_rounded,
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          height: 3.5,
                          color: tokens.scrimTop,
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: widget.item.progress.clamp(0.05, 1.0),
                            child: Container(color: tokens.accentPrimary),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: tokens.gutterXs),
              Text(
                widget.item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.titleCard,
              ),
              Text(
                widget.item.remainingLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.metaLabel,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
