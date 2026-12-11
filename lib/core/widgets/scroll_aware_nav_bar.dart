import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';

/// Enhanced Floating Glass Nav Bar with Opentune-style scroll sink/reveal behavior.
///
/// Features:
/// - Sinks (hides) when user scrolls down past [sinkThreshold]
/// - Reveals (shows) when user scrolls up past [revealThreshold]
/// - Smooth 250ms easeOutCubic animations matching Prisva motion guide
/// - Maintains 48dp+ touch targets and accessibility semantics
class ScrollAwareFloatingNavBar extends StatefulWidget {
  const ScrollAwareFloatingNavBar({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onSearchTap,
    required this.scrollController,
    this.sinkThreshold = 200.0,
    this.revealThreshold = 100.0,
    this.showSettings = true,
    this.onSettingsTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onSearchTap;
  final ScrollController scrollController;
  final double sinkThreshold;
  final double revealThreshold;
  final bool showSettings;
  final VoidCallback? onSettingsTap;

  @override
  State<ScrollAwareFloatingNavBar> createState() => _ScrollAwareFloatingNavBarState();
}

class _ScrollAwareFloatingNavBarState extends State<ScrollAwareFloatingNavBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;
  late final Animation<double> _translateAnimation;
  late final Animation<double> _opacityAnimation;
  late final Animation<double> _scaleAnimation;

  double _accumulatedScroll = 0.0;
  bool _isVisible = true;
  ScrollDirection _lastScrollDirection = ScrollDirection.idle;

  static const _tabs = [
    (label: 'Home', icon: Icons.home_rounded, outline: Icons.home_outlined),
    (
      label: 'Library',
      icon: Icons.video_library_rounded,
      outline: Icons.video_library_outlined,
    ),
    (
      label: 'Offline',
      icon: Icons.download_for_offline_rounded,
      outline: Icons.download_for_offline_outlined,
    ),
    (
      label: 'Sources',
      icon: Icons.extension_rounded,
      outline: Icons.extension_outlined,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 250),
      vsync: this,
    );
    _translateAnimation = Tween<double>(begin: 0.0, end: 100.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );
    _opacityAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );

    widget.scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScroll);
    _animationController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!widget.scrollController.hasClients) return;

    final currentOffset = widget.scrollController.offset;
    final delta = currentOffset - _accumulatedScroll;
    _accumulatedScroll = currentOffset;

    if (delta.abs() < 1.0) return; // Ignore micro-scroll

    final direction = delta > 0 ? ScrollDirection.down : ScrollDirection.up;

    // Reset accumulator on direction change to prevent flicker
    if (_lastScrollDirection != ScrollDirection.idle &&
        direction != _lastScrollDirection) {
      _accumulatedScroll = currentOffset;
    }
    _lastScrollDirection = direction;

    if (direction == ScrollDirection.down && _isVisible) {
      if (currentOffset > widget.sinkThreshold) {
        _hideNavBar();
      }
    } else if (direction == ScrollDirection.up && !_isVisible) {
      // Reveal immediately on upward scroll
      _showNavBar();
    }
  }

  void _hideNavBar() {
    if (!_isVisible) return;
    _isVisible = false;
    _animationController.forward();
    HapticFeedback.lightImpact();
  }

  void _showNavBar() {
    if (_isVisible) return;
    _isVisible = true;
    _animationController.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return AnimatedBuilder(
      animation: _animationController,
      builder: (context, child) {
        // When fully hidden, don't render at all to save performance
        if (!_isVisible && _animationController.isCompleted) {
          return const SizedBox.shrink();
        }

        return Transform.translate(
          offset: Offset(0, _translateAnimation.value),
          child: Opacity(
            opacity: _opacityAnimation.value,
            child: Transform.scale(
              scale: _scaleAnimation.value,
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  tokens.gutterLg,
                  tokens.gutterSm,
                  tokens.gutterLg,
                  bottomInset + tokens.gutterMd,
                ),
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: PrisvaLayout.clampedChromeTextScaler(context),
                  ),
                  child: _buildNavContent(tokens),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNavContent(PrisvaTokens tokens) {
    return Row(
      children: [
        Expanded(
          child: GlassContainer(
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            padding: EdgeInsets.all(tokens.gutterXs),
            child: Row(
              children: List.generate(_tabs.length, (index) {
                final tab = _tabs[index];
                final selected = widget.currentIndex == index;
                return Expanded(
                  child: Semantics(
                    identifier: 'nav_tab_${tab.label.toLowerCase()}',
                    selected: selected,
                    button: true,
                    label: tab.label,
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onTabSelected(index);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? tokens.accentPrimary
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              selected ? tab.icon : tab.outline,
                              size: 20,
                              color: selected
                                  ? tokens.onAccent
                                  : tokens.textSecondary,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tab.label,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.badgeMicro.copyWith(
                                fontSize: 11,
                                color: selected
                                    ? tokens.onAccent
                                    : tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
        SizedBox(width: tokens.gutterMd),
        GlassCircleButton(
          size: 54,
          icon: Icons.search_rounded,
          semanticLabel: 'Universal search',
          onTap: widget.onSearchTap,
        ),
        if (widget.showSettings && widget.onSettingsTap != null) ...[
          SizedBox(width: tokens.gutterSm),
          GlassCircleButton(
            size: 48,
            icon: Icons.settings_rounded,
            semanticLabel: 'Settings',
            onTap: widget.onSettingsTap!,
          ),
        ],
      ],
    );
  }
}

enum ScrollDirection { up, down, idle }