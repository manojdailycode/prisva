import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/media_cards.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/core/widgets/profile_avatar_button.dart';
import 'package:prisva_app/data/metadata/trailer_resolver_service.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/in_app_trailer_sheet.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/personalization/content_preferences_controller.dart';
import 'package:prisva_app/features/player/video_player_engine.dart';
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
    this.showHeader = true,
    this.showBrandOnly = false,
  });

  final List<MediaItem> slides;
  final double heroHeight;
  final MediaType selectedMode;
  final bool hasUnread;
  final ValueChanged<MediaType> onSelectCategory;
  final bool isLoading;
  final ValueChanged<Color?>? onAmbientColorChanged;
  final bool showHeader;
  final bool showBrandOnly;

  @override
  ConsumerState<FeaturedHeroCarousel> createState() =>
      _FeaturedHeroCarouselState();
}

class _FeaturedHeroCarouselState extends ConsumerState<FeaturedHeroCarousel>
    with WidgetsBindingObserver {
  static final Map<String, Color> _ambientCache = {};

  late PageController _pageController;
  double _viewportFraction = 1.0;
  Timer? _advanceTimer;
  Timer? _previewDwellTimer;
  int _activeIndex = 0;
  bool _userInteracting = false;

  VideoPlayerEngine? _previewEngine;
  StreamSubscription<PlayerPlaybackState>? _previewSub;
  String? _previewItemId;
  bool _previewReady = false;
  bool _previewMuted = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final style = ref.read(themeControllerProvider).heroStyle;
    _viewportFraction = style == PrisvaHeroStyle.framedCarousel ? 0.91 : 1.0;
    _pageController = PageController(viewportFraction: _viewportFraction);
    _scheduleAutoAdvance();
    _schedulePreviewDwell();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _updateAmbientForActive(),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      unawaited(_stopInlinePreview());
    }
  }

  @override
  void didUpdateWidget(covariant FeaturedHeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedMode != widget.selectedMode ||
        oldWidget.slides.length != widget.slides.length) {
      if (_activeIndex >= widget.slides.length && widget.slides.isNotEmpty) {
        _activeIndex = 0;
      }
      if (_hasSinglePageClient && widget.slides.isNotEmpty) {
        _pageController.jumpToPage(_activeIndex);
      }
      unawaited(_stopInlinePreview());
      _scheduleAutoAdvance();
      _schedulePreviewDwell();
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _updateAmbientForActive(),
      );
    }
  }

  bool get _hasSinglePageClient =>
      _pageController.hasClients && _pageController.positions.length == 1;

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
    if (widget.slides.length <= 1 || _userInteracting || _previewReady) return;
    _advanceTimer = Timer(
      Duration(seconds: afterManualInteraction ? 10 : 6),
      () {
        if (!mounted ||
            widget.slides.length <= 1 ||
            _userInteracting ||
            _previewReady) {
          return;
        }
        if (MediaQuery.disableAnimationsOf(context)) {
          _scheduleAutoAdvance();
          return;
        }
        final next = (_activeIndex + 1) % widget.slides.length;
        if (_hasSinglePageClient) {
          _pageController.animateToPage(
            next,
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
          );
        } else {
          setState(() => _activeIndex = next);
          _scheduleAutoAdvance();
          _schedulePreviewDwell();
          unawaited(_updateAmbientForActive());
        }
      },
    );
  }

  void _schedulePreviewDwell() {
    _previewDwellTimer?.cancel();
    if (widget.slides.isEmpty || _userInteracting) return;
    final mode = ref.read(themeControllerProvider).heroPreviewMode;
    if (mode == PrisvaHeroPreviewMode.off) {
      unawaited(_stopInlinePreview());
      return;
    }
    final activeItem =
        widget.slides[_activeIndex.clamp(0, widget.slides.length - 1)];
    if (_previewItemId == activeItem.id && _previewEngine != null) return;

    _previewDwellTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      unawaited(_startInlinePreview(activeItem));
    });
  }

  Future<void> _startInlinePreview(MediaItem item) async {
    final mode = ref.read(themeControllerProvider).heroPreviewMode;
    if (mode == PrisvaHeroPreviewMode.off || !mounted || _userInteracting) {
      return;
    }
    try {
      final result = await ref
          .read(trailerResolverProvider)
          .resolveForItem(item, previewOnly: true);
      final uri = result.previewVideoUri ?? result.muxedStreamUri;
      if (uri == null || !mounted) return;
      final current = widget.slides.isNotEmpty
          ? widget.slides[_activeIndex.clamp(0, widget.slides.length - 1)]
          : null;
      if (current == null || current.id != item.id) return;

      await _stopInlinePreview(notify: false);
      if (!mounted) return;

      final engine = ref.read(videoPlayerEngineFactoryProvider)();
      _previewEngine = engine;
      _previewItemId = item.id;
      _previewSub = engine.stateStream.listen((s) {
        if (!mounted) return;
        if (s.isPlaying && !_previewReady) {
          setState(() => _previewReady = true);
          _advanceTimer?.cancel();
        } else if (s.hasError) {
          unawaited(_stopInlinePreview());
        }
      });
      await engine.open(uri);
      await engine.setVolumeBoost(_previewMuted ? 0 : 100);
      if (mounted && !_previewReady) {
        setState(() => _previewReady = true);
        _advanceTimer?.cancel();
      }
    } catch (_) {
      await _stopInlinePreview(notify: false);
    }
  }

  Future<void> _stopInlinePreview({bool notify = true}) async {
    _previewDwellTimer?.cancel();
    await _previewSub?.cancel();
    _previewSub = null;
    final engine = _previewEngine;
    _previewEngine = null;
    _previewItemId = null;
    final wasReady = _previewReady;
    _previewReady = false;
    if (engine != null) {
      await engine.dispose();
    }
    if (notify && wasReady && mounted) {
      setState(() {});
      _scheduleAutoAdvance();
    }
  }

  Future<void> _togglePreviewMute() async {
    final nextMuted = !_previewMuted;
    setState(() => _previewMuted = nextMuted);
    await _previewEngine?.setVolumeBoost(nextMuted ? 0 : 100);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _advanceTimer?.cancel();
    _previewDwellTimer?.cancel();
    unawaited(_previewSub?.cancel());
    unawaited(_previewEngine?.dispose());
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
    final overlayHeaderOnPhoto =
        catBarPos != PrisvaCategoryBarPosition.topHeader;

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
          if (widget.showHeader || widget.showBrandOnly)
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  SizedBox(
                    width: 30,
                    height: 30,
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
                        shadows: overlayHeaderOnPhoto && !tokens.isDark
                            ? [
                                Shadow(
                                  color: Colors.white.withValues(alpha: 0.65),
                                  blurRadius: 10,
                                ),
                              ]
                            : null,
                      ),
                    ),
                  ),
                  if (widget.showHeader)
                    PrisvaGlassActionCluster(
                      onSearchTap: showTopSearch
                          ? () => context.push('/search')
                          : null,
                      showUnreadDot: widget.hasUnread,
                      onNotificationsTap: () => context.push('/notifications'),
                      onProfileTap: () => showPrisvaProfileSheet(context),
                    ),
                ],
              ),
            )
          else if (catBarPos == PrisvaCategoryBarPosition.topHeader)
            const SizedBox(height: 44),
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

    // Keep one consistent Column structure across categoryBarPosition changes so
    // PageView.builder never reparents across tree depths with 2 ScrollPositions.
    if (catBarPos == PrisvaCategoryBarPosition.topHeader &&
        slides.isEmpty &&
        !widget.isLoading) {
      return topBar;
    }
    final isTopBarMode = catBarPos == PrisvaCategoryBarPosition.topHeader;
    final headerBudget = topInset + 98.0;
    final effectiveHeroHeight = isTopBarMode
        ? (widget.heroHeight - headerBudget).clamp(250.0, 450.0)
        : widget.heroHeight;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isTopBarMode) topBar,
        if (isWide && activeItem != null && !widget.isLoading)
          _buildTabletSplitHero(
            context,
            tokens: tokens,
            item: activeItem,
            slides: slides,
            currentIndex: currentIndex,
            heroHeight: effectiveHeroHeight,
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
            heroHeight: effectiveHeroHeight,
            isFramed: isFramed,
            noMotion: noMotion,
            hasPlayableEnvironment: hasPlayableEnvironment,
            inLibrary: inLibrary,
            isReminded: isReminded,
            notifications: notifications,
            overlayTopBar:
                (!isTopBarMode && (widget.showHeader || widget.showBrandOnly))
                ? topBar
                : null,
          ),
      ],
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
                key: const ValueKey<String>('hero_stage_pager'),
                controller: _pageController,
                itemCount: slides.length,
                onPageChanged: (index) {
                  setState(() => _activeIndex = index);
                  unawaited(_stopInlinePreview());
                  _scheduleAutoAdvance();
                  _schedulePreviewDwell();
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
                      if (_hasSinglePageClient &&
                          _pageController.position.haveDimensions) {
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

            // Multi-stop dark cinema scrim: crisp untouched mid artwork + high-contrast lower overlay even in Light Mode.
            IgnorePointer(
              child: Container(
                margin: isFramed
                    ? EdgeInsets.symmetric(horizontal: tokens.gutterLg)
                    : EdgeInsets.zero,
                decoration: BoxDecoration(
                  borderRadius: isFramed
                      ? BorderRadius.circular(tokens.radiusHero)
                      : (tokens.isDark
                            ? BorderRadius.zero
                            : BorderRadius.vertical(
                                bottom: Radius.circular(tokens.radiusHero),
                              )),
                  boxShadow: !isFramed && !tokens.isDark
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ]
                      : null,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: overlayTopBar != null
                        ? const [0.0, 0.16, 0.30, 0.48, 0.68, 0.88, 1.0]
                        : const [0.0, 0.48, 0.68, 0.88, 1.0],
                    colors: overlayTopBar != null
                        ? [
                            tokens.isDark
                                ? const Color(0x7806080D)
                                : tokens.canvas.withValues(alpha: 0.24),
                            tokens.isDark
                                ? const Color(0x2806080D)
                                : Colors.transparent,
                            Colors.transparent,
                            Colors.transparent,
                            (tokens.isDark
                                    ? tokens.canvas
                                    : const Color(0xFF07090F))
                                .withValues(alpha: 0.58),
                            (tokens.isDark
                                    ? tokens.canvas
                                    : const Color(0xFF06080E))
                                .withValues(alpha: 0.86),
                            tokens.isDark
                                ? tokens.canvas
                                : const Color(0xEC080B12),
                          ]
                        : [
                            Colors.transparent,
                            Colors.transparent,
                            (tokens.isDark
                                    ? tokens.canvas
                                    : const Color(0xFF07090F))
                                .withValues(alpha: 0.58),
                            (tokens.isDark
                                    ? tokens.canvas
                                    : const Color(0xFF06080E))
                                .withValues(alpha: 0.86),
                            tokens.isDark
                                ? tokens.canvas
                                : const Color(0xEC080B12),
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
        : (tokens.isDark
              ? BorderRadius.zero
              : BorderRadius.vertical(
                  bottom: Radius.circular(tokens.radiusHero),
                ));
    final showPreview =
        _previewReady && _previewItemId == item.id && _previewEngine != null;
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
          child: Stack(
            fit: StackFit.expand,
            children: [
              _HeroBackdropSlide(item: item),
              if (showPreview)
                _previewEngine!.buildVideoSurface(fit: BoxFit.cover),
            ],
          ),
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
                  onCinemaBackdrop: false,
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
    bool onCinemaBackdrop = true,
  }) {
    final fgPrimary = onCinemaBackdrop
        ? tokens.heroTextPrimary
        : tokens.textPrimary;
    final fgSecondary = onCinemaBackdrop
        ? tokens.heroTextSecondary
        : tokens.textSecondary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: onCinemaBackdrop
                      ? tokens.scrimTop.withValues(alpha: 0.42)
                      : tokens.surfaceElevated,
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  border: Border.all(
                    color: onCinemaBackdrop
                        ? tokens.heroTextPrimary.withValues(alpha: 0.28)
                        : tokens.borderHairline,
                  ),
                ),
                child: Text(
                  _slideBadge(activeItem),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.badgeMicro.copyWith(
                    color: fgPrimary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.55,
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
                      if (_hasSinglePageClient) {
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
                              : fgSecondary.withValues(alpha: 0.48),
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
        AnimatedSwitcher(
          duration: PrisvaMotion.resolveDuration(
            context,
            PrisvaMotion.tabCrossfade,
          ),
          switchInCurve: PrisvaMotion.standardCurve,
          switchOutCurve: Curves.easeIn,
          layoutBuilder: (currentChild, previousChildren) => Stack(
            alignment: Alignment.centerLeft,
            children: [...previousChildren, ?currentChild],
          ),
          child: KeyedSubtree(
            key: ValueKey<String>('hero_meta_${activeItem.id}'),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => context.push('/detail/${activeItem.id}'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    activeItem.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.displayHero.copyWith(color: fgPrimary),
                  ),
                  SizedBox(height: tokens.gutterXs),
                  Text(
                    _heroMetadataLine(activeItem),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.metaLabel.copyWith(color: fgSecondary),
                  ),
                  if (activeItem.synopsis.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      activeItem.synopsis,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.metaLabel.copyWith(color: fgSecondary),
                    ),
                  ],
                ],
              ),
            ),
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
                    ? CupertinoIcons.bell_fill
                    : CupertinoIcons.bell,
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
                    ? CupertinoIcons.play_fill
                    : CupertinoIcons.info_circle_fill,
                isPrimary: true,
                minHeight: 44,
                horizontalPadding: 18,
                onTap: () => context.push('/detail/${activeItem.id}'),
              ),
            GlassPillButton(
              label: 'Trailer',
              icon: CupertinoIcons.play_rectangle,
              semanticsLabel: 'Watch trailer',
              onDarkMedia: onCinemaBackdrop,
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
                  ? CupertinoIcons.bookmark_fill
                  : CupertinoIcons.bookmark,
              semanticLabel: inLibrary ? 'In My List' : 'Add to My List',
              onDarkMedia: onCinemaBackdrop,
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
            if (_previewReady && _previewItemId == activeItem.id)
              GlassCircleButton(
                size: 44,
                icon: _previewMuted
                    ? CupertinoIcons.speaker_slash_fill
                    : CupertinoIcons.speaker_2_fill,
                semanticLabel: _previewMuted
                    ? 'Unmute hero preview'
                    : 'Mute hero preview',
                onDarkMedia: onCinemaBackdrop,
                onTap: _togglePreviewMute,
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
