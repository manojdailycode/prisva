part of '../media_detail_screen.dart';

class _SubDubTogglePill extends StatelessWidget {
  const _SubDubTogglePill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? tokens.accentPrimary : Colors.transparent,
          borderRadius: BorderRadius.circular(tokens.radiusPill),
        ),
        child: Text(
          label,
          style: tokens.badgeMicro.copyWith(
            color: active ? tokens.onAccent : tokens.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: PrisvaMotion.resolveDuration(
            context,
            PrisvaMotion.stateShift,
          ),
          curve: PrisvaMotion.standardCurve,
          constraints: const BoxConstraints(minHeight: 36),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: active ? tokens.accentPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(tokens.radiusPill),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.metaLabel.copyWith(
              color: active ? tokens.onAccent : tokens.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _EpisodeRowCard extends StatelessWidget {
  const _EpisodeRowCard({
    required this.item,
    required this.episode,
    required this.isNotified,
    required this.onNotifyTap,
    required this.onPlayTap,
    required this.onDownloadTap,
    this.onLongPress,
  });

  final MediaItem item;
  final EpisodeItem episode;
  final bool isNotified;
  final VoidCallback onNotifyTap;
  final VoidCallback onPlayTap;
  final VoidCallback onDownloadTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final released = episode.isReleased();
    final epCode = 'E${episode.episodeNumber.toString().padLeft(2, '0')}';

    return Material(
      color: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusCard),
        side: BorderSide(
          color: episode.progress > 0 && !episode.isWatched
              ? tokens.accentPrimary.withValues(alpha: 0.45)
              : tokens.borderHairline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: released ? onPlayTap : onNotifyTap,
        onLongPress: onLongPress == null
            ? null
            : () {
                HapticFeedback.mediumImpact();
                onLongPress!();
              },
        child: Padding(
          padding: EdgeInsets.all(tokens.gutterMd),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(tokens.radiusSm),
                child: SizedBox(
                  width: 110,
                  height: 62,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PrisvaArtworkSurface(
                        colors: item.accentColors,
                        title: episode.title,
                        imageUrl:
                            episode.stillUrl ??
                            item.backdropUrl ??
                            item.posterUrl,
                        icon: Icons.play_circle_outline_rounded,
                      ),
                      if (!released)
                        Container(
                          color: tokens.scrimTop,
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: tokens.heroTextPrimary,
                          ),
                        )
                      else if (episode.isWatched)
                        Positioned(
                          top: 4,
                          right: 4,
                          child: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: tokens.scrimTop,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.check_rounded,
                              size: 12,
                              color: tokens.heroTextPrimary,
                            ),
                          ),
                        ),
                      if (episode.progress > 0)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: LinearProgressIndicator(
                            value: episode.progress.clamp(0.05, 1.0),
                            minHeight: 3,
                            backgroundColor: tokens.scrimTop,
                            color: tokens.accentPrimary,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: tokens.gutterMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: tokens.gutterXs,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (!released)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.warning.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(
                                tokens.radiusPill,
                              ),
                            ),
                            child: Text(
                              episode.formattedAirBadge(),
                              style: tokens.badgeMicro.copyWith(
                                color: tokens.warning,
                              ),
                            ),
                          )
                        else if (episode.isFiller)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.warning.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(
                                tokens.radiusPill,
                              ),
                            ),
                            child: Text(
                              'FILLER',
                              style: tokens.badgeMicro.copyWith(
                                color: tokens.warning,
                              ),
                            ),
                          ),
                        Text(
                          '${episode.runtimeMinutes}m',
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$epCode · ${episode.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.titleCard,
                    ),
                    Text(
                      episode.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.metaLabel.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: tokens.gutterXs),
              if (!released)
                GlassCircleButton(
                  size: 38,
                  icon: isNotified
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_none_rounded,
                  semanticLabel: 'Notify episode',
                  onTap: onNotifyTap,
                )
              else
                GlassCircleButton(
                  size: 38,
                  icon: Icons.download_outlined,
                  semanticLabel: 'Download episode',
                  onTap: onDownloadTap,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
