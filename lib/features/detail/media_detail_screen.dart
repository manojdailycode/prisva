import 'dart:async';
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/glass_surface.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/detail_action_sheets.dart';
import 'package:prisva_app/features/detail/in_app_trailer_sheet.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/notifications/release_alerts_sign_in_sheet.dart';
import 'package:prisva_app/features/offline/local_player_launcher.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/player/adaptive_player_screen.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

part 'widgets/detail_movie_series_sections.dart';
part 'widgets/detail_anime_episodes_section.dart';
part 'widgets/detail_anime_watch_order.dart';
part 'widgets/detail_actions_and_cast.dart';
part 'widgets/detail_episode_components.dart';

/// Unified adaptive Detail Screen handling Released Movies, Unreleased Movies,
/// TV Series (with locked future episodes), and Anime (with Segmented Tabs).
class MediaDetailScreen extends ConsumerStatefulWidget {
  const MediaDetailScreen({super.key, required this.mediaId, this.heroTag});

  final String mediaId;
  final String? heroTag;

  @override
  ConsumerState<MediaDetailScreen> createState() => _MediaDetailScreenState();
}

class _MediaDetailScreenState extends ConsumerState<MediaDetailScreen> {
  bool _synopsisExpanded = false;
  int _selectedSeason = 1;
  bool _episodesDescending = false;
  bool _isDubSelected = false;
  int _animeTab = 0; // 0: Episodes, 1: Watch Order, 2: Details & Cast
  int _animeBatchIndex = 0; // 24-episode chunks
  bool _hideFiller = false;
  bool _gridEpisodes = false;
  String _watchOrderFilter = 'All';
  bool _isLaunchingPlayer = false;
  final Set<String> _notifiedEpisodes = <String>{};

