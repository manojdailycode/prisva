import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/bootstrap/prewarm_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';

/// Single Apple HIG Welcome Sheet shown ONLY on first app launch.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  Future<void> _completeOnboarding(
    BuildContext context,
    WidgetRef ref, {
    String target = '/home',
  }) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(kHasSeenOnboardingKey, true);
    ref.read(hasSeenOnboardingProvider.notifier).state = true;
    if (!context.mounted) return;
    context.go(target);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final themeMode = ref.watch(
      themeControllerProvider.select((s) => s.themeMode),
    );

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.gutterXl,
                vertical: tokens.gutterLg,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - tokens.gutterXl,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      children: [
                        SizedBox(height: tokens.gutterLg),
                        GlassContainer(
                          width: 84,
                          height: 84,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusHero,
                          ),
                          padding: const EdgeInsets.all(14),
                          child: Image.asset(
                            'assets/icon/icon_foreground.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                        SizedBox(height: tokens.gutterLg),
                        Text(
                          'Welcome to Prisva',
                          textAlign: TextAlign.center,
                          style: tokens.displayHero,
                        ),
                        SizedBox(height: tokens.gutterXl),
                        const _FeatureRow(
                          icon: Icons.smart_display_outlined,
                          title: 'Universal Player',
                          subtitle: 'Play local .mkv/HEVC files & streams',
                        ),
                        SizedBox(height: tokens.gutterLg),
                        const _FeatureRow(
                          icon: Icons.extension_outlined,
                          title: 'Your Sources, Your Control',
                          subtitle: 'Connect custom JSON, JS & M3U feeds',
                        ),
                        SizedBox(height: tokens.gutterLg),
                        const _FeatureRow(
                          icon: Icons.history_rounded,
                          title: 'Offline & Watch History',
                          subtitle: 'Resume seamlessly across Movies & Anime',
                        ),
                      ],
                    ),
                    SizedBox(height: tokens.gutterXl),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        GlassContainer(
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                          padding: EdgeInsets.all(tokens.gutterXs),
                          child: Row(
                            children: [
                              _ModeOption(
                                label: 'System',
                                selected: themeMode == ThemeMode.system,
                                onTap: () => ref
                                    .read(themeControllerProvider.notifier)
                                    .setThemeMode(ThemeMode.system),
                              ),
                              _ModeOption(
                                label: 'Light',
                                selected: themeMode == ThemeMode.light,
                                onTap: () => ref
                                    .read(themeControllerProvider.notifier)
                                    .setThemeMode(ThemeMode.light),
                              ),
                              _ModeOption(
                                label: 'Dark',
                                selected: themeMode == ThemeMode.dark,
                                onTap: () => ref
                                    .read(themeControllerProvider.notifier)
                                    .setThemeMode(ThemeMode.dark),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: tokens.gutterLg),
                        GlassPillButton(
                          label: 'Continue',
                          isPrimary: true,
                          onTap: () => _completeOnboarding(context, ref),
                        ),
                        SizedBox(height: tokens.gutterSm),
                        TextButton(
                          onPressed: () => _completeOnboarding(
                            context,
                            ref,
                            target: '/signin',
                          ),
                          child: Text(
                            'Already using Prisva Cloud? Sign in ›',
                            textAlign: TextAlign.center,
                            style: tokens.metaLabel,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassContainer(
          width: 44,
          height: 44,
          borderRadius: BorderRadius.circular(tokens.radiusCard),
          child: Icon(icon, size: 22, color: tokens.accentPrimary),
        ),
        SizedBox(width: tokens.gutterLg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: tokens.titleCard),
              const SizedBox(height: 2),
              Text(subtitle, style: tokens.metaLabel),
            ],
          ),
        ),
      ],
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 40),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? tokens.accentPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(tokens.radiusPill),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokens.metaLabel.copyWith(
              fontWeight: FontWeight.w600,
              color: selected ? tokens.onAccent : tokens.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
