part of '../media_detail_screen.dart';

extension _DetailMovieSeriesSections on _MediaDetailScreenState {
  List<Widget> _buildMovieBody(
    BuildContext context,
    MediaDetailBundle bundle,
    bool upcoming,
  ) {
    final tokens = context.tokens;
    return [
      if (!upcoming)
        Material(
          color: tokens.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusCard),
            side: BorderSide(color: tokens.borderHairline),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: Icon(CupertinoIcons.film, color: tokens.accentPrimary),
            title: Text(
              bundle.techSummary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.metaLabel.copyWith(color: tokens.textPrimary),
            ),
            trailing: Icon(
              CupertinoIcons.chevron_forward,
              size: 18,
              color: tokens.textSecondary,
            ),
            onTap: () => showStreamPickerSheet(
              context,
              bundle: bundle,
              onSelectStream: (stream) =>
                  _openPlayer(context, bundle, stream: stream),
            ),
          ),
        ),
      if (bundle.collectionTitle != null) ...[
        SizedBox(height: tokens.gutterMd),
        Material(
          color: tokens.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusCard),
            side: BorderSide(color: tokens.borderHairline),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: bundle.collectionPosterUrl != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                    child: SizedBox(
                      width: 38,
                      height: 54,
                      child: PrisvaArtworkSurface(
                        colors: bundle.item.accentColors,
                        title: bundle.collectionTitle!,
                        imageUrl: bundle.collectionPosterUrl,
                        memCacheWidth: 160,
                        showVignette: false,
                      ),
                    ),
                  )
                : Icon(
                    Icons.collections_bookmark_outlined,
                    color: tokens.accentPrimary,
                  ),
            title: Text(bundle.collectionTitle!, style: tokens.titleCard),
            subtitle: Text(
              bundle.collectionSubtitle ?? 'Franchise Collection',
              style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: tokens.textSecondary,
            ),
            onTap: () {
              if (bundle.collectionId != null) {
                context.push('/collection/${bundle.collectionId}');
              } else if (bundle.recommendations.isNotEmpty) {
                context.push('/detail/${bundle.recommendations.first.id}');
              } else {
                context.push('/search');
              }
            },
          ),
        ),
      ],
    ];
  }

  List<Widget> _buildSeriesBody(
    BuildContext context,
    MediaDetailBundle bundle,
  ) {
    final tokens = context.tokens;
    final defaultSeason = bundle.seasons.isNotEmpty ? bundle.seasons.first : 1;
    final tmdbId = bundle.item.tmdbId;
    final seasonAsync = (tmdbId != null && _selectedSeason != defaultSeason)
        ? ref.watch(
            seriesSeasonEpisodesProvider((
              tmdbId: tmdbId,
              season: _selectedSeason,
            )),
          )
        : null;
    final rawEpisodes =
        seasonAsync?.valueOrNull ??
        (_selectedSeason == defaultSeason
            ? bundle.episodes
            : const <EpisodeItem>[]);
    final eps = List<EpisodeItem>.from(rawEpisodes);
    eps.sort(
      (a, b) => _episodesDescending
          ? b.episodeNumber.compareTo(a.episodeNumber)
          : a.episodeNumber.compareTo(b.episodeNumber),
    );

    return [
      Row(
        children: [
          PopupMenuButton<int>(
            color: tokens.surfaceElevated,
            onSelected: (s) => _mutate(() => _selectedSeason = s),
            itemBuilder: (ctx) => bundle.seasons
                .map(
                  (s) => PopupMenuItem(
                    value: s,
                    child: Text('Season $s', style: tokens.titleCard),
                  ),
                )
                .toList(),
            child: GlassContainer(
              borderRadius: BorderRadius.circular(tokens.radiusPill),
              padding: EdgeInsets.symmetric(
                horizontal: tokens.gutterMd,
                vertical: 8,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Season $_selectedSeason', style: tokens.titleCard),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: tokens.textSecondary,
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          GlassCircleButton(
            size: 40,
            icon: Icons.swap_vert_rounded,
            semanticLabel: 'Sort episodes',
            iconColor: _episodesDescending
                ? tokens.onAccent
                : tokens.textPrimary,
            fillColor: _episodesDescending ? tokens.accentPrimary : null,
            onTap: () =>
                _mutate(() => _episodesDescending = !_episodesDescending),
          ),
        ],
      ),
      SizedBox(height: tokens.gutterMd),
      if (seasonAsync != null && seasonAsync.isLoading) ...[
        const PrisvaEpisodeRowSkeleton(),
        SizedBox(height: tokens.gutterMd),
        const PrisvaEpisodeRowSkeleton(),
        SizedBox(height: tokens.gutterMd),
        const PrisvaEpisodeRowSkeleton(),
      ] else if (eps.isEmpty)
        Padding(
          padding: EdgeInsets.symmetric(vertical: tokens.gutterLg),
          child: Text(
            'No episodes returned for Season $_selectedSeason yet.',
            style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
          ),
        )
      else
        ...eps.asMap().entries.map((entry) {
          final ep = entry.value;
          return Padding(
            padding: EdgeInsets.only(bottom: tokens.gutterMd),
            child: PrisvaStaggerEntrance(
              index: entry.key,
              child: _EpisodeRowCard(
                item: bundle.item,
                episode: ep,
                isNotified: _notifiedEpisodes.contains(ep.id),
                onNotifyTap: () {
                  _mutate(() => _notifiedEpisodes.add(ep.id));
                  showReleaseAlertsSignInSheet(context, item: bundle.item);
                },
                onPlayTap: () => _openPlayer(
                  context,
                  bundle,
                  episodeLabel: 'S${ep.seasonNumber} · E${ep.episodeNumber}',
                  seasonNumber: ep.seasonNumber,
                  episodeNumber: ep.episodeNumber,
                ),
                onDownloadTap: () => showDownloadOptionsSheet(
                  context,
                  item: bundle.item,
                  streams: bundle.streams,
                  episodeLabel: 'S${ep.seasonNumber} · E${ep.episodeNumber}',
                  seasonNumber: ep.seasonNumber,
                  episodeNumber: ep.episodeNumber,
                ),
                onLongPress: () => _showEpisodeActionsSheet(
                  context,
                  bundle,
                  ep,
                  ep.isReleased(),
                ),
              ),
            ),
          );
        }),
    ];
  }
}
