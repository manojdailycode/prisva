import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/bootstrap/prewarm_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';

/// Animated cold-boot Splash Screen matching Android native LaunchTheme.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
    _scale = Tween<double>(
      begin: 0.90,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _opacity = Tween<double>(
      begin: 0.35,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

    _controller.forward();
    _bootstrapAndRoute();
  }

  Future<void> _bootstrapAndRoute() async {
    final result = await ref.read(prewarmStateProvider.future);
    if (!mounted || _navigated) return;
    _navigated = true;

    ref.read(hasSeenOnboardingProvider.notifier).state =
        result.hasSeenOnboarding;
    context.go(result.hasSeenOnboarding ? '/home' : '/welcome');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: Center(
          child: FadeTransition(
            opacity: _opacity,
            child: ScaleTransition(
              scale: _scale,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 96,
                    height: 96,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(tokens.radiusHero),
                      border: Border.all(color: tokens.glassRimTopLeft),
                    ),
                    child: Image.asset(
                      'assets/icon/icon_foreground.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                  SizedBox(height: tokens.gutterLg),
                  Text('Prisva', style: tokens.displayHero),
                  SizedBox(height: tokens.gutterXs),
                  Text('Universal Media Cinema', style: tokens.metaLabel),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