  void _mutate(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final detailAsync = ref.watch(mediaDetailProvider(widget.mediaId));
    final ambientGlow = ref.watch(
      themeControllerProvider.select((s) => s.ambientGlow),
    );
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final catalogItems =
        ref.watch(liveCatalogProvider).valueOrNull ?? const <MediaItem>[];
    final previewItem =
        catalogItems.cast<MediaItem?>().firstWhere(
          (i) => i?.id == widget.mediaId,
          orElse: () => null,
        ) ??
        ref
            .watch(libraryControllerProvider)
            .findByMediaId(widget.mediaId)
            ?.item;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: PrisvaAsyncFadeSwitcher(
        child: KeyedSubtree(
          key: ValueKey<String>(
            detailAsync.isLoading && !detailAsync.hasValue
                ? 'detail_loading'
                : (detailAsync.hasError ? 'detail_error' : 'detail_data'),
          ),
          child: detailAsync.when(
            loading: () => _DetailLoadingView(
              previewItem: previewItem,
              heroTag: widget.heroTag,
            ),
            error: (_, _) => SafeArea(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(tokens.gutterLg),
                  child: PrisvaStatusView(
                    icon: Icons.wifi_off_rounded,
                    showBrandEmblem: true,
                    title: 'Couldn\'t Load Title',
                    message: 'Check your Wi-Fi or mobile data connection and try again, or return Home.',
                    primaryLabel: 'Try Again',
                    onPrimaryTap: () =>
                        ref.invalidate(mediaDetailProvider(widget.mediaId)),
                    secondaryLabel: 'Back to Home',
                    secondaryIcon: Icons.home_outlined,
                    onSecondaryTap: () => context.go('/home'),
                  ),
                ),
              ),
            ),
            data: (bundle) {
              final item = bundle.item;
              final upcoming = item.isUpcoming();
              final isAnime = item.type == MediaType.anime;
              final isSeries = item.type == MediaType.series;
              final libEntry = ref.watch(
                libraryControllerProvider.select(
                  (s) => s.findByMediaId(item.id),
                ),
              );
              final isReminded = ref.watch(
                notificationsControllerProvider.select(
                  (s) => s.isReminded(item.id),
                ),
              );
              final enableHero = ref.watch(
                themeControllerProvider.select((s) => s.enableHeroTransitions),
              );
              final topInset = MediaQuery.paddingOf(context).top;
              final heroHeight = (MediaQuery.sizeOf(context).height * 0.45)
                  .clamp(320.0, 440.0);
              final pillLabel =
                  item.airingCountdownLabel ??
                  item.nextEpisodeLabel ??
                  (upcoming
                      ? 'PREMIERES ${item.formattedReleaseBadge()}'
                      : null);

              return CustomScrollView(
                primary: false,
                scrollCacheExtent: const ScrollCacheExtent.pixels(500.0),
                slivers: [
                  SliverAppBar(
                    expandedHeight: heroHeight,
                    pinned: true,
                    stretch: true,
                    backgroundColor: Colors.transparent,
                    surfaceTintColor: Colors.transparent,
                    elevation: 0,
                    automaticallyImplyLeading: false,
                    titleSpacing: tokens.gutterLg,
                    title: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        GlassCircleButton(
                          size: 44,
                          icon: CupertinoIcons.chevron_back,
                          semanticLabel: 'Back',
                          crystalClear: true,
                          onTap: () => context.canPop()
                              ? context.pop()
                              : context.go('/home'),
                        ),
                        if (pillLabel != null)
                          Flexible(
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: tokens.gutterSm,
                              ),
                              child: GlassSurface(
                                style: GlassStyle.crystal,
                                keepGlassChrome: true,
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusPill,
                                ),
                                padding: EdgeInsets.symmetric(
                                  horizontal: tokens.gutterMd,
                                  vertical: 7,
                                ),
                                child: Text(
                                  pillLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.badgeMicro.copyWith(
                                    color: tokens.textPrimary,
                                    shadows: [
                                      Shadow(
                                        color:
                                            (tokens.isDark
                                                    ? Colors.black
                                                    : Colors.white)
                                                .withValues(alpha: 0.45),
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        GlassCircleButton(
                          size: 44,
                          icon: CupertinoIcons.ellipsis,
                          semanticLabel: 'More options',
                          crystalClear: true,
                          onTap: () => _showMoreSheet(context, bundle),
                        ),
                      ],
                    ),
                    flexibleSpace: LayoutBuilder(
                      builder: (ctx, barConstraints) {
                        final collapsed =
                            barConstraints.biggest.height <=
                            topInset + kToolbarHeight + 28;
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            FlexibleSpaceBar(
                              background: ClipRRect(
                                borderRadius: tokens.isDark
                                    ? BorderRadius.zero
                                    : BorderRadius.vertical(
                                        bottom: Radius.circular(
                                          tokens.radiusHero,
                                        ),
                                      ),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (widget.heroTag != null &&
                                        !MediaQuery.disableAnimationsOf(
                                          context,
                                        ))
                                      Hero(
                                        tag: widget.heroTag!,
                                        child: PrisvaArtworkSurface(
                                          colors: item.accentColors,
                                          title: item.title,
                                          imageUrl:
                                              item.backdropUrl ??
                                              item.posterUrl,
                                          memCacheWidth: 1280,
                                          showVignette: false,
                                          icon: isAnime
                                              ? Icons.auto_awesome_outlined
                                              : Icons.movie_filter_outlined,
                                        ),
                                      )
                                    else
                                      PrisvaArtworkSurface(
                                        colors: item.accentColors,
                                        title: item.title,
                                        imageUrl:
                                            item.backdropUrl ?? item.posterUrl,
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
                                              tokens.accentPrimary.withValues(
                                                alpha: 0.14,
                                              ),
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
                                          stops: const [
                                            0.0,
                                            0.18,
                                            0.32,
                                            0.52,
                                            0.74,
                                            0.92,
                                            1.0,
                                          ],
                                          colors: [
                                            tokens.isDark
                                                ? const Color(0x7806080D)
                                                : tokens.canvas.withValues(
                                                    alpha: 0.24,
                                                  ),
                                            tokens.isDark
                                                ? const Color(0x2806080D)
                                                : Colors.transparent,
                                            Colors.transparent,
                                            Colors.transparent,
                                            (tokens.isDark
                                                    ? tokens.canvas
                                                    : const Color(0xFF07090F))
                                                .withValues(alpha: 0.68),
                                            (tokens.isDark
                                                    ? tokens.canvas
                                                    : const Color(0xFF05070C))
                                                .withValues(alpha: 0.92),
                                            tokens.isDark
                                                ? tokens.canvas
                                                : const Color(0xF005070C),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      left: tokens.gutterLg,
                                      right: tokens.gutterLg,
                                      bottom: tokens.gutterMd,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (upcoming)
                                            Container(
                                              margin: EdgeInsets.only(
                                                bottom: tokens.gutterXs,
                                              ),
                                              padding: EdgeInsets.symmetric(
                                                horizontal: tokens.gutterSm + 2,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: tokens.accentPrimary,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      tokens.radiusPill,
                                                    ),
                                              ),
                                              child: Text(
                                                'COMING ${item.formattedReleaseBadge()}',
                                                style: tokens.badgeMicro
                                                    .copyWith(
                                                      color: tokens.onAccent,
                                                    ),
                                              ),
                                            ),
                                          Text(
                                            item.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: tokens.displayHero.copyWith(
                                              color: tokens.heroTextPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            _metadataLine(item),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: tokens.metaLabel.copyWith(
                                              color: tokens.heroTextSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (collapsed)
                              IgnorePointer(
                                child: ClipRect(
                                  child: BackdropFilter(
                                    filter: ImageFilter.blur(
                                      sigmaX: 16,
                                      sigmaY: 16,
                                    ),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            tokens.canvas.withValues(
                                              alpha: 0.68,
                                            ),
                                            tokens.canvas.withValues(
                                              alpha: 0.14,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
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

                        if (bundle.metadataUnavailable) ...[
                          SizedBox(height: tokens.gutterXl),
                          GlassContainer(
                            borderRadius: BorderRadius.circular(
                              tokens.radiusCard,
                            ),
                            padding: EdgeInsets.all(tokens.gutterMd),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.cloud_off_rounded,
                                  size: 20,
                                  color: tokens.textSecondary,
                                ),
                                SizedBox(width: tokens.gutterSm),
                                Expanded(
                                  child: Text(
                                    'Cast & similar titles unavailable right now.',
                                    style: tokens.metaLabel.copyWith(
                                      color: tokens.textSecondary,
                                    ),
                                  ),
                                ),
                                GlassPillButton(
                                  label: 'Retry',
                                  icon: CupertinoIcons.refresh,
                                  minHeight: 36,
                                  horizontalPadding: 12,
                                  onTap: () => ref.invalidate(
                                    mediaDetailProvider(widget.mediaId),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        if (bundle.recommendations.isNotEmpty) ...[
                          SizedBox(height: tokens.gutterXl),
                          Text('More Like This', style: tokens.titleSection),
                          SizedBox(height: tokens.gutterMd),
                          SizedBox(
                            height:
                                (112.0 * 1.5) +
                                MediaQuery.textScalerOf(context).scale(42) +
                                14,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: bundle.recommendations.length,
                              separatorBuilder: (_, _) =>
                                  SizedBox(width: tokens.gutterMd),
                              itemBuilder: (context, index) {
                                final rec = bundle.recommendations[index];
                                final recHero = enableHero
                                    ? 'hero_rec_${item.id}_${rec.id}'
                                    : null;
                                return PrisvaStaggerEntrance(
                                  index: index,
                                  child: SizedBox(
                                    width: 112,
                                    child: PosterCard(
                                      item: rec,
                                      heroTag: recHero,
                                      onTap: () => context.push(
                                        recHero != null
                                            ? Uri(
                                                path: '/detail/${rec.id}',
                                                queryParameters: {
                                                  'heroTag': recHero,
                                                },
                                              ).toString()
                                            : '/detail/${rec.id}',
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ]),
                    ),
                  ),
                  if (topInset < 0)
                    const SliverToBoxAdapter(child: SizedBox.shrink()),
                ],
              );
            },
          ),
        ),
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
              icon: isReminded ? CupertinoIcons.bell_fill : CupertinoIcons.bell,
              isPrimary: true,
              onTap: () => showReleaseAlertsSignInSheet(context, item: item),
            ),
          ),
          SizedBox(width: tokens.gutterSm),
          GlassCircleButton(
            size: 48,
            icon: CupertinoIcons.play_rectangle,
            semanticLabel: 'Watch Trailer',
            onTap: () => showInAppTrailerSheet(
              context,
              item: item,
              youtubeId: bundle.trailerYouTubeId,
              trailerTitle: bundle.trailerTitle,
              onWatchFull: () =>
                  showReleaseAlertsSignInSheet(context, item: item),
            ),
          ),
          SizedBox(width: tokens.gutterSm),
          GlassCircleButton(
            size: 48,
            icon: inLibrary
                ? CupertinoIcons.bookmark_fill
                : CupertinoIcons.bookmark,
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
              ? (libEntry != null
                    ? 'Resume ${libEntry.progressLabel}'
                    : 'Watch S1 · E1')
              : (libEntry != null ? 'Resume' : 'Play'));

    return Row(
      children: [
        Expanded(
          child: GlassPillButton(
            label: primaryLabel,
            icon: CupertinoIcons.play_fill,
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
          icon: inLibrary
              ? CupertinoIcons.bookmark_fill
              : CupertinoIcons.bookmark,
          semanticLabel: 'Library status',
          onTap: () => showLibraryStatusSheet(context, item: item),
        ),
        SizedBox(width: tokens.gutterXs),
        GlassCircleButton(
          size: 46,
          icon: CupertinoIcons.arrow_down_circle,
          semanticLabel: 'Download',
          onTap: () {
            final firstEp = bundle.episodes.isNotEmpty
                ? bundle.episodes.first
                : null;
            final epLabel = item.type == MediaType.movie
                ? null
                : (item.type == MediaType.series
                      ? 'S${firstEp?.seasonNumber ?? 1} · E${firstEp?.episodeNumber ?? 1}'
                      : 'Ep ${firstEp?.episodeNumber ?? 1} (${_isDubSelected ? "DUB" : "SUB"})');
            showDownloadOptionsSheet(
              context,
              item: item,
              streams: bundle.streams,
              episodeLabel: epLabel,
              seasonNumber: firstEp?.seasonNumber ?? 1,
              episodeNumber: firstEp?.episodeNumber ?? 1,
              isDub: _isDubSelected,
            );
          },
        ),
      ],
    );
  }
}

class _DetailLoadingView extends StatelessWidget {
  const _DetailLoadingView({this.previewItem, this.heroTag});

  final MediaItem? previewItem;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final heroHeight = (MediaQuery.sizeOf(context).height * 0.45).clamp(
      320.0,
      440.0,
    );
    final item = previewItem;
    final noMotion = MediaQuery.disableAnimationsOf(context);

    Widget heroBg = item != null
        ? PrisvaArtworkSurface(
            colors: item.accentColors,
            title: item.title,
            imageUrl: item.backdropUrl ?? item.posterUrl,
            memCacheWidth: 1280,
            showVignette: false,
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [tokens.surfaceElevated, tokens.surface, tokens.canvas],
              ),
            ),
          );

    if (item != null && heroTag != null && !noMotion) {
      heroBg = Hero(tag: heroTag!, child: heroBg);
    }

    return CustomScrollView(
      primary: false,
      slivers: [
        SliverAppBar(
          expandedHeight: heroHeight,
          pinned: true,
          backgroundColor: tokens.canvas,
          automaticallyImplyLeading: false,
          title: Align(
            alignment: Alignment.centerLeft,
            child: GlassCircleButton(
              size: 44,
              icon: CupertinoIcons.chevron_back,
              semanticLabel: 'Back',
              crystalClear: true,
              onTap: () =>
                  context.canPop() ? context.pop() : context.go('/home'),
            ),
          ),
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(
              fit: StackFit.expand,
              children: [
                heroBg,
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.25, 0.65, 1.0],
                      colors: [
                        tokens.canvas.withValues(alpha: 0.65),
                        Colors.transparent,
                        tokens.canvas.withValues(alpha: 0.78),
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
                      if (item != null) ...[
                        Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.displayHero.copyWith(
                            color: tokens.textPrimary,
                          ),
                        ),
                        SizedBox(height: tokens.gutterXs),
                        Text(
                          [
                            '${item.year}',
                            if (item.genres.isNotEmpty)
                              item.genres.take(2).join(' · '),
                            if (item.rating > 0)
                              '★ ${item.rating.toStringAsFixed(1)}',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ] else ...[
                        PrisvaSkeletonBlock(
                          width: MediaQuery.sizeOf(context).width * 0.66,
                          height: 30,
                          borderRadius: tokens.radiusSm,
                        ),
                        SizedBox(height: tokens.gutterSm),
                        PrisvaSkeletonBlock(
                          width: MediaQuery.sizeOf(context).width * 0.38,
                          height: 13,
                          borderRadius: tokens.radiusPill,
                        ),
                      ],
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
            tokens.gutterLg,
            tokens.gutterLg,
            tokens.gutterXl,
          ),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (item != null) ...[
                  Wrap(
                    spacing: tokens.gutterSm,
                    runSpacing: tokens.gutterSm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      GlassPillButton(
                        label: 'Watch Trailer',
                        icon: Icons.play_circle_outline_rounded,
                        isPrimary: true,
                        onTap: () => showInAppTrailerSheet(context, item: item),
                      ),
                      PrisvaSkeletonBlock(
                        width: 48,
                        height: 48,
                        borderRadius: tokens.radiusPill,
                      ),
                      PrisvaSkeletonBlock(
                        width: 48,
                        height: 48,
                        borderRadius: tokens.radiusPill,
                      ),
                    ],
                  ),
                  if (item.synopsis.trim().isNotEmpty) ...[
                    SizedBox(height: tokens.gutterMd),
                    Text(
                      item.synopsis,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.bodyPrimary.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ] else
                  Row(
                    children: [
                      PrisvaSkeletonBlock(
                        width: 132,
                        height: 48,
                        borderRadius: tokens.radiusPill,
                      ),
                      SizedBox(width: tokens.gutterSm),
                      PrisvaSkeletonBlock(
                        width: 48,
                        height: 48,
                        borderRadius: tokens.radiusPill,
                      ),
                    ],
                  ),
                SizedBox(height: tokens.gutterXl),
                PrisvaSkeletonBlock(
                  width: 148,
                  height: 18,
                  borderRadius: tokens.radiusPill,
                ),
                SizedBox(height: tokens.gutterMd),
                if (item?.type == MediaType.anime) ...[
                  PrisvaSkeletonBlock(
                    width: double.infinity,
                    height: 44,
                    borderRadius: tokens.radiusPill,
                  ),
                  SizedBox(height: tokens.gutterLg),
                  const PrisvaEpisodeRowSkeleton(),
                  SizedBox(height: tokens.gutterMd),
                  const PrisvaEpisodeRowSkeleton(),
                  SizedBox(height: tokens.gutterMd),
                  const PrisvaEpisodeRowSkeleton(),
                ] else if (item?.type == MediaType.series) ...[
                  const PrisvaEpisodeRowSkeleton(),
                  SizedBox(height: tokens.gutterMd),
                  const PrisvaEpisodeRowSkeleton(),
                  SizedBox(height: tokens.gutterMd),
                  const PrisvaEpisodeRowSkeleton(),
                ] else ...[
                  const PrisvaCastRowSkeleton(),
                  SizedBox(height: tokens.gutterXl),
                  PrisvaSkeletonBlock(
                    width: 136,
                    height: 18,
                    borderRadius: tokens.radiusPill,
                  ),
                  SizedBox(height: tokens.gutterMd),
                  SizedBox(
                    height: 214,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: 3,
                      separatorBuilder: (_, _) =>
                          SizedBox(width: tokens.gutterMd),
                      itemBuilder: (_, _) =>
                          const PrisvaPosterSkeleton(width: 112),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
