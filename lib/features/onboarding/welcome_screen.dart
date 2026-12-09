import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/bootstrap/prewarm_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/features/personalization/content_preferences_controller.dart';

/// Single Apple HIG Welcome Sheet shown ONLY on first app launch.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final Set<String> _selectedCodes = <String>{};
  Set<String> _suggestedCodes = const <String>{};
  bool _initializedLocale = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initializedLocale) return;
    _initializedLocale = true;
    final saved = ref.read(contentPreferencesProvider).preferredLanguages;
    final suggested = ContentPreferencesController.suggestLanguagesFromLocale(
      Localizations.maybeLocaleOf(context),
    );
    _suggestedCodes = suggested.toSet();
    if (saved.isNotEmpty) {
      _selectedCodes.addAll(saved);
    } else {
      _selectedCodes.addAll(suggested);
    }
  }

  Future<void> _completeOnboarding({
    String target = '/home',
    bool skipLanguages = false,
  }) async {
    final contentController = ref.read(contentPreferencesProvider.notifier);
    if (skipLanguages || _selectedCodes.isEmpty) {
      await contentController.skipToUniversal();
    } else {
      final ordered = kSupportedContentLanguages
          .map((l) => l.code)
          .where(_selectedCodes.contains)
          .toList();
      await contentController.setPreferredLanguages(
        ordered,
        markPromptCompleted: true,
      );
    }
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(kHasSeenOnboardingKey, true);
    ref.read(hasSeenOnboardingProvider.notifier).state = true;
    if (!mounted) return;
    context.go(target);
  }

  void _toggleCode(String code) {
    setState(() {
      if (_selectedCodes.contains(code)) {
        _selectedCodes.remove(code);
      } else {
        _selectedCodes.add(code);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final themeMode = ref.watch(
      themeControllerProvider.select((s) => s.themeMode),
    );
    final selectedSummary = _selectedCodes.isEmpty
        ? 'Universal discovery (all languages)'
        : '${_selectedCodes.length} language${_selectedCodes.length == 1 ? '' : 's'} selected · Skip for Universal';

    final orderedLangs = [
      ...kSupportedContentLanguages.where(
        (l) => _suggestedCodes.contains(l.code),
      ),
      ...kSupportedContentLanguages.where(
        (l) => !_suggestedCodes.contains(l.code),
      ),
    ];

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: constraints.maxWidth < 360
                    ? tokens.gutterLg
                    : tokens.gutterXl,
                vertical: tokens.gutterMd,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - tokens.gutterLg,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      children: [
                        GlassContainer(
                          width: 60,
                          height: 60,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusHero,
                          ),
                          padding: const EdgeInsets.all(10),
                          child: Image.asset(
                            'assets/icon/icon_foreground.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                        SizedBox(height: tokens.gutterSm),
                        Text(
                          'Welcome to Prisva',
                          textAlign: TextAlign.center,
                          style: tokens.displayHero,
                        ),
                        SizedBox(height: tokens.gutterMd),
                        const _FeatureRow(
                          icon: Icons.smart_display_outlined,
                          title: 'Universal Player',
                          subtitle: 'Play local .mkv/HEVC files & streams',
                        ),
                        SizedBox(height: tokens.gutterSm),
                        const _FeatureRow(
                          icon: Icons.extension_outlined,
                          title: 'Your Sources, Your Control',
                          subtitle: 'Connect custom JSON, JS & M3U feeds',
                        ),
                        SizedBox(height: tokens.gutterSm),
                        const _FeatureRow(
                          icon: Icons.history_rounded,
                          title: 'Offline & Watch History',
                          subtitle: 'Resume seamlessly across Movies & Anime',
                        ),
                        SizedBox(height: tokens.gutterMd),
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.all(tokens.gutterMd),
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusCard,
                            ),
                            border: Border.all(color: tokens.borderHairline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Choose your preferred content languages',
                                style: tokens.titleCard,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                selectedSummary,
                                style: tokens.metaLabel.copyWith(
                                  color: tokens.textSecondary,
                                ),
                              ),
                              SizedBox(height: tokens.gutterSm),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: orderedLangs.map((lang) {
                                    final selected = _selectedCodes.contains(
                                      lang.code,
                                    );
                                    final suggested = _suggestedCodes.contains(
                                      lang.code,
                                    );
                                    return Padding(
                                      padding: EdgeInsets.only(
                                        right: tokens.gutterSm,
                                      ),
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          minHeight: 48,
                                        ),
                                        child: Material(
                                          color: selected
                                              ? tokens.accentPrimary.withValues(
                                                  alpha: 0.16,
                                                )
                                              : tokens.surfaceElevated,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              tokens.radiusPill,
                                            ),
                                            side: BorderSide(
                                              color: selected
                                                  ? tokens.accentPrimary
                                                  : tokens.borderHairline,
                                            ),
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: InkWell(
                                            onTap: () => _toggleCode(lang.code),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 10,
                                                  ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  if (selected) ...[
                                                    Icon(
                                                      Icons.check_rounded,
                                                      size: 16,
                                                      color:
                                                          tokens.accentPrimary,
                                                    ),
                                                    const SizedBox(width: 4),
                                                  ],
                                                  Text(
                                                    lang.nativeLabel ==
                                                            lang.name
                                                        ? lang.name
                                                        : '${lang.nativeLabel} · ${lang.name}',
                                                    maxLines: 1,
                                                    softWrap: false,
                                                    style: tokens.metaLabel
                                                        .copyWith(
                                                          color: selected
                                                              ? tokens
                                                                    .accentPrimary
                                                              : tokens
                                                                    .textPrimary,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                  ),
                                                  if (suggested) ...[
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 6,
                                                            vertical: 2,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: tokens
                                                            .accentSecondary
                                                            .withValues(
                                                              alpha: 0.16,
                                                            ),
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              tokens.radiusPill,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        'Recommended',
                                                        style: tokens.badgeMicro
                                                            .copyWith(
                                                              color: tokens
                                                                  .accentSecondary,
                                                              fontSize: 9,
                                                            ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: tokens.gutterMd),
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
                        SizedBox(height: tokens.gutterMd),
                        GlassPillButton(
                          label: 'Continue',
                          isPrimary: true,
                          onTap: () => _completeOnboarding(),
                        ),
                        SizedBox(height: tokens.gutterSm),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: TextButton(
                                onPressed: () =>
                                    _completeOnboarding(skipLanguages: true),
                                child: Text(
                                  'Skip · Universal',
                                  style: tokens.metaLabel.copyWith(
                                    color: tokens.accentPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            Text('·', style: tokens.metaLabel),
                            Flexible(
                              child: TextButton(
                                onPressed: () =>
                                    _completeOnboarding(target: '/signin'),
                                child: Text(
                                  'Sign in ›',
                                  style: tokens.metaLabel,
                                ),
                              ),
                            ),
                          ],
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
