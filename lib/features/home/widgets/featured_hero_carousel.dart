import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/core/widgets/profile_avatar_button.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/in_app_trailer_sheet.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/personalization/content_preferences_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

/// Multi-slide featured Hero carousel with relocated category switcher,
/// explicit Previous/Next & Play Trailer controls, 3D framed peek, tablet
/// split layout, and dynamic poster-color ambient bleed.
class FeaturedHeroCarousel extends ConsumerStatefulWidget {
  const FeaturedHeroCarousel({
    super.key,
    required this.slides,
    required this.heroHeight,
    required this.selectedMode,
    required this.hasUnread,
    required this.onSelectCategory,
    this.isLoading = false,
    this.onAmbientColorChanged,
  });

  final List<MediaItem> slides;
  final double heroHeight;
  final MediaType selectedMode;
  final bool hasUnread;
  final ValueChanged<MediaType> onSelectCategory;
  final bool isLoading;
  final ValueChanged<Color?>? onAmbientColorChanged;

  @override
  ConsumerState<FeaturedHeroCarousel> createState() =>
      _FeaturedHeroCarouselState();
}

class _FeaturedHeroCarouselState extends ConsumerState<FeaturedHeroCarousel> {
  static final Map<String, Color> _ambientCache = {};

  late PageController _pageController;
  double _viewportFraction = 1.0;
  Timer? _advanceTimer;
  int _activeIndex = 0;
  bool _userInteracting = false;

