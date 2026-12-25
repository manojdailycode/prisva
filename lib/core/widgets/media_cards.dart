import 'package:cached_network_image/cached_network_image.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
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
    this.memCacheWidth = 480,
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

    final loadingSurface = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tokens.surfaceElevated, tokens.surface],
        ),
      ),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        CachedNetworkImage(
          imageUrl: validatedUri.toString(),
          fit: BoxFit.cover,
          memCacheWidth: memCacheWidth,
          filterQuality: FilterQuality.medium,
          fadeInDuration: const Duration(milliseconds: 240),
          fadeInCurve: Curves.easeOutCubic,
          placeholder: (_, _) => loadingSurface,
          errorWidget: (_, _, _) => fallback,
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

/// 2:3 vertical poster card with tactile press physics, strict badge limit (<= 1),
/// optional shared-element [Hero] transition, and zero `0.0` unrated leaks.
class PosterCard extends StatefulWidget {
  const PosterCard({
    super.key,
    required this.item,
    required this.onTap,
    this.onLongPress,
    this.enableLongPressMenu = true,
    this.badgeOverride,
    this.progressFraction,
    this.heroTag,
  });

  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool enableLongPressMenu;
  final String? badgeOverride;
  final double? progressFraction;
  final String? heroTag;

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
    final noMotion = MediaQuery.disableAnimationsOf(context);

    final metaSubline = upcoming
        ? '${widget.item.year} · Upcoming'
        : (widget.item.rating > 0
              ? '${widget.item.year} · ★ ${widget.item.rating.toStringAsFixed(1)}'
              : '${widget.item.year}');

    Widget posterFrame = Container(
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
            imageUrl: widget.item.posterUrl ?? widget.item.backdropUrl,
            memCacheWidth: 440,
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
                  horizontal: tokens.gutterSm,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: highlightUpcoming
                      ? tokens.accentPrimary
                      : tokens.scrimTop.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  border: highlightUpcoming
                      ? null
                      : Border.all(
                          color: tokens.heroTextPrimary.withValues(alpha: 0.22),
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
          if (widget.progressFraction != null && widget.progressFraction! > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                height: 3.5,
                color: tokens.scrimTop,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: widget.progressFraction!.clamp(0.05, 1.0),
                  child: Container(color: tokens.accentPrimary),
                ),
              ),
            ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _pressed && !noMotion ? 0.14 : 0.0,
                duration: PrisvaMotion.tapFeedback,
                child: ColoredBox(color: tokens.heroTextPrimary),
              ),
            ),
          ),
        ],
      ),
    );

    if (widget.heroTag != null && !noMotion) {
      posterFrame = Hero(
        tag: widget.heroTag!,
        flightShuttleBuilder: (_, animation, _, _, toHeroContext) => Material(
          type: MaterialType.transparency,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusCard),
            child: PrisvaArtworkSurface(
              colors: widget.item.accentColors,
              title: widget.item.title,
              imageUrl: widget.item.posterUrl ?? widget.item.backdropUrl,
              memCacheWidth: 440,
              showVignette: false,
            ),
          ),
        ),
        child: posterFrame,
      );
    }

    return RepaintBoundary(
      child: GestureDetector(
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
          scale: _pressed && !noMotion ? 0.96 : 1.0,
          duration: const Duration(milliseconds: 85),
          curve: Curves.easeOutCubic,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(aspectRatio: 2 / 3, child: posterFrame),
              SizedBox(height: tokens.gutterXs),
              Text(
                widget.item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.titleCard,
              ),
              Text(
                metaSubline,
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

/// 3:4 Top 10 Ranked card with oversized editorial rank numeral.
class Top10RankedCard extends StatefulWidget {
  const Top10RankedCard({
    super.key,
    required this.item,
    required this.rank,
    required this.onTap,
    this.heroTag,
  });

  final MediaItem item;
  final int rank;
  final VoidCallback onTap;
  final String? heroTag;

  @override
  State<Top10RankedCard> createState() => _Top10RankedCardState();
}

class _Top10RankedCardState extends State<Top10RankedCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final noMotion = MediaQuery.disableAnimationsOf(context);
    final metaLine = widget.item.rating > 0
        ? '${widget.item.year} · ★ ${widget.item.rating.toStringAsFixed(1)}'
        : '${widget.item.year}';

    Widget artwork = Container(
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
            imageUrl: widget.item.posterUrl ?? widget.item.backdropUrl,
            memCacheWidth: 480,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.56, 1.0],
                colors: [
                  Colors.transparent,
                  tokens.scrimTop.withValues(alpha: 0.72),
                ],
              ),
            ),
          ),
          Positioned(
            left: 10,
            bottom: 4,
            child: Stack(
              children: [
                Text(
                  '${widget.rank}',
                  style: TextStyle(
                    fontSize: 48,
                    height: 1.0,
                    fontWeight: FontWeight.w900,
                    foreground: Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = 3.2
                      ..color = tokens.accentPrimary,
                  ),
                ),
                Text(
                  '${widget.rank}',
                  style: TextStyle(
                    fontSize: 48,
                    height: 1.0,
                    fontWeight: FontWeight.w900,
                    color: tokens.heroTextPrimary.withValues(alpha: 0.96),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (widget.heroTag != null && !noMotion) {
      artwork = Hero(
        tag: widget.heroTag!,
        flightShuttleBuilder: (_, animation, _, _, _) => Material(
          type: MaterialType.transparency,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusCard),
            child: PrisvaArtworkSurface(
              colors: widget.item.accentColors,
              title: widget.item.title,
              imageUrl: widget.item.posterUrl ?? widget.item.backdropUrl,
              memCacheWidth: 480,
              showVignette: false,
            ),
          ),
        ),
        child: artwork,
      );
    }

    return RepaintBoundary(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        onLongPress: () {
          HapticFeedback.mediumImpact();
          showMediaQuickActionsSheet(context, item: widget.item);
        },
        child: AnimatedScale(
          scale: _pressed && !noMotion ? 0.96 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(aspectRatio: 3 / 4, child: artwork),
              SizedBox(height: tokens.gutterXs),
              Text(
                widget.item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.titleCard,
              ),
              Text(
                metaLine,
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

/// 16:9 Widescreen Spotlight card with inline Trailer button and subtle 3D touch tilt.
class SpotlightWideCard extends StatefulWidget {
  const SpotlightWideCard({
    super.key,
    required this.item,
    required this.width,
    required this.onTap,
    required this.onTrailerTap,
    this.enable3dTilt = true,
  });

  final MediaItem item;
  final double width;
  final VoidCallback onTap;
  final VoidCallback onTrailerTap;
  final bool enable3dTilt;

  @override
  State<SpotlightWideCard> createState() => _SpotlightWideCardState();
}

class _SpotlightWideCardState extends State<SpotlightWideCard> {
  bool _pressed = false;
  Offset _tilt = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final noMotion = MediaQuery.disableAnimationsOf(context);
    final useTilt = widget.enable3dTilt && !noMotion;

    final matrix = Matrix4.identity();
    if (useTilt) {
      matrix.setEntry(3, 2, 0.0012);
      matrix.rotateX(_tilt.dy * 0.08);
      matrix.rotateY(-_tilt.dx * 0.08);
    }

    return SizedBox(
      width: widget.width,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) {
          setState(() {
            _pressed = true;
            if (useTilt) {
              final dx = ((d.localPosition.dx / widget.width) - 0.5) * 2;
              final dy =
                  ((d.localPosition.dy / (widget.width * 9 / 16)) - 0.5) * 2;
              _tilt = Offset(dx.clamp(-1.0, 1.0), dy.clamp(-1.0, 1.0));
            }
          });
        },
        onTapUp: (_) => setState(() {
          _pressed = false;
          _tilt = Offset.zero;
        }),
        onTapCancel: () => setState(() {
          _pressed = false;
          _tilt = Offset.zero;
        }),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        onLongPress: () {
          HapticFeedback.mediumImpact();
          showMediaQuickActionsSheet(context, item: widget.item);
        },
        child: AnimatedScale(
          scale: _pressed && !noMotion ? 0.97 : 1.0,
          duration: PrisvaMotion.resolveDuration(
            context,
            PrisvaMotion.tapFeedback,
          ),
          curve: PrisvaMotion.standardCurve,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            transform: matrix,
            transformAlignment: Alignment.center,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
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
                          imageUrl:
                              widget.item.backdropUrl ?? widget.item.posterUrl,
                          memCacheWidth: 720,
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const [0.38, 1.0],
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.78),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 10,
                          right: 10,
                          bottom: 10,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  widget.item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.titleCard.copyWith(
                                    color: tokens.heroTextPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: widget.onTrailerTap,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.accentPrimary,
                                    borderRadius: BorderRadius.circular(
                                      tokens.radiusPill,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        CupertinoIcons.play_fill,
                                        size: 13,
                                        color: tokens.onAccent,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Trailer',
                                        style: tokens.badgeMicro.copyWith(
                                          color: tokens.onAccent,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: tokens.gutterXs),
                Text(
                  widget.item.genres.isNotEmpty
                      ? '${widget.item.year} · ${widget.item.genres.take(2).join(' · ')}'
                      : '${widget.item.year}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.metaLabel,
                ),
              ],
            ),
          ),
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
    final noMotion = MediaQuery.disableAnimationsOf(context);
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
          scale: _pressed && !noMotion ? 0.96 : 1.0,
          duration: PrisvaMotion.resolveDuration(
            context,
            PrisvaMotion.tapFeedback,
          ),
          curve: PrisvaMotion.standardCurve,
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
                        memCacheWidth: 640,
                        icon: CupertinoIcons.play_circle,
                      ),
                      Positioned(
                        right: tokens.gutterSm,
                        bottom: tokens.gutterSm + 4,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: tokens.scrimTop.withValues(alpha: 0.72),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: tokens.heroTextPrimary.withValues(
                                alpha: 0.28,
                              ),
                            ),
                          ),
                          child: Icon(
                            CupertinoIcons.play_fill,
                            size: 13,
                            color: tokens.heroTextPrimary,
                          ),
                        ),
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
                      Positioned.fill(
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            opacity: _pressed && !noMotion ? 0.14 : 0.0,
                            duration: PrisvaMotion.tapFeedback,
                            child: ColoredBox(color: tokens.heroTextPrimary),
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
