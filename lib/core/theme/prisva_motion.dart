import 'package:material_ui/material_ui.dart';

/// Centralized motion tokens and reduced-motion resolver for Prisva.
class PrisvaMotion {
  PrisvaMotion._();

  static const Duration tapFeedback = Duration(milliseconds: 110);
  static const Duration tabCrossfade = Duration(milliseconds: 180);
  static const Duration stateShift = Duration(milliseconds: 220);
  static const Duration dockTransition = Duration(milliseconds: 280);
  static const Duration routeTransition = Duration(milliseconds: 300);
  static const Duration modalTransition = Duration(milliseconds: 320);
  static const Duration ambientFade = Duration(milliseconds: 450);

  static const Curve standardCurve = Curves.easeOutCubic;
  static const Curve decelerateCurve = Curves.easeOutQuart;
  static const Curve iosParallaxCurve = Cubic(0.22, 1.0, 0.36, 1.0);

  /// Returns [Duration.zero] when system or accessibility reduced-motion is active.
  static Duration resolveDuration(BuildContext context, Duration duration) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
  }
}

/// Leak-free, GPU-only staggered entrance animation shared across Home swimlanes,
/// Browse/Search/Library grids, Detail Cast, Episodes, and Watch Order cards.
class PrisvaStaggerEntrance extends StatelessWidget {
  const PrisvaStaggerEntrance({
    super.key,
    required this.index,
    required this.child,
    this.maxAnimatedIndex = 7,
    this.verticalOffset = 10.0,
  });

  final int index;
  final Widget child;
  final int maxAnimatedIndex;
  final double verticalOffset;

  @override
  Widget build(BuildContext context) {
    if (index > maxAnimatedIndex || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 210 + index * 32),
      curve: PrisvaMotion.standardCurve,
      builder: (context, t, inner) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1.0 - t) * verticalOffset),
          child: inner,
        ),
      ),
      child: child,
    );
  }
}

/// Smooth crossfade between async `loading` skeletons, `error` views, and
/// `data` layouts without replaying animations during intra-state taps.
class PrisvaAsyncFadeSwitcher extends StatelessWidget {
  const PrisvaAsyncFadeSwitcher({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: PrisvaMotion.resolveDuration(
        context,
        PrisvaMotion.dockTransition,
      ),
      switchInCurve: PrisvaMotion.standardCurve,
      switchOutCurve: Curves.easeIn,
      child: child,
    );
  }
}
