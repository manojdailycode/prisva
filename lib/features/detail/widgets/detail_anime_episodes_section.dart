part of '../media_detail_screen.dart';

extension _DetailAnimeEpisodesSection on _MediaDetailScreenState {
  List<Widget> _buildAnimeBody(
    BuildContext context,
    MediaDetailBundle bundle,
    LibraryEntry? libEntry,
  ) {
    final tokens = context.tokens;
    const batchSize = 24;
    final allFiltered = _hideFiller
        ? bundle.episodes.where((e) => !e.isFiller).toList()
        : bundle.episodes;
    final batchCount = allFiltered.isEmpty
        ? 1
        : ((allFiltered.length - 1) ~/ batchSize) + 1;
    final safeBatchIdx = _animeBatchIndex.clamp(0, batchCount - 1);
    final startIdx = safeBatchIdx * batchSize;
    final endIdx = (startIdx + batchSize).clamp(0, allFiltered.length);
    final visibleEps = allFiltered.isEmpty
        ? const <EpisodeItem>[]
        : allFiltered.sublist(startIdx, endIdx);
    final batchStartEp = visibleEps.isNotEmpty
        ? visibleEps.first.episodeNumber
        : 1;
    final batchEndEp = visibleEps.isNotEmpty
        ? visibleEps.last.episodeNumber
        : 0;

    return [
      MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: PrisvaLayout.clampedChromeTextScaler(context)),
        child: GlassContainer(
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              _SegmentTab(
                label: 'Episodes',
                active: _animeTab == 0,
                onTap: () => _mutate(() => _animeTab = 0),
              ),
              _SegmentTab(
                label: 'Watch Order',
                active: _animeTab == 1,
                onTap: () => _mutate(() => _animeTab = 1),
              ),
              _SegmentTab(
                label: 'Details & Cast',
                active: _animeTab == 2,
                onTap: () => _mutate(() => _animeTab = 2),
              ),
            ],
          ),
        ),
      ),
      SizedBox(height: tokens.gutterLg),
      if (_animeTab == 0) ...[
        MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: PrisvaLayout.clampedChromeTextScaler(context)),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 136),
                child: batchCount > 1
                    ? PopupMenuButton<int>(
                        color: tokens.surfaceElevated,
                        onSelected: (idx) =>
                            _mutate(() => _animeBatchIndex = idx),
                        itemBuilder: (_) => List.generate(batchCount, (idx) {
                          final s = idx * batchSize;
                          final e = (s + batchSize).clamp(
                            0,
                            allFiltered.length,
                          );
                          final epA = allFiltered[s].episodeNumber;
                          final epB = allFiltered[e - 1].episodeNumber;
                          return PopupMenuItem<int>(
                            value: idx,
                            child: Text(
                              'Ep $epA–$epB',
                              style: tokens.titleCard,
                            ),
                          );
                        }),
                        child: GlassContainer(
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.gutterMd,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  'Ep $batchStartEp–$batchEndEp',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.titleCard,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: tokens.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      )
                    : GlassContainer(
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.gutterMd,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                visibleEps.isEmpty
                                    ? 'Ep 0'
                                    : 'Ep $batchStartEp–$batchEndEp',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.titleCard,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
              SizedBox(width: tokens.gutterSm),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: GestureDetector(
                        onTap: () {
                          final hasAnyFiller = bundle.episodes.any(
                            (e) => e.isFiller,
                          );
                          _mutate(() {
                            _hideFiller = !_hideFiller;
                            _animeBatchIndex = 0;
                          });
                          if (_hideFiller && !hasAnyFiller) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'No verified filler episodes tagged for this release.',
                                ),
                              ),
                            );
                          }
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 38),
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.gutterMd,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: _hideFiller
                                ? tokens.accentPrimary
                                : tokens.surface,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusPill,
                            ),
                            border: _hideFiller
                                ? null
                                : Border.all(color: tokens.borderHairline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.filter_alt_off_outlined,
                                size: 16,
                                color: _hideFiller
                                    ? tokens.onAccent
                                    : tokens.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Hide Filler',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  softWrap: false,
                                  style: tokens.metaLabel.copyWith(
                                    color: _hideFiller
                                        ? tokens.onAccent
                                        : tokens.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: tokens.gutterXs),
                    GlassCircleButton(
                      size: 40,
                      icon: _gridEpisodes
                          ? Icons.view_list_rounded
                          : Icons.grid_view_rounded,
                      semanticLabel: 'Toggle layout',
                      onTap: () =>
                          _mutate(() => _gridEpisodes = !_gridEpisodes),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: tokens.gutterMd),
        if (visibleEps.isEmpty)
          Container(
            padding: EdgeInsets.all(tokens.gutterLg),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Text(
              'No episodes available right now for this anime.',
              style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
            ),
          )
        else if (_gridEpisodes)
          GridView.builder(
            primary: false,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: visibleEps.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: tokens.gutterMd,
              mainAxisSpacing: tokens.gutterMd,
              childAspectRatio: 1.08,
            ),
            itemBuilder: (context, index) {
              final ep = visibleEps[index];
              final released = ep.isReleased();
              final epCode = 'E${ep.episodeNumber.toString().padLeft(2, '0')}';
              return PrisvaStaggerEntrance(
                index: index,
                child: Material(
                  color: tokens.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    side: BorderSide(color: tokens.borderHairline),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onLongPress: () {
                      HapticFeedback.mediumImpact();
                      _showEpisodeActionsSheet(context, bundle, ep, released);
                    },
                    onTap: released
                        ? () => _openPlayer(
                            context,
                            bundle,
                            episodeLabel:
                                'Ep ${ep.episodeNumber} (${_isDubSelected ? "DUB" : "SUB"})',
                            seasonNumber: ep.seasonNumber,
                            episodeNumber: ep.episodeNumber,
                          )
                        : () {
                            _mutate(() => _notifiedEpisodes.add(ep.id));
                            showReleaseAlertsSignInSheet(
                              context,
                              item: bundle.item,
                            );
                          },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              PrisvaArtworkSurface(
                                colors: bundle.item.accentColors,
                                title: ep.title,
                                imageUrl:
                                    ep.stillUrl ??
                                    bundle.item.backdropUrl ??
                                    bundle.item.posterUrl,
                                memCacheWidth: 420,
                                showVignette: false,
                                icon: Icons.play_arrow_rounded,
                              ),
                              Positioned(
                                top: 6,
                                left: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.scrimTop.withValues(
                                      alpha: 0.78,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      tokens.radiusSm,
                                    ),
                                  ),
                                  child: Text(
                                    epCode,
                                    style: tokens.badgeMicro.copyWith(
                                      color: tokens.heroTextPrimary,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.all(tokens.gutterSm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ep.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.titleCard,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                released
                                    ? '${ep.runtimeMinutes}m · ${_isDubSelected ? "DUB" : "SUB"}'
                                    : ep.formattedAirBadge(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.badgeMicro.copyWith(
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
              );
            },
          )
        else
          ...visibleEps.asMap().entries.map((entry) {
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
                    episodeLabel:
                        'Ep ${ep.episodeNumber} (${_isDubSelected ? "DUB" : "SUB"})',
                    seasonNumber: ep.seasonNumber,
                    episodeNumber: ep.episodeNumber,
                  ),
                  onDownloadTap: () => showDownloadOptionsSheet(
                    context,
                    item: bundle.item,
                    streams: bundle.streams,
                    episodeLabel:
                        'Ep ${ep.episodeNumber} (${_isDubSelected ? "DUB" : "SUB"})',
                    episodeNumber: ep.episodeNumber,
                    isDub: _isDubSelected,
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
      ] else if (_animeTab == 1) ...[
        if (bundle.watchOrder.isEmpty)
          Container(
            padding: EdgeInsets.all(tokens.gutterLg),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Text(
              'Standalone anime release — no prequel or sequel entries linked on AniList.',
              style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
            ),
          )
        else
          ..._buildWatchOrderSection(context, bundle),
      ] else ...[
        Container(
          padding: EdgeInsets.all(tokens.gutterMd),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(tokens.radiusSheet),
            border: Border.all(color: tokens.borderHairline),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('AniList Episode Tracker', style: tokens.titleCard),
                    Text(
                      '${libEntry?.episodesWatched ?? 14} / ${libEntry?.totalEpisodes ?? bundle.episodes.length} watched',
                      style: tokens.metaLabel.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              GlassCircleButton(
                size: 40,
                icon: Icons.remove_rounded,
                semanticLabel: 'Decrement episode',
                onTap: () => ref
                    .read(libraryControllerProvider.notifier)
                    .stepAnimeEpisodeCount(bundle.item, -1),
              ),
              SizedBox(width: tokens.gutterXs),
              GlassCircleButton(
                size: 40,
                icon: Icons.add_rounded,
                semanticLabel: 'Increment episode',
                onTap: () => ref
                    .read(libraryControllerProvider.notifier)
                    .stepAnimeEpisodeCount(bundle.item, 1),
              ),
            ],
          ),
        ),
        SizedBox(height: tokens.gutterMd),
        if (bundle.characters.isNotEmpty) ...[
          Text('Characters & Voice Actors', style: tokens.titleSection),
          SizedBox(height: tokens.gutterMd),
          ...bundle.characters.asMap().entries.map((entry) {
            final ch = entry.value;
            return Padding(
              padding: EdgeInsets.only(bottom: tokens.gutterSm),
              child: PrisvaStaggerEntrance(
                index: entry.key,
                child: Material(
                  color: tokens.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    side: BorderSide(color: tokens.borderHairline),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: EdgeInsets.all(tokens.gutterMd),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => context.push('/character/${ch.id}'),
                            child: Row(
                              children: [
                                ClipOval(
                                  child: SizedBox(
                                    width: 42,
                                    height: 42,
                                    child: PrisvaArtworkSurface(
                                      colors: MediaItem.defaultArtworkColors,
                                      title: ch.name,
                                      imageUrl: ch.imageUrl,
                                      memCacheWidth: 160,
                                      showVignette: false,
                                      icon: Icons.person_outline_rounded,
                                    ),
                                  ),
                                ),
                                SizedBox(width: tokens.gutterSm),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        ch.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: tokens.titleCard,
                                      ),
                                      Text(
                                        ch.roleLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: tokens.metaLabel.copyWith(
                                          color: tokens.accentPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (ch.seiyuu.isNotEmpty) ...[
                          SizedBox(width: tokens.gutterSm),
                          Expanded(
                            child: InkWell(
                              onTap: () =>
                                  context.push('/seiyuu/${ch.seiyuu.first.id}'),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          ch.seiyuu.first.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.end,
                                          style: tokens.titleCard,
                                        ),
                                        Text(
                                          ch.seiyuu.first.language,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: tokens.metaLabel.copyWith(
                                            color: tokens.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(width: tokens.gutterSm),
                                  ClipOval(
                                    child: SizedBox(
                                      width: 42,
                                      height: 42,
                                      child: PrisvaArtworkSurface(
                                        colors: MediaItem.defaultArtworkColors,
                                        title: ch.seiyuu.first.name,
                                        imageUrl: ch.seiyuu.first.imageUrl,
                                        memCacheWidth: 160,
                                        showVignette: false,
                                        icon: Icons.mic_none_rounded,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
        if (bundle.ostList.isNotEmpty) ...[
          SizedBox(height: tokens.gutterMd),
          Text('Opening & Ending OSTs', style: tokens.titleSection),
          SizedBox(height: tokens.gutterSm),
          ...bundle.ostList.map(
            (ost) => Padding(
              padding: EdgeInsets.only(bottom: tokens.gutterXs),
              child: Text(
                ost,
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
            ),
          ),
        ],
      ],
    ];
  }
}
