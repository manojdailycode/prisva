part of '../media_detail_screen.dart';

extension _DetailSheetsAndCast on _MediaDetailScreenState {
  Widget _buildCastRow(BuildContext context, List<CastPerson> cast) {
    final tokens = context.tokens;
    return SizedBox(
      height: 126,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cast.length,
        separatorBuilder: (_, _) => SizedBox(width: tokens.gutterMd),
        itemBuilder: (context, index) {
          final person = cast[index];
          return PrisvaStaggerEntrance(
            index: index,
            child: Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => context.push('/person/${person.id}'),
                child: SizedBox(
                  width: 84,
                  child: Column(
                    children: [
                      ClipOval(
                        child: SizedBox(
                          width: 68,
                          height: 68,
                          child: PrisvaArtworkSurface(
                            colors: MediaItem.defaultArtworkColors,
                            title: person.name,
                            imageUrl: person.imageUrl,
                            icon: Icons.person_outline_rounded,
                          ),
                        ),
                      ),
                      SizedBox(height: tokens.gutterXs),
                      Text(
                        person.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: tokens.metaLabel.copyWith(
                          color: tokens.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        person.role,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: tokens.badgeMicro.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _openPlayer(
    BuildContext context,
    MediaDetailBundle bundle, {
    StreamCandidate? stream,
    String? episodeLabel,
    int? seasonNumber,
    int? episodeNumber,
  }) {
    final playableStreams = bundle.streams.where((s) => !s.isMagnet).toList();
    if (stream == null && playableStreams.isEmpty) {
      if (bundle.streams.isNotEmpty) {
        showStreamPickerSheet(
          context,
          bundle: bundle,
          onSelectStream: (selected) => _openPlayer(
            context,
            bundle,
            stream: selected,
            episodeLabel: episodeLabel,
            seasonNumber: seasonNumber,
            episodeNumber: episodeNumber,
          ),
        );
        return;
      }

      final localFiles = ref.read(offlineControllerProvider).localFiles;
      final title = bundle.item.title.trim().toLowerCase();
      final localMatch = localFiles.where((file) {
        if (file.matchedMediaId == bundle.item.id) return true;
        final localTitle = (file.cleanTitle ?? file.fileName)
            .replaceAll(RegExp(r'\.[^.]+$'), '')
            .trim()
            .toLowerCase();
        return localTitle == title;
      }).firstOrNull;
      if (localMatch != null) {
        unawaited(LocalPlayerLauncher.openFile(context, localMatch));
        return;
      }

      final hasActiveSource = ref
          .read(sourcesControllerProvider)
          .any((source) => source.isEnabled && source.enableStreaming);
      showFirstPlayGuideSheet(
        context,
        item: bundle.item,
        hasActiveSource: hasActiveSource,
        onAddSource: () => context.push('/settings/sources'),
        onPlayLocalFile: () =>
            LocalPlayerLauncher.pickAndOpenLocalFile(context, ref),
        onWatchTrailer: () => showInAppTrailerSheet(
          context,
          item: bundle.item,
          youtubeId: bundle.trailerYouTubeId,
          trailerTitle: bundle.trailerTitle,
        ),
      );
      return;
    }

    final mode = bundle.item.type == MediaType.anime
        ? PlayerMode.anime
        : (bundle.item.type == MediaType.series
              ? PlayerMode.series
              : PlayerMode.movie);
    final effectiveSeason =
        seasonNumber ??
        (bundle.episodes.isNotEmpty ? bundle.episodes.first.seasonNumber : 1);
    final effectiveEpisode =
        episodeNumber ??
        (bundle.episodes.isNotEmpty ? bundle.episodes.first.episodeNumber : 1);
    final effectiveEpisodeLabel =
        episodeLabel ??
        (bundle.episodes.isNotEmpty
            ? (mode == PlayerMode.series
                  ? 'S$effectiveSeason · E$effectiveEpisode'
                  : (mode == PlayerMode.anime ? 'Ep $effectiveEpisode' : null))
            : (mode == PlayerMode.series
                  ? 'S1 · E1'
                  : (mode == PlayerMode.anime ? 'Ep 1' : null)));

    if (_isLaunchingPlayer) return;
    _isLaunchingPlayer = true;
    final firstPlayable = stream ?? playableStreams.firstOrNull;
    final resumePos = ref
        .read(libraryControllerProvider.notifier)
        .resumePositionFor(bundle.item.id, episodeLabel: effectiveEpisodeLabel);
    unawaited(
      Navigator.of(context, rootNavigator: true)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => AdaptivePlayerScreen(
                request: PlayerLaunchRequest(
                  mode: mode,
                  item: bundle.item,
                  title: bundle.item.title,
                  episodeLabel: effectiveEpisodeLabel,
                  bundle: bundle,
                  initialStream: firstPlayable,
                  externalSubtitles: firstPlayable?.subtitles ?? const [],
                  initialPosition: resumePos,
                  seasonNumber: effectiveSeason,
                  episodeNumber: effectiveEpisode,
                  isDub: _isDubSelected,
                ),
              ),
            ),
          )
          .whenComplete(() => _isLaunchingPlayer = false),
    );
  }

  void _showEpisodeActionsSheet(
    BuildContext context,
    MediaDetailBundle bundle,
    EpisodeItem ep,
    bool released,
  ) {
    final tokens = context.tokens;
    final epCode = bundle.item.type == MediaType.series
        ? 'S${ep.seasonNumber} · E${ep.episodeNumber}'
        : 'Ep ${ep.episodeNumber} (${_isDubSelected ? "DUB" : "SUB"})';

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: tokens.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusSheet),
        ),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterSm,
            tokens.gutterLg,
            tokens.gutterMd,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: EdgeInsets.only(bottom: tokens.gutterMd),
                  decoration: BoxDecoration(
                    color: tokens.borderHairline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                    child: SizedBox(
                      width: 68,
                      height: 40,
                      child: PrisvaArtworkSurface(
                        colors: bundle.item.accentColors,
                        title: ep.title,
                        imageUrl:
                            ep.stillUrl ??
                            bundle.item.backdropUrl ??
                            bundle.item.posterUrl,
                        memCacheWidth: 200,
                        showVignette: false,
                        icon: Icons.play_circle_outline_rounded,
                      ),
                    ),
                  ),
                  SizedBox(width: tokens.gutterMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$epCode · ${ep.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.titleCard,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          released
                              ? '${ep.runtimeMinutes}m · ${bundle.item.title}'
                              : ep.formattedAirBadge(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: tokens.gutterSm),
              Divider(height: 1, color: tokens.borderHairline),
              if (released) ...[
                ListTile(
                  leading: Icon(
                    Icons.play_arrow_rounded,
                    color: tokens.textPrimary,
                  ),
                  title: Text('Play Episode', style: tokens.titleCard),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _openPlayer(
                      context,
                      bundle,
                      episodeLabel: epCode,
                      seasonNumber: ep.seasonNumber,
                      episodeNumber: ep.episodeNumber,
                    );
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.download_outlined,
                    color: tokens.textPrimary,
                  ),
                  title: Text('Download Episode', style: tokens.titleCard),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    showDownloadOptionsSheet(
                      context,
                      item: bundle.item,
                      streams: bundle.streams,
                      episodeLabel: epCode,
                      seasonNumber: ep.seasonNumber,
                      episodeNumber: ep.episodeNumber,
                      isDub: _isDubSelected,
                    );
                  },
                ),
                ListTile(
                  leading: Icon(Icons.dns_outlined, color: tokens.textPrimary),
                  title: Text('Switch Stream Source', style: tokens.titleCard),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    showStreamPickerSheet(
                      context,
                      bundle: bundle,
                      onSelectStream: (stream) => _openPlayer(
                        context,
                        bundle,
                        stream: stream,
                        episodeLabel: epCode,
                      ),
                    );
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.check_circle_outline_rounded,
                    color: tokens.textPrimary,
                  ),
                  title: Text('Mark Episode Watched', style: tokens.titleCard),
                  onTap: () {
                    final libNotifier = ref.read(
                      libraryControllerProvider.notifier,
                    );
                    libNotifier.recordPlayback(
                      item: bundle.item,
                      episodeLabel: epCode,
                      position: Duration(minutes: ep.runtimeMinutes),
                      duration: Duration(minutes: ep.runtimeMinutes),
                    );
                    if (bundle.item.type == MediaType.anime) {
                      libNotifier.stepAnimeEpisodeCount(bundle.item, 1);
                    }
                    Navigator.of(ctx).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Marked $epCode as watched.')),
                    );
                  },
                ),
              ] else
                ListTile(
                  leading: Icon(
                    Icons.notifications_active_outlined,
                    color: tokens.textPrimary,
                  ),
                  title: Text('Notify When Available', style: tokens.titleCard),
                  onTap: () {
                    _mutate(() => _notifiedEpisodes.add(ep.id));
                    Navigator.of(ctx).pop();
                    showReleaseAlertsSignInSheet(context, item: bundle.item);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMoreSheet(BuildContext context, MediaDetailBundle bundle) {
    final tokens = context.tokens;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: tokens.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusSheet),
        ),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(top: tokens.gutterSm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: EdgeInsets.only(bottom: tokens.gutterXs),
                decoration: BoxDecoration(
                  color: tokens.borderHairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: Icon(
                  Icons.smart_display_outlined,
                  color: tokens.textPrimary,
                ),
                title: Text('Watch Official Trailer', style: tokens.titleCard),
                onTap: () {
                  Navigator.of(ctx).pop();
                  showInAppTrailerSheet(
                    context,
                    item: bundle.item,
                    youtubeId: bundle.trailerYouTubeId,
                    trailerTitle: bundle.trailerTitle,
                    onWatchFull: () => bundle.item.isUpcoming()
                        ? showReleaseAlertsSignInSheet(
                            context,
                            item: bundle.item,
                          )
                        : _openPlayer(context, bundle),
                  );
                },
              ),
              if (!bundle.item.isUpcoming())
                ListTile(
                  leading: Icon(Icons.dns_outlined, color: tokens.textPrimary),
                  title: Text('Switch Stream Source', style: tokens.titleCard),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    showStreamPickerSheet(
                      context,
                      bundle: bundle,
                      onSelectStream: (stream) =>
                          _openPlayer(context, bundle, stream: stream),
                    );
                  },
                ),
              ListTile(
                leading: Icon(
                  Icons.bookmark_outline_rounded,
                  color: tokens.textPrimary,
                ),
                title: Text('Change Library Status', style: tokens.titleCard),
                onTap: () {
                  Navigator.of(ctx).pop();
                  showLibraryStatusSheet(context, item: bundle.item);
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.check_circle_outline_rounded,
                  color: tokens.textPrimary,
                ),
                title: Text('Mark Completed', style: tokens.titleCard),
                onTap: () {
                  ref
                      .read(libraryControllerProvider.notifier)
                      .setStatus(bundle.item, LibraryStatus.completed);
                  Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _metadataLine(MediaItem item) {
  if (item.isUpcoming()) {
    final days = item.daysUntilRelease();
    return '${item.year} · ${item.genres.join(' · ')} · Releases ${item.formattedReleaseBadge()} (In ${days}d)';
  }
  final parts = <String>[
    if (item.studioOrNetwork != null && item.studioOrNetwork!.isNotEmpty)
      item.studioOrNetwork!,
    '${item.year}',
    if (item.durationLabel != null) item.durationLabel!,
    if (item.rating > 0) '★ ${item.rating.toStringAsFixed(1)}',
    item.qualityBadge,
  ];
  return parts.join(' · ');
}
