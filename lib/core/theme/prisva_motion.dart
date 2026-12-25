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
/// Uses [FadeTransition] + [SlideTransition] (no offscreen `Opacity` `saveLayer`).
class PrisvaStaggerEntrance extends StatefulWidget {
  const PrisvaStaggerEntrance({
    super.key,
    required this.index,
    required this.child,
    this.maxAnimatedIndex = 4,
    this.verticalOffset = 8.0,
  });

  final int index;
  final Widget child;
  final int maxAnimatedIndex;
  final double verticalOffset;

  @override
  State<PrisvaStaggerEntrance> createState() => _PrisvaStaggerEntranceState();
}

class _PrisvaStaggerEntranceState extends State<PrisvaStaggerEntrance>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  CurvedAnimation? _curved;
  Animation<Offset>? _slide;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    if (widget.index <= widget.maxAnimatedIndex) {
      final ctrl = AnimationController(
        vsync: this,
        duration: Duration(milliseconds: 170 + widget.index * 24),
      );
      final curved = CurvedAnimation(
        parent: ctrl,
        curve: PrisvaMotion.standardCurve,
      );
      _controller = ctrl;
      _curved = curved;
      _slide = Tween<Offset>(
        begin: Offset(0, widget.verticalOffset / 120),
        end: Offset.zero,
      ).animate(curved);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller == null || _started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller!.value = 1.0;
    } else {
      _controller!.forward();
    }
  }

  @override
  void dispose() {
    _curved?.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = _curved;
    final slide = _slide;
    if (fade == null || slide == null) {
      return widget.child;
    }
    return FadeTransition(
      opacity: fade,
      child: SlideTransition(position: slide, child: widget.child),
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
