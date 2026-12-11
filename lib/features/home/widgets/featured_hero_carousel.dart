import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/in_app_trailer_sheet.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/personalization/content_preferences_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

/// Multi-slide featured Hero carousel for Home (`All`, `Movies`, `Series`, `Anime`)
/// with category switcher header, 7s auto-advance (pauses on touch / reduce-motion),
/// and honest source-aware CTAs.
class FeaturedHeroCarousel extends ConsumerStatefulWidget {
  const FeaturedHeroCarousel({
    super.key,
    required this.slides,
    required this.heroHeight,
    required this.selectedMode,
    required this.categoryExpanded,
    required this.hasUnread,
    required this.onToggleCategoryExpanded,
    required this.onSelectCategory,
    required this.onDismissCategory,
  });

  final List<MediaItem> slides;
  final double heroHeight;
  final MediaType selectedMode;
  final bool categoryExpanded;
  final bool hasUnread;
  final VoidCallback onToggleCategoryExpanded;
  final ValueChanged<MediaType> onSelectCategory;
  final VoidCallback onDismissCategory;

  @override
  ConsumerState<FeaturedHeroCarousel> createState() =>
      _FeaturedHeroCarouselState();
}

class _FeaturedHeroCarouselState extends ConsumerState<FeaturedHeroCarousel> {
  late final PageController _pageController;
  Timer? _advanceTimer;
  int _activeIndex = 0;
  bool _userInteracting = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _scheduleAutoAdvance();
  }

  @override
  void didUpdateWidget(covariant FeaturedHeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedMode != widget.selectedMode ||
        oldWidget.slides.length != widget.slides.length) {
      if (_activeIndex >= widget.slides.length && widget.slides.isNotEmpty) {
        _activeIndex = 0;
      }
      if (_pageController.hasClients && widget.slides.isNotEmpty) {
        _pageController.jumpToPage(_activeIndex);
      }
      _scheduleAutoAdvance();
    }
  }

  void _scheduleAutoAdvance() {
    _advanceTimer?.cancel();
    if (widget.slides.length <= 1 || _userInteracting) return;
    _advanceTimer = Timer(const Duration(seconds: 7), () {
      if (!mounted || widget.slides.length <= 1 || _userInteracting) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scheduleAutoAdvance();
        return;
      }
      final next = (_activeIndex + 1) % widget.slides.length;
      if (_pageController.hasClients) {
        _pageController.animateToPage(
          next,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final topInset = MediaQuery.paddingOf(context).top;
    final slides = widget.slides;
    final currentIndex = slides.isEmpty
        ? 0
        : _activeIndex.clamp(0, slides.length - 1);
    final activeItem = slides.isNotEmpty ? slides[currentIndex] : null;

    final libraryEntries = ref.watch(libraryControllerProvider).entries;
    final sources = ref.watch(sourcesControllerProvider);
    final localFiles = ref.watch(offlineControllerProvider).localFiles;
    final notifications = ref.watch(notificationsControllerProvider);

    final hasActiveStreamSource = sources.any(
      (s) => s.isEnabled && s.enableStreaming,
    );
    final bool hasLocalMatch =
        activeItem != null &&
        localFiles.any(
          (f) =>
              f.matchedMediaId == activeItem.id ||
              (f.cleanTitle ?? f.fileName).toLowerCase().contains(
                activeItem.title.toLowerCase(),
              ),
        );
    final bool hasPlayableEnvironment = hasActiveStreamSource || hasLocalMatch;

    final bool inLibrary =
        activeItem != null &&
        libraryEntries.any((e) => e.mediaId == activeItem.id);
    final bool isReminded =
        activeItem != null &&
        notifications.items.any(
          (n) => n.mediaId == activeItem.id && n.isReminderActive,
        );

    return SizedBox(
      height: widget.heroHeight,
      child: Listener(
        onPointerDown: (_) {
          _userInteracting = true;
          _advanceTimer?.cancel();
        },
        onPointerUp: (_) {
          _userInteracting = false;
          _scheduleAutoAdvance();
        },
        onPointerCancel: (_) {
          _userInteracting = false;
          _scheduleAutoAdvance();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (slides.isEmpty)
              Container(color: tokens.surface)
            else if (slides.length == 1)
              _HeroBackdropSlide(item: slides.first)
            else
              PageView.builder(
                controller: _pageController,
                itemCount: slides.length,
                onPageChanged: (index) {
                  setState(() => _activeIndex = index);
                  _scheduleAutoAdvance();
                },
                itemBuilder: (context, index) =>
                    _HeroBackdropSlide(item: slides[index]),
              ),
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.25, 0.62, 1.0],
                    colors: [
                      tokens.canvas.withValues(
                        alpha: tokens.isDark ? 0.68 : 0.45,
                      ),
                      Colors.transparent,
                      tokens.canvas.withValues(alpha: 0.72),
                      tokens.canvas,
                    ],
                  ),
                ),
              ),
            ),
            if (widget.categoryExpanded)
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: widget.onDismissCategory,
                child: const SizedBox.expand(),
              ),
            // Floating Top Header: Prisva Brand + Notification Bell + Category Pill
            Positioned(
              top: topInset + tokens.gutterMd,
              left: tokens.gutterLg,
              right: tokens.gutterLg,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GlassContainer(
                        width: 34,
                        height: 34,
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
                        padding: const EdgeInsets.all(6),
                        child: Image.asset(
                          'assets/icon/icon_foreground.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                      SizedBox(width: tokens.gutterSm),
                      Expanded(
                        child: Text(
                          'Prisva',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.titleSection.copyWith(
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                      GlassCircleButton(
                        size: 44,
                        icon: Icons.notifications_outlined,
                        semanticLabel: 'Release notifications',
                        showBadgeDot: widget.hasUnread,
                        iconColor: tokens.textPrimary,
                        onTap: () => context.push('/notifications'),
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.gutterMd),
                  _HeroCategoryPill(
                    selected: widget.selectedMode,
                    expanded: widget.categoryExpanded,
                    onToggleExpand: widget.onToggleCategoryExpanded,
                    onSelected: widget.onSelectCategory,
                  ),
                ],
              ),
            ),
            // Lower Hero Title, Synopsis & Action Row + Pagination Dots
            if (activeItem != null)
              Positioned(
                left: tokens.gutterLg,
                right: tokens.gutterLg,
                bottom: tokens.gutterMd,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.accentPrimary.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(
                              tokens.radiusPill,
                            ),
                            border: Border.all(
                              color: tokens.accentPrimary.withValues(
                                alpha: 0.45,
                              ),
                            ),
                          ),
                          child: Text(
                            _slideBadge(activeItem),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.badgeMicro.copyWith(
                              color: tokens.accentPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (slides.length > 1) ...[
                          const Spacer(),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: List.generate(slides.length, (i) {
                              final active = i == currentIndex;
                              return GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  if (_pageController.hasClients) {
                                    _pageController.animateToPage(
                                      i,
                                      duration: const Duration(
                                        milliseconds: 280,
                                      ),
                                      curve: Curves.easeOutCubic,
                                    );
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                    vertical: 8,
                                  ),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 220),
                                    width: active ? 18 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: active
                                          ? tokens.accentPrimary
                                          : tokens.textMuted.withValues(
                                              alpha: 0.45,
                                            ),
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: tokens.gutterSm),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => context.push('/detail/${activeItem.id}'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            activeItem.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.displayHero,
                          ),
                          SizedBox(height: tokens.gutterXs),
                          Text(
                            _heroMetadataLine(activeItem),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.metaLabel,
                          ),
                          if (activeItem.synopsis.trim().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              activeItem.synopsis,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.metaLabel.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    SizedBox(height: tokens.gutterMd),
                    Wrap(
                      spacing: tokens.gutterSm,
                      runSpacing: tokens.gutterSm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (activeItem.isUpcoming())
                          GlassPillButton(
                            label: isReminded ? 'Reminded' : 'Notify Me',
                            icon: isReminded
                                ? Icons.notifications_active_rounded
                                : Icons.notifications_none_rounded,
                            isPrimary: true,
                            minHeight: 44,
                            horizontalPadding: 18,
                            onTap: () async {
                              await ref
                                  .read(
                                    notificationsControllerProvider.notifier,
                                  )
                                  .enableReminder(
                                    activeItem,
                                    withCloudSync:
                                        notifications.cloudAlertsSignedIn,
                                  );
                              if (!context.mounted) return;
                              PrisvaToast.show(
                                context,
                                'Release alert saved for ${activeItem.title}',
                              );
                            },
                          )
                        else
                          GlassPillButton(
                            label: hasPlayableEnvironment
                                ? 'Play'
                                : 'View Details',
                            icon: hasPlayableEnvironment
                                ? Icons.play_arrow_rounded
                                : Icons.info_outline_rounded,
                            isPrimary: true,
                            minHeight: 44,
                            horizontalPadding: 20,
                            onTap: () =>
                                context.push('/detail/${activeItem.id}'),
                          ),
                        GlassPillButton(
                          label: inLibrary ? 'In List' : '+ My List',
                          icon: inLibrary
                              ? Icons.check_rounded
                              : Icons.bookmark_add_outlined,
                          minHeight: 44,
                          horizontalPadding: 14,
                          onTap: () {
                            final lib = ref.read(
                              libraryControllerProvider.notifier,
                            );
                            if (inLibrary) {
                              lib.removeEntry(activeItem.id);
                              PrisvaToast.show(context, 'Removed from My List');
                            } else {
                              lib.setStatus(activeItem, LibraryStatus.planning);
                              PrisvaToast.show(
                                context,
                                'Added ${activeItem.title} to My List',
                              );
                            }
                          },
                        ),
                        Tooltip(
                          message: 'Watch Trailer',
                          child: GlassCircleButton(
                            size: 44,
                            icon: Icons.theaters_rounded,
                            semanticLabel: 'Watch trailer',
                            iconColor: tokens.textPrimary,
                            onTap: () => showInAppTrailerSheet(
                              context,
                              item: activeItem,
                              onWatchFull: () =>
                                  context.push('/detail/${activeItem.id}'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _slideBadge(MediaItem item) {
    final typeLabel = switch (item.type) {
      MediaType.anime => 'ANIME',
      MediaType.series => 'SERIES',
      MediaType.movie => 'MOVIE',
      MediaType.all => 'FEATURED',
      MediaType.local => 'LOCAL',
    };
    final parts = <String>[
      if (item.isUpcoming()) 'UPCOMING',
      typeLabel,
      if (item.originalLanguage != null && item.originalLanguage!.isNotEmpty)
        ContentPreferencesState.languageNameForCode(item.originalLanguage!)
            .toUpperCase(),
      if (item.formatLabel != null && item.formatLabel!.isNotEmpty)
        item.formatLabel!,
    ];
    return parts.join(' · ');
  }

  static String _heroMetadataLine(MediaItem item) {
    if (item.isUpcoming()) {
      final days = item.daysUntilRelease();
      return '${item.year} · ${item.genres.take(2).join(' · ')} · Releases in ${days}d';
    }
    final genreLabel = item.genres.isNotEmpty ? item.genres.first : '';
    return [
      '${item.year}',
      if (genreLabel.isNotEmpty) genreLabel,
      if (item.durationLabel != null && item.durationLabel!.isNotEmpty)
        item.durationLabel!,
      if (item.rating > 0) '★ ${item.rating.toStringAsFixed(1)}',
    ].join(' · ');
  }
}

class _HeroBackdropSlide extends StatelessWidget {
  const _HeroBackdropSlide({required this.item});

  final MediaItem item;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => context.push('/detail/${item.id}'),
      child: PrisvaArtworkSurface(
        colors: item.accentColors,
        title: item.title,
        imageUrl: item.backdropUrl ?? item.posterUrl,
        memCacheWidth: 1080,
        showVignette: false,
      ),
    );
  }
}

class _HeroCategoryPill extends StatelessWidget {
  const _HeroCategoryPill({
    required this.selected,
    required this.expanded,
    required this.onToggleExpand,
    required this.onSelected,
  });

  final MediaType selected;
  final bool expanded;
  final VoidCallback onToggleExpand;
  final ValueChanged<MediaType> onSelected;

  static const _modes = [
    (type: MediaType.all, label: 'All'),
    (type: MediaType.movie, label: 'Movies'),
    (type: MediaType.series, label: 'Series'),
    (type: MediaType.anime, label: 'Anime'),
  ];

  String get _activeLabel {
    for (final m in _modes) {
      if (m.type == selected) return m.label;
    }
    return 'All';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: PrisvaLayout.clampedChromeTextScaler(context)),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        alignment: Alignment.centerLeft,
        child: expanded
            ? SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: GlassContainer(
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  padding: EdgeInsets.all(tokens.gutterXs),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ..._modes.map((m) {
                        final active = m.type == selected;
                        return GestureDetector(
                          onTap: () => onSelected(m.type),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            constraints: const BoxConstraints(minHeight: 36),
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.gutterLg,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? tokens.accentPrimary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(
                                tokens.radiusPill,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                m.label,
                                maxLines: 1,
                                softWrap: false,
                                style: tokens.metaLabel.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? tokens.onAccent
                                      : tokens.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                      GestureDetector(
                        onTap: onToggleExpand,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.gutterSm,
                            vertical: 6,
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : GestureDetector(
                onTap: onToggleExpand,
                child: GlassContainer(
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  padding: EdgeInsets.fromLTRB(
                    tokens.gutterLg,
                    8,
                    tokens.gutterMd,
                    8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _activeLabel,
                        style: tokens.metaLabel.copyWith(
                          color: tokens.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(width: tokens.gutterXs),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: tokens.textPrimary,
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
