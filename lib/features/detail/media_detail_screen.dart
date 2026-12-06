import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/detail_action_sheets.dart';
import 'package:prisva_app/features/detail/in_app_trailer_sheet.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/notifications/release_alerts_sign_in_sheet.dart';
import 'package:prisva_app/features/player/adaptive_player_screen.dart';

/// Unified adaptive Detail Screen handling Released Movies, Unreleased Movies,
/// TV Series (with locked future episodes), and Anime (with Segmented Tabs).
class MediaDetailScreen extends ConsumerStatefulWidget {
  const MediaDetailScreen({super.key, required this.mediaId});

  final String mediaId;

  @override
  ConsumerState<MediaDetailScreen> createState() => _MediaDetailScreenState();
}

class _MediaDetailScreenState extends ConsumerState<MediaDetailScreen> {
  bool _synopsisExpanded = false;
  int _selectedSeason = 1;
  bool _episodesDescending = true;
  bool _isDubSelected = false;
  int _animeTab = 0; // 0: Episodes, 1: Watch Order, 2: Details & Cast
  int _animeBatchIndex = 0; // 24-episode chunks
  bool _hideFiller = false;
  bool _gridEpisodes = false;
  final Set<String> _notifiedEpisodes = <String>{};

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final detailAsync = ref.watch(mediaDetailProvider(widget.mediaId));
    final ambientGlow = ref.watch(
      themeControllerProvider.select((s) => s.ambientGlow),
    );
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: detailAsync.when(
        loading: () => Center(
          child: CircularProgressIndicator(color: tokens.accentPrimary),
        ),
        error: (_, _) => Center(
          child: GlassPillButton(
            label: 'Back to Home',
            onTap: () => context.go('/home'),
          ),
        ),
        data: (bundle) {
          final item = bundle.item;
          final upcoming = item.isUpcoming();
          final isAnime = item.type == MediaType.anime;
          final isSeries = item.type == MediaType.series;
          final libEntry = ref.watch(
            libraryControllerProvider.select((s) => s.findByMediaId(item.id)),
          );
          final isReminded = ref.watch(
            notificationsControllerProvider.select((s) => s.isReminded(item.id)),
          );
          final topInset = MediaQuery.paddingOf(context).top;
          final heroHeight = (MediaQuery.sizeOf(context).height * 0.45)
              .clamp(320.0, 440.0);

          return CustomScrollView(
            slivers: [
              SliverAppBar(
                expandedHeight: heroHeight,
                pinned: true,
                stretch: true,
                backgroundColor: tokens.canvas,
                automaticallyImplyLeading: false,
                titleSpacing: tokens.gutterLg,
                title: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GlassCircleButton(
                      size: 44,
                      icon: Icons.arrow_back_ios_new_rounded,
                      semanticLabel: 'Back',
                      iconColor: tokens.textPrimary,
                      onTap: () =>
                          context.canPop() ? context.pop() : context.go('/home'),
                    ),
                    if ((item.airingCountdownLabel ?? item.nextEpisodeLabel) !=
                            null &&
                        !upcoming)
                      Flexible(
                        child: GlassContainer(
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.gutterMd,
                            vertical: 6,
                          ),
                          child: Text(
                            item.airingCountdownLabel ?? item.nextEpisodeLabel!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.badgeMicro.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    GlassCircleButton(
                      size: 44,
                      icon: Icons.more_horiz_rounded,
                      semanticLabel: 'More options',
                      iconColor: tokens.textPrimary,
                      onTap: () => _showMoreSheet(context, bundle),
                    ),
                  ],
                ),
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      PrisvaArtworkSurface(
                        colors: item.accentColors,
                        title: item.title,
                        imageUrl: item.backdropUrl ?? item.posterUrl,
                        memCacheWidth: 1280,
                        showVignette: false,
                        icon: isAnime
                            ? Icons.auto_awesome_outlined
                            : Icons.movie_filter_outlined,
                      ),
                      if (ambientGlow)
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: const Alignment(0, -0.2),
                              radius: 1.0,
                              colors: [
                                tokens.accentPrimary.withValues(alpha: 0.14),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.18, 0.62, 0.84, 1.0],
                            colors: [
                              tokens.canvas.withValues(
                                alpha: tokens.isDark ? 0.72 : 0.70,
                              ),
                              Colors.transparent,
                              Colors.transparent,
                              tokens.canvas.withValues(alpha: 0.86),
                              tokens.canvas,
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: tokens.gutterLg,
                        right: tokens.gutterLg,
                        bottom: tokens.gutterMd,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (upcoming)
                              Container(
                                margin: EdgeInsets.only(bottom: tokens.gutterXs),
                                padding: EdgeInsets.symmetric(
                                  horizontal: tokens.gutterSm + 2,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.accentPrimary,
                                  borderRadius: BorderRadius.circular(
                                    tokens.radiusPill,
                                  ),
                                ),
                                child: Text(
                                  'COMING ${item.formattedReleaseBadge()}',
                                  style: tokens.badgeMicro.copyWith(
                                    color: tokens.onAccent,
                                  ),
                                ),
                              ),
                            Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.displayHero.copyWith(
                                color: tokens.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _metadataLine(item),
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
                    // Layer 3: Single Calm Action Row
                    _buildPrimaryActionRow(
                      context,
                      bundle: bundle,
                      upcoming: upcoming,
                      isAnime: isAnime,
                      isSeries: isSeries,
                      isReminded: isReminded,
                      inLibrary: libEntry != null,
                    ),
                    SizedBox(height: tokens.gutterLg),

                    // Layer 4: 2-3 Line Expandable Synopsis
                    GestureDetector(
                      onTap: () => setState(
                        () => _synopsisExpanded = !_synopsisExpanded,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.synopsis.isEmpty
                                ? 'Explore cast, trailers, and stream availability.'
                                : item.synopsis,
                            maxLines: _synopsisExpanded ? 12 : 3,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.bodyPrimary.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                          SizedBox(height: tokens.gutterXs),
                          Text(
                            _synopsisExpanded ? 'Less' : 'More ›',
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: tokens.gutterXl),

                    if (isAnime)
                      ..._buildAnimeBody(context, bundle, libEntry)
                    else if (isSeries)
                      ..._buildSeriesBody(context, bundle)
                    else
                      ..._buildMovieBody(context, bundle, upcoming),

                    if (!isAnime && bundle.cast.isNotEmpty) ...[
                      SizedBox(height: tokens.gutterXl),
                      Text('Director & Cast', style: tokens.titleSection),
                      SizedBox(height: tokens.gutterMd),
                      _buildCastRow(context, bundle.cast),
                    ],

                    if (bundle.recommendations.isNotEmpty) ...[
                      SizedBox(height: tokens.gutterXl),
                      Text('More Like This', style: tokens.titleSection),
                      SizedBox(height: tokens.gutterMd),
                      SizedBox(
                        height: 210,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: bundle.recommendations.length,
                          separatorBuilder: (_, _) =>
                              SizedBox(width: tokens.gutterMd),
                          itemBuilder: (context, index) {
                            final rec = bundle.recommendations[index];
                            return SizedBox(
                              width: 112,
                              child: PosterCard(
                                item: rec,
                                onTap: () =>
                                    context.push('/detail/${rec.id}'),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ]),
                ),
              ),
              if (topInset < 0) const SliverToBoxAdapter(child: SizedBox.shrink()),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPrimaryActionRow(
    BuildContext context, {
    required MediaDetailBundle bundle,
    required bool upcoming,
    required bool isAnime,
    required bool isSeries,
    required bool isReminded,
    required bool inLibrary,
  }) {
    final tokens = context.tokens;
    final item = bundle.item;

    if (upcoming) {
      return Row(
        children: [
          Expanded(
            child: GlassPillButton(
              label: isReminded
                  ? 'Reminded · ${item.formattedReleaseBadge()}'
                  : 'Notify Me · ${item.formattedReleaseBadge()}',
              icon: isReminded
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_active_outlined,
              isPrimary: true,
              onTap: () => showReleaseAlertsSignInSheet(context, item: item),
            ),
          ),
          SizedBox(width: tokens.gutterSm),
          GlassCircleButton(
            size: 48,
            icon: Icons.smart_display_outlined,
            semanticLabel: 'Watch Trailer',
            onTap: () => showInAppTrailerSheet(
              context,
              item: item,
              youtubeId: bundle.trailerYouTubeId,
              trailerTitle: bundle.trailerTitle,
              onWatchFull: () => showReleaseAlertsSignInSheet(context, item: item),
            ),
          ),
          SizedBox(width: tokens.gutterSm),
          GlassCircleButton(
            size: 48,
            icon: inLibrary ? Icons.check_rounded : Icons.add_rounded,
            semanticLabel: 'Library status',
            onTap: () => showLibraryStatusSheet(context, item: item),
          ),
        ],
      );
    }

    final libEntry = ref.watch(
      libraryControllerProvider.select((s) => s.findByMediaId(item.id)),
    );
    final animeEp = (libEntry?.episodesWatched ?? 0) > 0
        ? libEntry!.episodesWatched
        : 1;
    final primaryLabel = isAnime
        ? 'Watch E$animeEp'
        : (isSeries
              ? (libEntry != null ? 'Resume ${libEntry.progressLabel}' : 'Watch S1 · E1')
              : (libEntry != null ? 'Resume' : 'Play'));

    return Row(
      children: [
        Expanded(
          child: GlassPillButton(
            label: primaryLabel,
            icon: Icons.play_arrow_rounded,
            isPrimary: true,
            horizontalPadding: 14,
            onTap: () => _openPlayer(context, bundle),
          ),
        ),
        if (isAnime) ...[
          SizedBox(width: tokens.gutterXs),
          MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: PrisvaLayout.clampedChromeTextScaler(context),
            ),
            child: GlassContainer(
              height: 48,
              borderRadius: BorderRadius.circular(tokens.radiusPill),
              padding: const EdgeInsets.all(3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SubDubTogglePill(
                    label: 'SUB',
                    active: !_isDubSelected,
                    onTap: () => setState(() => _isDubSelected = false),
                  ),
                  _SubDubTogglePill(
                    label: 'DUB',
                    active: _isDubSelected,
                    onTap: () => setState(() => _isDubSelected = true),
                  ),
                ],
              ),
            ),
          ),
        ],
        SizedBox(width: tokens.gutterXs),
        GlassCircleButton(
          size: 46,
          icon: inLibrary ? Icons.check_rounded : Icons.add_rounded,
          semanticLabel: 'Library status',
          onTap: () => showLibraryStatusSheet(context, item: item),
        ),
        SizedBox(width: tokens.gutterXs),
        GlassCircleButton(
          size: 46,
          icon: Icons.download_outlined,
          semanticLabel: 'Download',
          onTap: () => showDownloadOptionsSheet(context, item: item),
        ),
      ],
    );
  }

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
            leading: Icon(Icons.hd_outlined, color: tokens.accentPrimary),
            title: Text(
              bundle.techSummary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokens.metaLabel.copyWith(color: tokens.textPrimary),
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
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
    final defaultSeason =
        bundle.seasons.isNotEmpty ? bundle.seasons.first : 1;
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
        (_selectedSeason == defaultSeason ? bundle.episodes : const <EpisodeItem>[]);
    final eps = List<EpisodeItem>.from(rawEpisodes);
    if (!_episodesDescending) {
      eps.sort((a, b) => a.episodeNumber.compareTo(b.episodeNumber));
    }

    return [
      Row(
        children: [
          PopupMenuButton<int>(
            color: tokens.surfaceElevated,
            onSelected: (s) => setState(() => _selectedSeason = s),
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
            onTap: () =>
                setState(() => _episodesDescending = !_episodesDescending),
          ),
        ],
      ),
      SizedBox(height: tokens.gutterMd),
      if (seasonAsync != null && seasonAsync.isLoading)
        Padding(
          padding: EdgeInsets.symmetric(vertical: tokens.gutterXl),
          child: Center(
            child: CircularProgressIndicator(color: tokens.accentPrimary),
          ),
        )
      else if (eps.isEmpty)
        Padding(
          padding: EdgeInsets.symmetric(vertical: tokens.gutterLg),
          child: Text(
            'No episodes returned for Season $_selectedSeason yet.',
            style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
          ),
        )
      else
        ...eps.map(
        (ep) => Padding(
          padding: EdgeInsets.only(bottom: tokens.gutterMd),
          child: _EpisodeRowCard(
            item: bundle.item,
            episode: ep,
            isNotified: _notifiedEpisodes.contains(ep.id),
            onNotifyTap: () {
              setState(() => _notifiedEpisodes.add(ep.id));
              showReleaseAlertsSignInSheet(context, item: bundle.item);
            },
            onPlayTap: () => _openPlayer(
              context,
              bundle,
              episodeLabel: 'S${ep.seasonNumber} · E${ep.episodeNumber}',
            ),
            onDownloadTap: () =>
                showDownloadOptionsSheet(context, item: bundle.item),
          ),
        ),
      ),
    ];
  }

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
    final batchStartEp = visibleEps.isNotEmpty ? visibleEps.first.episodeNumber : 1;
    final batchEndEp = visibleEps.isNotEmpty ? visibleEps.last.episodeNumber : 0;

    return [
      MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: PrisvaLayout.clampedChromeTextScaler(context),
        ),
        child: GlassContainer(
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              _SegmentTab(
                label: 'Episodes',
                active: _animeTab == 0,
                onTap: () => setState(() => _animeTab = 0),
              ),
              _SegmentTab(
                label: 'Watch Order',
                active: _animeTab == 1,
                onTap: () => setState(() => _animeTab = 1),
              ),
              _SegmentTab(
                label: 'Details & Cast',
                active: _animeTab == 2,
                onTap: () => setState(() => _animeTab = 2),
              ),
            ],
          ),
        ),
      ),
      SizedBox(height: tokens.gutterLg),
      if (_animeTab == 0) ...[
        MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: PrisvaLayout.clampedChromeTextScaler(context),
          ),
          child: Row(
            children: [
              Flexible(
                fit: FlexFit.loose,
                child: batchCount > 1
                    ? PopupMenuButton<int>(
                        color: tokens.surfaceElevated,
                        onSelected: (idx) =>
                            setState(() => _animeBatchIndex = idx),
                        itemBuilder: (_) => List.generate(batchCount, (idx) {
                          final s = idx * batchSize;
                          final e = (s + batchSize).clamp(0, allFiltered.length);
                          final epA = allFiltered[s].episodeNumber;
                          final epB = allFiltered[e - 1].episodeNumber;
                          return PopupMenuItem<int>(
                            value: idx,
                            child: Text('Ep $epA–$epB', style: tokens.titleCard),
                          );
                        }),
                        child: GlassContainer(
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
                        child: Text(
                          visibleEps.isEmpty
                              ? 'Ep 0'
                              : 'Ep $batchStartEp–$batchEndEp',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.titleCard,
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
                          final hasAnyFiller =
                              bundle.episodes.any((e) => e.isFiller);
                          setState(() {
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
                          setState(() => _gridEpisodes = !_gridEpisodes),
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
              return Material(
                color: tokens.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusCard),
                  side: BorderSide(color: tokens.borderHairline),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: released
                      ? () => _openPlayer(
                            context,
                            bundle,
                            episodeLabel:
                                'Ep ${ep.episodeNumber} (${_isDubSelected ? "DUB" : "SUB"})',
                          )
                      : () {
                          setState(() => _notifiedEpisodes.add(ep.id));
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
                                  color: const Color(0xBA141418),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  epCode,
                                  style: tokens.badgeMicro.copyWith(
                                    color: Colors.white,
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
              );
            },
          )
        else
          ...visibleEps.map(
            (ep) => Padding(
              padding: EdgeInsets.only(bottom: tokens.gutterMd),
              child: _EpisodeRowCard(
                item: bundle.item,
                episode: ep,
                isNotified: _notifiedEpisodes.contains(ep.id),
                onNotifyTap: () {
                  setState(() => _notifiedEpisodes.add(ep.id));
                  showReleaseAlertsSignInSheet(context, item: bundle.item);
                },
                onPlayTap: () => _openPlayer(
                  context,
                  bundle,
                  episodeLabel:
                      'Ep ${ep.episodeNumber} (${_isDubSelected ? "DUB" : "SUB"})',
                ),
                onDownloadTap: () =>
                    showDownloadOptionsSheet(context, item: bundle.item),
              ),
            ),
          ),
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
          ..._sortedWatchOrder(bundle.watchOrder).map(
            (node) => Padding(
              padding: EdgeInsets.only(bottom: tokens.gutterSm),
              child: Material(
                color: tokens.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusCard),
                  side: BorderSide(color: tokens.borderHairline),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                    child: SizedBox(
                      width: 38,
                      height: 54,
                      child: PrisvaArtworkSurface(
                        colors: bundle.item.accentColors,
                        title: node.title,
                        imageUrl: node.posterUrl,
                        memCacheWidth: 160,
                        showVignette: false,
                        icon: Icons.auto_awesome_outlined,
                      ),
                    ),
                  ),
                  title: Text(
                    node.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.titleCard,
                  ),
                  subtitle: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.accentPrimary.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          node.relationType.replaceAll('_', ' '),
                          style: tokens.badgeMicro.copyWith(
                            color: tokens.accentPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${node.year}',
                        style: tokens.metaLabel.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: tokens.textSecondary,
                  ),
                  onTap: () => context.push('/detail/${node.mediaId}'),
                ),
              ),
            ),
          ),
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
          ...bundle.characters.map(
            (ch) => Padding(
              padding: EdgeInsets.only(bottom: tokens.gutterSm),
              child: Container(
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(tokens.radiusCard),
                  border: Border.all(color: tokens.borderHairline),
                ),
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
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                  crossAxisAlignment: CrossAxisAlignment.end,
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

  static List<WatchOrderNode> _sortedWatchOrder(List<WatchOrderNode> raw) {
    const rank = <String, int>{
      'PREQUEL': 0,
      'MAIN': 1,
      'PARENT': 1,
      'SEQUEL': 2,
      'SIDE_STORY': 3,
      'SPIN_OFF': 4,
      'ALTERNATIVE': 5,
    };
    final list = List<WatchOrderNode>.from(raw);
    list.sort((a, b) {
      final ra = rank[a.relationType.toUpperCase()] ?? 6;
      final rb = rank[b.relationType.toUpperCase()] ?? 6;
      if (ra != rb) return ra.compareTo(rb);
      return a.year.compareTo(b.year);
    });
    return list;
  }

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
          return GestureDetector(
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
  }) {
    final mode = bundle.item.type == MediaType.anime
        ? PlayerMode.anime
        : (bundle.item.type == MediaType.series
              ? PlayerMode.series
              : PlayerMode.movie);
    final effectiveEpisodeLabel =
        episodeLabel ??
        (bundle.episodes.isNotEmpty
            ? (mode == PlayerMode.series
                  ? 'S${bundle.episodes.first.seasonNumber} · E${bundle.episodes.first.episodeNumber}'
                  : (mode == PlayerMode.anime
                        ? 'Ep ${bundle.episodes.first.episodeNumber}'
                        : null))
            : (mode == PlayerMode.series
                  ? 'S1 · E1'
                  : (mode == PlayerMode.anime ? 'Ep 1' : null)));

    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => AdaptivePlayerScreen(
          request: PlayerLaunchRequest(
            mode: mode,
            item: bundle.item,
            title: bundle.item.title,
            episodeLabel: effectiveEpisodeLabel,
            bundle: bundle,
            initialStream: stream ??
                (bundle.streams.isNotEmpty ? bundle.streams.first : null),
          ),
        ),
      ),
    );
  }

  void _showMoreSheet(BuildContext context, MediaDetailBundle bundle) {
    final tokens = context.tokens;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: tokens.surfaceElevated,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.smart_display_outlined, color: tokens.textPrimary),
              title: Text('Watch Official Trailer', style: tokens.titleCard),
              onTap: () {
                Navigator.of(ctx).pop();
                showInAppTrailerSheet(
                  context,
                  item: bundle.item,
                  youtubeId: bundle.trailerYouTubeId,
                  trailerTitle: bundle.trailerTitle,
                  onWatchFull: () => bundle.item.isUpcoming()
                      ? showReleaseAlertsSignInSheet(context, item: bundle.item)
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
              leading: Icon(Icons.check_circle_outline_rounded, color: tokens.textPrimary),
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
    );
  }

  static String _metadataLine(MediaItem item) {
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
}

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
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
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
  });

  final MediaItem item;
  final EpisodeItem episode;
  final bool isNotified;
  final VoidCallback onNotifyTap;
  final VoidCallback onPlayTap;
  final VoidCallback onDownloadTap;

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
                        imageUrl: episode.stillUrl ??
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
