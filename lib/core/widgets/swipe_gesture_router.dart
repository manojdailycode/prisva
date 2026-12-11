import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';

/// Swipe gesture router enabling smooth horizontal swipe navigation between tabs.
///
/// Features:
/// - Swipe left/right to navigate between 4 main tabs
/// - Rubber-band resistance at edges (like Opentune)
/// - Haptic feedback on tab change
/// - Active tab indicator capsule animation
class SwipeGestureRouter extends StatefulWidget {
  const SwipeGestureRouter({
    super.key,
    required this.children,
    required this.currentIndex,
    required this.onTabChanged,
    this.swipeThreshold = 30.0,
    this.maxSwipeFraction = 0.35,
    this.resistanceFactor = 0.6,
  });

  final List<Widget> children;
  final int currentIndex;
  final ValueChanged<int> onTabChanged;
  final double swipeThreshold;
  final double maxSwipeFraction; // Max swipe as fraction of width (0.35 = 35%)
  final double resistanceFactor; // Resistance beyond threshold (0.6 = rubber band)

  @override
  State<SwipeGestureRouter> createState() => _SwipeGestureRouterState();
}

class _SwipeGestureRouterState extends State<SwipeGestureRouter>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;
  double _dragOffset = 0.0;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: widget.currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _handleDragUpdate(DragUpdateDetails details, double width) {
    if (widget.children.length <= 1) return;

    final delta = details.delta.dx;
    final maxDrag = width * widget.maxSwipeFraction;

    setState(() {
      _dragOffset += delta;
      // Apply rubber-band resistance at edges
      if (_dragOffset.abs() > maxDrag) {
        final overflow = _dragOffset.abs() - maxDrag;
        _dragOffset = _dragOffset.sign * (maxDrag + overflow * widget.resistanceFactor);
      }
      _isDragging = true;
    });
  }

  void _handleDragEnd(DragEndDetails details, double width) {
    if (widget.children.length <= 1) return;

    final velocity = details.velocity.pixelsPerSecond.dx;

    int targetIndex = widget.currentIndex;
    bool shouldAnimate = false;

    // Determine target based on drag distance and velocity
    if (_dragOffset > widget.swipeThreshold || velocity > 500) {
      // Swipe right → previous tab
      targetIndex = (widget.currentIndex - 1).clamp(0, widget.children.length - 1);
      shouldAnimate = true;
    } else if (_dragOffset < -widget.swipeThreshold || velocity < -500) {
      // Swipe left → next tab
      targetIndex = (widget.currentIndex + 1).clamp(0, widget.children.length - 1);
      shouldAnimate = true;
    }

    if (shouldAnimate && targetIndex != widget.currentIndex) {
      HapticFeedback.selectionClick();
      widget.onTabChanged(targetIndex);
      _pageController.animateToPage(
        targetIndex,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    } else {
      // Snap back
      _pageController.animateToPage(
        widget.currentIndex,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    }

    setState(() {
      _dragOffset = 0.0;
      _isDragging = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          onHorizontalDragUpdate: (details) =>
              _handleDragUpdate(details, constraints.maxWidth),
          onHorizontalDragEnd: (details) =>
              _handleDragEnd(details, constraints.maxWidth),
          onHorizontalDragCancel: () {
            setState(() {
              _dragOffset = 0.0;
              _isDragging = false;
            });
            _pageController.animateToPage(
              widget.currentIndex,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
            );
          },
          child: Stack(
            children: [
              PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (index) {
                  if (!_isDragging) {
                    widget.onTabChanged(index);
                  }
                },
                children: widget.children,
              ),
              // Visual drag feedback: subtle glow shift
              if (_isDragging && _dragOffset != 0)
                IgnorePointer(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 50),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: _dragOffset > 0
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        end: _dragOffset > 0
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        colors: [
                          tokens.accentPrimary.withValues(
                            alpha: (_dragOffset.abs() / (constraints.maxWidth * 0.35))
                                .clamp(0.0, 0.15),
                          ),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
          ),
        );
      },
    );
  }
}

/// Reusable swipeable list item (for "Play Next" / "Add to Queue" actions).
///
/// Implements Opentune-style rubber-banding with configurable thresholds.
class SwipeableListItem extends StatefulWidget {
  const SwipeableListItem({
    super.key,
    required this.child,
    this.onLeftSwipe, // Swipe right → left action (e.g., "Play Next")
    this.onRightSwipe, // Swipe left → right action (e.g., "Add to Queue")
    this.leftActionLabel = 'Play Next',
    this.rightActionLabel = 'Add to Queue',
    this.leftActionColor,
    this.rightActionColor,
    this.swipeThreshold = 0.35, // Fraction of width
    this.maxSwipe = 0.6, // Max rubber-band (60% of width)
    this.hapticOnAction = true,
  });

  final Widget child;
  final VoidCallback? onLeftSwipe;
  final VoidCallback? onRightSwipe;
  final String leftActionLabel;
  final String rightActionLabel;
  final Color? leftActionColor;
  final Color? rightActionColor;
  final double swipeThreshold;
  final double maxSwipe;
  final bool hapticOnAction;

  @override
  State<SwipeableListItem> createState() => _SwipeableListItemState();
}

class _SwipeableListItemState extends State<SwipeableListItem>
    with SingleTickerProviderStateMixin {
  double _dragOffset = 0.0;
  bool _actionTriggered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final leftColor = widget.leftActionColor ?? tokens.accentPrimary;
    final rightColor = widget.rightActionColor ?? tokens.accentPrimary;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDrag = constraints.maxWidth * widget.maxSwipe;
        final threshold = constraints.maxWidth * widget.swipeThreshold;

        return GestureDetector(
          onHorizontalDragUpdate: (details) {
            final delta = details.delta.dx;
            setState(() {
              _dragOffset += delta;
              // Rubber-band resistance: linear up to threshold, then 1/(x+1) decay
              if (_dragOffset.abs() > threshold) {
                final overflow = _dragOffset.abs() - threshold;
                // Opentune formula: 1 - 1/(x+1) → asymptotic to 1
                // Adapted for max 60%: threshold + (maxDrag - threshold) * (1 - 1/(overflow + 1))
                final resistanceFactor = 1.0 - 1.0 / (overflow / threshold + 1.0);
                _dragOffset = _dragOffset.sign *
                    (threshold + (maxDrag - threshold) * resistanceFactor);
              }
            });
          },
          onHorizontalDragEnd: (details) {
            final triggered = _dragOffset.abs() > threshold;
            if (triggered && !_actionTriggered) {
              _actionTriggered = true;
              if (_dragOffset > 0 && widget.onLeftSwipe != null) {
                if (widget.hapticOnAction) HapticFeedback.mediumImpact();
                widget.onLeftSwipe!();
              } else if (_dragOffset < 0 && widget.onRightSwipe != null) {
                if (widget.hapticOnAction) HapticFeedback.mediumImpact();
                widget.onRightSwipe!();
              }
            }
            _animateReset();
          },
          onHorizontalDragCancel: _animateReset,
          child: Stack(
            children: [
              // Background action indicators
              if (_dragOffset > 0 && widget.onLeftSwipe != null)
                Positioned.fill(
                  left: 0,
                  right: _dragOffset,
                  child: Container(
                    color: leftColor.withValues(alpha: 0.15),
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      widget.leftActionLabel,
                      style: tokens.titleCard.copyWith(color: leftColor),
                    ),
                  ),
                ),
              if (_dragOffset < 0 && widget.onRightSwipe != null)
                Positioned.fill(
                  left: -_dragOffset,
                  right: 0,
                  child: Container(
                    color: rightColor.withValues(alpha: 0.15),
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      widget.rightActionLabel,
                      style: tokens.titleCard.copyWith(color: rightColor),
                    ),
                  ),
                ),
              // Draggable content
              Transform.translate(
                offset: Offset(_dragOffset, 0),
                child: widget.child,
              ),
            ],
          ),
        );
      },
    );
  }

  void _animateReset() {
    setState(() {
      _dragOffset = 0.0;
      _actionTriggered = false;
    });
  }
}