  @override
  void initState() {
    super.initState();
    final style = ref.read(themeControllerProvider).heroStyle;
    _viewportFraction = style == PrisvaHeroStyle.framedCarousel ? 0.91 : 1.0;
    _pageController = PageController(viewportFraction: _viewportFraction);
    _scheduleAutoAdvance();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _updateAmbientForActive(),
    );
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
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _updateAmbientForActive(),
      );
    }
  }

  void _syncViewportFraction(PrisvaHeroStyle style) {
    final target = style == PrisvaHeroStyle.framedCarousel ? 0.91 : 1.0;
    if ((target - _viewportFraction).abs() < 0.01) return;
    _viewportFraction = target;
    final old = _pageController;
    _pageController = PageController(
      initialPage: _activeIndex,
      viewportFraction: _viewportFraction,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  Future<void> _updateAmbientForActive() async {
    if (!mounted || widget.onAmbientColorChanged == null) return;
    final themeState = ref.read(themeControllerProvider);
    if (!themeState.ambientGlow || !themeState.usePosterAmbientColor) {
      widget.onAmbientColorChanged?.call(null);
      return;
    }
    if (widget.slides.isEmpty) {
      widget.onAmbientColorChanged?.call(null);
      return;
    }
    final item = widget.slides[_activeIndex.clamp(0, widget.slides.length - 1)];
    final cached = _ambientCache[item.id];
    if (cached != null) {
      widget.onAmbientColorChanged?.call(cached);
      return;
    }
    final rawUrl = item.posterUrl ?? item.backdropUrl;
    final safeUri = rawUrl != null
        ? PrisvaSecurityGuard.validateMediaUri(rawUrl)
        : null;
    if (safeUri == null) {
      widget.onAmbientColorChanged?.call(item.accentColors.firstOrNull);
      return;
    }
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: ResizeImage(
          CachedNetworkImageProvider(safeUri.toString()),
          width: 48,
          height: 48,
        ),
        brightness: Theme.of(context).brightness,
      ).timeout(const Duration(seconds: 3));
      if (!mounted) return;
      if (_ambientCache.length >= 30) {
        _ambientCache.remove(_ambientCache.keys.first);
      }
      _ambientCache[item.id] = scheme.primary;
      widget.onAmbientColorChanged?.call(scheme.primary);
    } catch (_) {
      if (mounted) {
        widget.onAmbientColorChanged?.call(item.accentColors.firstOrNull);
      }
    }
  }

  void _scheduleAutoAdvance({bool afterManualInteraction = false}) {
    _advanceTimer?.cancel();
    if (widget.slides.length <= 1 || _userInteracting) return;
    _advanceTimer = Timer(
      Duration(seconds: afterManualInteraction ? 10 : 6),
      () {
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
        } else {
          setState(() => _activeIndex = next);
          _scheduleAutoAdvance();
          unawaited(_updateAmbientForActive());
        }
      },
    );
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
    final themeState = ref.watch(themeControllerProvider);
    final topInset = MediaQuery.paddingOf(context).top;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 650;
    final noMotion = MediaQuery.disableAnimationsOf(context);

    _syncViewportFraction(themeState.heroStyle);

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

    final showTopSearch =
        themeState.navSearchPlacement == PrisvaNavSearchPlacement.topHeader;
    final catBarPos = themeState.categoryBarPosition;
    final isFramed = themeState.heroStyle == PrisvaHeroStyle.framedCarousel;

    final topBar = Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.gutterLg,
        topInset + tokens.gutterSm,
        tokens.gutterLg,
        tokens.gutterSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              SizedBox(
                width: 32,
                height: 32,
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
              if (showTopSearch) ...[
                GlassCircleButton(
                  size: 44,
                  icon: Icons.search_rounded,
                  semanticLabel: 'Universal search',
                  iconColor: tokens.textPrimary,
                  onTap: () => context.push('/search'),
                ),
                SizedBox(width: tokens.gutterXs),
              ],
              GlassCircleButton(
                size: 44,
                icon: Icons.notifications_outlined,
                semanticLabel: 'Release notifications',
                showBadgeDot: widget.hasUnread,
                iconColor: tokens.textPrimary,
                onTap: () => context.push('/notifications'),
              ),
              SizedBox(width: tokens.gutterXs),
              const ProfileAvatarButton(),
            ],
          ),
          if (catBarPos == PrisvaCategoryBarPosition.topHeader) ...[
            SizedBox(height: tokens.gutterSm),
            HeroCategoryPillBar(
              selected: widget.selectedMode,
              onSelected: widget.onSelectCategory,
            ),
          ],
        ],
      ),
    );

    // When categories live in Top Bar, place header ABOVE hero so art stays 100% unobstructed,
    // keeping total (topBar + heroStage) at ~56% of viewport so the first rail peeks above the fold.
    if (catBarPos == PrisvaCategoryBarPosition.topHeader) {
      if (slides.isEmpty && !widget.isLoading) {
        return topBar;
      }
      final headerBudget = topInset + 98.0;
      final adjustedHeroHeight = (widget.heroHeight - headerBudget).clamp(
        250.0,
        450.0,
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          topBar,
          if (isWide && activeItem != null && !widget.isLoading)
            _buildTabletSplitHero(
              context,
              tokens: tokens,
              item: activeItem,
              slides: slides,
              currentIndex: currentIndex,
              heroHeight: adjustedHeroHeight,
              hasPlayableEnvironment: hasPlayableEnvironment,
              inLibrary: inLibrary,
              isReminded: isReminded,
              notifications: notifications,
            )
          else
            _buildHeroStage(
              context,
              tokens: tokens,
              themeState: themeState,
              slides: slides,
              activeItem: activeItem,
              currentIndex: currentIndex,
              heroHeight: adjustedHeroHeight,
              isFramed: isFramed,
              noMotion: noMotion,
              hasPlayableEnvironment: hasPlayableEnvironment,
              inLibrary: inLibrary,
              isReminded: isReminded,
              notifications: notifications,
              overlayTopBar: null,
            ),
        ],
      );
    }

    // Full-bleed / Below-Hero mode: overlay only compact icon bar at top, leaving middle art open.
    return _buildHeroStage(
      context,
      tokens: tokens,
      themeState: themeState,
      slides: slides,
      activeItem: activeItem,
      currentIndex: currentIndex,
      heroHeight: widget.heroHeight,
      isFramed: isFramed,
      noMotion: noMotion,
      hasPlayableEnvironment: hasPlayableEnvironment,
      inLibrary: inLibrary,
      isReminded: isReminded,
      notifications: notifications,
      overlayTopBar: topBar,
    );
  }

  Widget _buildHeroStage(
    BuildContext context, {
    required PrisvaTokens tokens,
    required PrisvaThemeState themeState,
    required List<MediaItem> slides,
    required MediaItem? activeItem,
    required int currentIndex,
    required double heroHeight,
    required bool isFramed,
    required bool noMotion,
    required bool hasPlayableEnvironment,
    required bool inLibrary,
    required bool isReminded,
    required NotificationsState notifications,
    required Widget? overlayTopBar,
  }) {
    final use3d = themeState.enable3dEffects && !noMotion && isFramed;

    return SizedBox(
      height: heroHeight,
      child: Listener(
        onPointerDown: (_) {
          _userInteracting = true;
          _advanceTimer?.cancel();
        },
        onPointerUp: (_) {
          _userInteracting = false;
          _scheduleAutoAdvance(afterManualInteraction: true);
        },
        onPointerCancel: (_) {
          _userInteracting = false;
          _scheduleAutoAdvance(afterManualInteraction: true);
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (slides.isEmpty)
              Container(
                margin: isFramed
                    ? EdgeInsets.symmetric(horizontal: tokens.gutterLg)
                    : EdgeInsets.zero,
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: isFramed
                      ? BorderRadius.circular(tokens.radiusHero)
                      : BorderRadius.zero,
                ),
              )
            else if (slides.length == 1)
              _buildSlideFrame(
                context,
                tokens: tokens,
                item: slides.first,
                isFramed: isFramed,
              )
            else
              PageView.builder(
                controller: _pageController,
                itemCount: slides.length,
                onPageChanged: (index) {
                  setState(() => _activeIndex = index);
                  _scheduleAutoAdvance();
                  unawaited(_updateAmbientForActive());
                },
                itemBuilder: (context, index) {
                  final child = _buildSlideFrame(
                    context,
                    tokens: tokens,
                    item: slides[index],
                    isFramed: isFramed,
                  );
                  if (!use3d) return child;
                  return AnimatedBuilder(
                    animation: _pageController,
                    builder: (context, inner) {
                      var delta = 0.0;
                      if (_pageController.position.haveDimensions) {
                        delta =
                            ((_pageController.page ?? currentIndex.toDouble()) -
                                    index)
                                .clamp(-1.0, 1.0);
                      }
                      final scale = 1.0 - (delta.abs() * 0.06);
                      final matrix = Matrix4.identity()
                        ..setEntry(3, 2, 0.001)
                        ..rotateY(delta * 0.12)
                        ..scaleByDouble(scale, scale, 1.0, 1.0);
                      return Transform(
                        transform: matrix,
                        alignment: Alignment.center,
                        child: inner,
                      );
                    },
                    child: child,
                  );
                },
              ),

            // Multi-stop cinema scrim keeping middle key-art clean & lower controls high contrast
            IgnorePointer(
              child: Container(
                margin: isFramed
                    ? EdgeInsets.symmetric(horizontal: tokens.gutterLg)
                    : EdgeInsets.zero,
                decoration: BoxDecoration(
                  borderRadius: isFramed
                      ? BorderRadius.circular(tokens.radiusHero)
                      : BorderRadius.zero,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: overlayTopBar != null
                        ? const [0.0, 0.28, 0.50, 0.78, 1.0]
                        : const [0.0, 0.40, 0.72, 0.90, 1.0],
                    colors: overlayTopBar != null
                        ? [
                            tokens.canvas.withValues(
                              alpha: tokens.isDark ? 0.68 : 0.84,
                            ),
                            Colors.transparent,
                            Colors.transparent,
                            tokens.canvas.withValues(
                              alpha: tokens.isDark ? 0.84 : 0.92,
                            ),
                            tokens.canvas,
                          ]
                        : [
                            Colors.transparent,
                            Colors.transparent,
                            tokens.canvas.withValues(
                              alpha: tokens.isDark ? 0.76 : 0.88,
                            ),
                            tokens.canvas.withValues(
                              alpha: tokens.isDark ? 0.92 : 0.97,
                            ),
                            tokens.canvas,
                          ],
                  ),
                ),
              ),
            ),

            if (activeItem != null && !widget.isLoading)
              Positioned(
                left: isFramed ? tokens.gutterXl + 4 : tokens.gutterLg,
                right: isFramed ? tokens.gutterXl + 4 : tokens.gutterLg,
                bottom: tokens.gutterMd,
                child: _buildHeroLowerOverlay(
                  context,
                  tokens: tokens,
                  activeItem: activeItem,
                  slides: slides,
                  currentIndex: currentIndex,
                  hasPlayableEnvironment: hasPlayableEnvironment,
                  inLibrary: inLibrary,
                  isReminded: isReminded,
                  notifications: notifications,
                ),
              ),

            if (widget.isLoading)
              Positioned(
                left: tokens.gutterLg,
                right: tokens.gutterLg,
                bottom: tokens.gutterMd,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PrisvaSkeletonBlock(
                      width: 84,
                      height: 16,
                      borderRadius: tokens.radiusPill,
                    ),
                    SizedBox(height: tokens.gutterSm),
                    PrisvaSkeletonBlock(
                      width: MediaQuery.sizeOf(context).width * 0.62,
                      height: 30,
                      borderRadius: tokens.radiusSm,
                    ),
                    SizedBox(height: tokens.gutterXs),
                    PrisvaSkeletonBlock(
                      width: MediaQuery.sizeOf(context).width * 0.38,
                      height: 13,
                      borderRadius: tokens.radiusPill,
                    ),
                    SizedBox(height: tokens.gutterMd),
                    Row(
                      children: [
                        PrisvaSkeletonBlock(
                          width: 112,
                          height: 44,
                          borderRadius: tokens.radiusPill,
                        ),
                        SizedBox(width: tokens.gutterSm),
                        PrisvaSkeletonBlock(
                          width: 112,
                          height: 44,
                          borderRadius: tokens.radiusPill,
                        ),
                      ],
                    ),
                  ],
                ),
              ),

            if (overlayTopBar != null)
              Positioned(top: 0, left: 0, right: 0, child: overlayTopBar),
          ],
        ),
      ),
    );
  }

  Widget _buildSlideFrame(
    BuildContext context, {
    required PrisvaTokens tokens,
    required MediaItem item,
    required bool isFramed,
  }) {
    final radius = isFramed
        ? BorderRadius.circular(tokens.radiusHero)
        : BorderRadius.zero;
    return Padding(
      padding: isFramed
          ? EdgeInsets.symmetric(horizontal: tokens.gutterSm)
          : EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: isFramed
                ? Border.all(
                    color: tokens.hasAccentBorderGlow
                        ? tokens.accentPrimary.withValues(alpha: 0.45)
                        : tokens.borderHairline,
                  )
                : null,
          ),
          child: _HeroBackdropSlide(item: item),
        ),
      ),
    );
  }

  Widget _buildTabletSplitHero(
    BuildContext context, {
    required PrisvaTokens tokens,
    required MediaItem item,
    required List<MediaItem> slides,
    required int currentIndex,
    required double heroHeight,
    required bool hasPlayableEnvironment,
    required bool inLibrary,
    required bool isReminded,
    required NotificationsState notifications,
  }) {
    return Container(
      height: heroHeight.clamp(320.0, 420.0),
      margin: EdgeInsets.symmetric(horizontal: tokens.gutterLg),
      padding: EdgeInsets.all(tokens.gutterLg),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(tokens.radiusHero),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildHeroLowerOverlay(
                  context,
                  tokens: tokens,
                  activeItem: item,
                  slides: slides,
                  currentIndex: currentIndex,
                  hasPlayableEnvironment: hasPlayableEnvironment,
                  inLibrary: inLibrary,
                  isReminded: isReminded,
                  notifications: notifications,
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.gutterLg),
          Expanded(
            flex: 6,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              child: slides.length <= 1
                  ? _HeroBackdropSlide(item: item)
                  : Listener(
                      onPointerDown: (_) {
                        _userInteracting = true;
                        _advanceTimer?.cancel();
                      },
                      onPointerUp: (_) {
                        _userInteracting = false;
                        _scheduleAutoAdvance(afterManualInteraction: true);
                      },
                      onPointerCancel: (_) {
                        _userInteracting = false;
                        _scheduleAutoAdvance(afterManualInteraction: true);
                      },
                      child: PageView.builder(
                        controller: _pageController,
                        itemCount: slides.length,
                        onPageChanged: (index) {
                          setState(() => _activeIndex = index);
                          _scheduleAutoAdvance();
                          unawaited(_updateAmbientForActive());
                        },
                        itemBuilder: (_, index) =>
                            _HeroBackdropSlide(item: slides[index]),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroLowerOverlay(
    BuildContext context, {
    required PrisvaTokens tokens,
    required MediaItem activeItem,
    required List<MediaItem> slides,
    required int currentIndex,
    required bool hasPlayableEnvironment,
    required bool inLibrary,
    required bool isReminded,
    required NotificationsState notifications,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: tokens.accentPrimary.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  border: Border.all(
                    color: tokens.accentPrimary.withValues(alpha: 0.45),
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
            ),
            if (slides.length > 1) ...[
              const SizedBox(width: 8),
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
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                        );
                        _scheduleAutoAdvance(afterManualInteraction: true);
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
                              : tokens.textMuted.withValues(alpha: 0.45),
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
                  style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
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
                horizontalPadding: 16,
                onTap: () async {
                  await ref
                      .read(notificationsControllerProvider.notifier)
                      .enableReminder(
                        activeItem,
                        withCloudSync: notifications.cloudAlertsSignedIn,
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
                label: hasPlayableEnvironment ? 'Play' : 'View Details',
                icon: hasPlayableEnvironment
                    ? Icons.play_arrow_rounded
                    : Icons.info_outline_rounded,
                isPrimary: true,
                minHeight: 44,
                horizontalPadding: 18,
                onTap: () => context.push('/detail/${activeItem.id}'),
              ),
            GlassPillButton(
              label: 'Trailer',
              icon: Icons.play_circle_outline_rounded,
              semanticsLabel: 'Watch trailer',
              minHeight: 44,
              horizontalPadding: 14,
              onTap: () => showInAppTrailerSheet(
                context,
                item: activeItem,
                onWatchFull: () => context.push('/detail/${activeItem.id}'),
              ),
            ),
            GlassCircleButton(
              size: 44,
              icon: inLibrary
                  ? Icons.bookmark_added_rounded
                  : Icons.bookmark_add_outlined,
              semanticLabel: inLibrary ? 'In My List' : 'Add to My List',
              onTap: () {
                final lib = ref.read(libraryControllerProvider.notifier);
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
          ],
        ),
      ],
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

/// Relocatable Category Switcher Bar (`All | Movies | Series | Anime`).
class HeroCategoryPillBar extends StatelessWidget {
  const HeroCategoryPillBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final MediaType selected;
  final ValueChanged<MediaType> onSelected;

  static const _modes = [
    (type: MediaType.all, label: 'All'),
    (type: MediaType.movie, label: 'Movies'),
    (type: MediaType.series, label: 'Series'),
    (type: MediaType.anime, label: 'Anime'),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: PrisvaLayout.clampedChromeTextScaler(context)),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          padding: EdgeInsets.all(tokens.gutterXs),
          decoration: BoxDecoration(
            color: tokens.surface.withValues(
              alpha: tokens.isDark ? 0.85 : 0.94,
            ),
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            border: Border.all(color: tokens.borderHairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final mode in _modes)
                Semantics(
                  button: true,
                  selected: mode.type == selected,
                  label: mode.label,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onSelected(mode.type);
                    },
                    child: AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      constraints: const BoxConstraints(minHeight: 40),
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.gutterMd,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: mode.type == selected
                            ? tokens.accentPrimary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        mode.label,
                        maxLines: 1,
                        softWrap: false,
                        style: tokens.metaLabel.copyWith(
                          fontWeight: FontWeight.w600,
                          color: mode.type == selected
                              ? tokens.onAccent
                              : tokens.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
