part of '../settings_subscreens.dart';

/// `S3`: Universal Appearance, Color & Design Studio — organized with calm
/// progressive disclosure (Quick Studio open upfront + collapsible deep panels).
class AppearanceScreen extends ConsumerStatefulWidget {
  const AppearanceScreen({super.key});

  static String _moodSubtitle(PrisvaMood mood) {
    switch (mood) {
      case PrisvaMood.platinum:
        return 'Apple Neutral Glass';
      case PrisvaMood.bronze:
        return 'Warm Cinema Gold';
      case PrisvaMood.emerald:
        return 'Deep Obsidian Mint';
      case PrisvaMood.crimson:
        return 'Velvet Theater Red';
      case PrisvaMood.cyan:
        return 'Electric Neon Aqua';
      case PrisvaMood.amethyst:
        return 'Deep Velvet Violet';
      case PrisvaMood.coral:
        return 'Warm Sunset Rose';
      case PrisvaMood.cobalt:
        return 'Crisp Cinema Blue';
    }
  }

  @override
  ConsumerState<AppearanceScreen> createState() => _AppearanceScreenState();
}

class _AppearanceScreenState extends ConsumerState<AppearanceScreen> {
  final Set<String> _expanded = {'glass'};
  bool _expandAll = false;

  void _toggleSection(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_expanded.contains(key)) {
        _expanded.remove(key);
        _expandAll = false;
      } else {
        _expanded.add(key);
      }
    });
  }

  void _toggleAll() {
    HapticFeedback.selectionClick();
    setState(() {
      _expandAll = !_expandAll;
      if (_expandAll) {
        _expanded.addAll(const [
          'moods',
          'styles',
          'colors',
          'hero',
          'dock',
          'glass',
        ]);
      } else {
        _expanded
          ..clear()
          ..add('glass');
      }
    });
  }

  bool _isOpen(String key) => _expandAll || _expanded.contains(key);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final themeState = ref.watch(themeControllerProvider);
    final controller = ref.read(themeControllerProvider.notifier);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: const Text('Appearance'),
        actions: [
          TextButton(
            onPressed: _toggleAll,
            child: Text(
              _expandAll ? 'Minimal' : 'Expand All',
              style: tokens.metaLabel.copyWith(
                color: tokens.accentPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterLg,
          tokens.gutterLg,
          MediaQuery.paddingOf(context).bottom + tokens.gutterXl + 16,
        ),
        children: [
          _LiveStudioPreviewCard(tokens: tokens, themeState: themeState),
          SizedBox(height: tokens.gutterXl),

          // 1. One-Tap Studio Presets
          Row(
            children: [
              const Expanded(
                child: _StudioSectionLabel('ONE-TAP STUDIO PRESETS'),
              ),
              TextButton.icon(
                onPressed: () async {
                  await controller.applyStudioPreset('signature');
                  if (context.mounted) {
                    PrisvaToast.show(context, 'Reset to Prisva Signature');
                  }
                },
                icon: const Icon(Icons.restart_alt_rounded, size: 16),
                label: const Text('Reset'),
              ),
            ],
          ),
          SizedBox(height: tokens.gutterXs),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final preset in const [
                  ('signature', 'Prisva Signature', Icons.auto_awesome_rounded),
                  (
                    'dribbble_cinema',
                    'Dribbble Cinema',
                    Icons.movie_filter_rounded,
                  ),
                  ('oled_minimal', 'OLED Minimal', Icons.dark_mode_rounded),
                  ('apple_editorial', 'Editorial', Icons.view_carousel_rounded),
                ]) ...[
                  GlassPillButton(
                    label: preset.$2,
                    icon: preset.$3,
                    minHeight: 40,
                    horizontalPadding: 14,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      controller.applyStudioPreset(preset.$1);
                    },
                  ),
                  SizedBox(width: tokens.gutterSm),
                ],
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),

          // 2. Display Mode & OLED True Black
          const _StudioSectionLabel('DISPLAY MODE'),
          SizedBox(height: tokens.gutterSm),
          GlassContainer(
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            padding: const EdgeInsets.all(4),
            child: Row(
              children: ThemeMode.values.map((mode) {
                final active = themeState.themeMode == mode;
                final label =
                    mode.name[0].toUpperCase() + mode.name.substring(1);
                return Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      controller.setThemeMode(mode);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      constraints: const BoxConstraints(minHeight: 40),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active
                            ? tokens.accentPrimary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                      ),
                      child: Text(
                        label,
                        style: tokens.metaLabel.copyWith(
                          fontWeight: FontWeight.w600,
                          color: active
                              ? tokens.onAccent
                              : tokens.textSecondary,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          SizedBox(height: tokens.gutterSm),
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              side: BorderSide(color: tokens.borderHairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: SwitchListTile.adaptive(
              title: Text('OLED Pure Black (#000000)', style: tokens.titleCard),
              subtitle: Text(
                'True pitch-black dark canvas for AMOLED battery & contrast',
                style: tokens.metaLabel,
              ),
              value: themeState.oledTrueBlack,
              onChanged: controller.setOledTrueBlack,
            ),
          ),
          SizedBox(height: tokens.gutterXl),

          // 3. Collapsible Studio Modules (calm progressive disclosure)
          _StudioAccordionCard(
            title: 'Liquid Glass & 3D Motion',
            summary:
                'Blur ${(themeState.glassBlurSigma ?? tokens.glassBlurSigma).round()}px · ${((themeState.glassOpacity ?? tokens.glassOpacity) * 100).round()}% · ${themeState.enable3dEffects ? '3D On' : '3D Off'}',
            icon: Icons.blur_on_rounded,
            expanded: _isOpen('glass'),
            onToggle: () => _toggleSection('glass'),
            child: Material(
              color: tokens.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(tokens.radiusSheet),
                side: BorderSide(color: tokens.borderHairline),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterMd,
                      tokens.gutterLg,
                      0,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Glass Blur Intensity',
                            style: tokens.titleCard,
                          ),
                        ),
                        Text(
                          '${(themeState.glassBlurSigma ?? tokens.glassBlurSigma).round()}px',
                          style: tokens.metaLabel.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Slider(
                    value: (themeState.glassBlurSigma ?? tokens.glassBlurSigma)
                        .clamp(0.0, 24.0),
                    min: 0,
                    max: 24,
                    divisions: 12,
                    onChanged: controller.setGlassBlurSigma,
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      tokens.gutterXs,
                      tokens.gutterLg,
                      0,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Glass Surface Opacity',
                            style: tokens.titleCard,
                          ),
                        ),
                        Text(
                          '${((themeState.glassOpacity ?? tokens.glassOpacity) * 100).round()}%',
                          style: tokens.metaLabel.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Slider(
                    value: (themeState.glassOpacity ?? tokens.glassOpacity)
                        .clamp(0.08, 0.85),
                    min: 0.08,
                    max: 0.85,
                    divisions: 15,
                    onChanged: controller.setGlassOpacity,
                  ),
                  Divider(height: 1, indent: 16, color: tokens.borderHairline),
                  SwitchListTile.adaptive(
                    title: Text('Ambient Poster Glow', style: tokens.titleCard),
                    subtitle: Text(
                      'Soft radial cinema tint behind Hero artwork',
                      style: tokens.metaLabel,
                    ),
                    value: themeState.ambientGlow,
                    onChanged: controller.setAmbientGlow,
                  ),
                  Divider(height: 1, indent: 16, color: tokens.borderHairline),
                  SwitchListTile.adaptive(
                    title: Text(
                      'Dynamic Poster Color Bleed',
                      style: tokens.titleCard,
                    ),
                    subtitle: Text(
                      'Adapt hero glow from active movie/anime artwork',
                      style: tokens.metaLabel,
                    ),
                    value: themeState.usePosterAmbientColor,
                    onChanged: controller.setUsePosterAmbientColor,
                  ),
                  Divider(height: 1, indent: 16, color: tokens.borderHairline),
                  SwitchListTile.adaptive(
                    title: Text(
                      '3D Carousel & Card Tilt',
                      style: tokens.titleCard,
                    ),
                    subtitle: Text(
                      'Perspective depth on framed hero & spotlight cards',
                      style: tokens.metaLabel,
                    ),
                    value: themeState.enable3dEffects,
                    onChanged: controller.setEnable3dEffects,
                  ),
                  Divider(height: 1, indent: 16, color: tokens.borderHairline),
                  SwitchListTile.adaptive(
                    title: Text(
                      'Shared-Element Poster Transitions',
                      style: tokens.titleCard,
                    ),
                    subtitle: Text(
                      'Smooth Hero morph from cards into Detail screen',
                      style: tokens.metaLabel,
                    ),
                    value: themeState.enableHeroTransitions,
                    onChanged: controller.setEnableHeroTransitions,
                  ),
                  Divider(height: 1, indent: 16, color: tokens.borderHairline),
                  SwitchListTile.adaptive(
                    title: Text('Reduce Transparency', style: tokens.titleCard),
                    subtitle: Text(
                      'High-contrast solid glass chrome',
                      style: tokens.metaLabel,
                    ),
                    value: themeState.reduceTransparency,
                    onChanged: controller.setReduceTransparency,
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: tokens.gutterMd),

          _StudioAccordionCard(
            title: 'Design Style Presets',
            summary:
                '${themeState.designStyle.label} · ${themeState.designStyle.subtitle}',
            icon: Icons.style_outlined,
            expanded: _isOpen('styles'),
            onToggle: () => _toggleSection('styles'),
            child: SizedBox(
              height: 92,
              child: ListView.separated(
                primary: false,
                scrollDirection: Axis.horizontal,
                itemCount: PrisvaDesignStyle.values.length,
                separatorBuilder: (_, _) => SizedBox(width: tokens.gutterSm),
                itemBuilder: (context, index) {
                  final style = PrisvaDesignStyle.values[index];
                  final active = themeState.designStyle == style;
                  return SizedBox(
                    width: 158,
                    child: Material(
                      color: active
                          ? tokens.accentPrimary.withValues(alpha: 0.14)
                          : tokens.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(tokens.radiusCard),
                        side: BorderSide(
                          color: active
                              ? tokens.accentPrimary
                              : tokens.borderHairline,
                          width: active ? 1.5 : 1.0,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          controller.setDesignStyle(style);
                        },
                        child: Padding(
                          padding: EdgeInsets.all(tokens.gutterMd),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                style.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.titleCard.copyWith(
                                  color: active
                                      ? tokens.accentPrimary
                                      : tokens.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                style.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.badgeMicro.copyWith(
                                  color: tokens.textSecondary,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SizedBox(height: tokens.gutterMd),

          _StudioAccordionCard(
            title: 'Curated Cinema Moods',
            summary: themeState.useCustomColor
                ? 'Custom Theme Active'
                : '${themeState.mood.label} · ${AppearanceScreen._moodSubtitle(themeState.mood)}',
            icon: Icons.palette_outlined,
            expanded: _isOpen('moods'),
            onToggle: () => _toggleSection('moods'),
            child: GridView.count(
              primary: false,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              crossAxisSpacing: tokens.gutterMd,
              mainAxisSpacing: tokens.gutterMd,
              childAspectRatio: 2.15,
              children: PrisvaMood.values.map((mood) {
                final active =
                    !themeState.useCustomColor && themeState.mood == mood;
                final swatch = tokens.isDark
                    ? mood.darkSwatch
                    : mood.lightSwatch;
                return Material(
                  color: active
                      ? tokens.accentPrimary.withValues(alpha: 0.14)
                      : tokens.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    side: BorderSide(
                      color: active
                          ? tokens.accentPrimary
                          : tokens.borderHairline,
                      width: active ? 1.5 : 1.0,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      controller.setMood(mood);
                    },
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.gutterMd,
                        vertical: tokens.gutterSm,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: swatch,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                                width: 1.5,
                              ),
                            ),
                            child: active
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: PrisvaTokens.bestOnColor(swatch),
                                  )
                                : null,
                          ),
                          SizedBox(width: tokens.gutterSm),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  mood.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.metaLabel.copyWith(
                                    color: tokens.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  AppearanceScreen._moodSubtitle(mood),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.badgeMicro.copyWith(
                                    color: tokens.textSecondary,
                                    fontSize: 10.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          SizedBox(height: tokens.gutterMd),

          _StudioAccordionCard(
            title: 'Universal Color Studio',
            summary: themeState.useCustomColor
                ? 'Custom Wheel · ${themeState.savedThemes.length} saved'
                : 'Pick any wheel, accent & surface color',
            icon: Icons.color_lens_outlined,
            expanded: _isOpen('colors'),
            onToggle: () => _toggleSection('colors'),
            child: _UniversalColorStudioSection(
              tokens: tokens,
              themeState: themeState,
              controller: controller,
            ),
          ),
          SizedBox(height: tokens.gutterMd),

          _StudioAccordionCard(
            title: 'Hero Banner & Card Layout',
            summary:
                '${themeState.heroStyle.label} · ${themeState.cardSizePreset.label} Cards',
            icon: Icons.aspect_ratio_rounded,
            expanded: _isOpen('hero'),
            onToggle: () => _toggleSection('hero'),
            child: _HomeHeroAndCardStudioSection(
              tokens: tokens,
              themeState: themeState,
              controller: controller,
            ),
          ),
          SizedBox(height: tokens.gutterMd),

          _StudioAccordionCard(
            title: 'Bottom Dock Customizer',
            summary:
                '${themeState.bottomNavStyle.label} · Search: ${themeState.navSearchPlacement.label}',
            icon: Icons.dock_rounded,
            expanded: _isOpen('dock'),
            onToggle: () => _toggleSection('dock'),
            child: _BottomNavStudioSection(
              tokens: tokens,
              themeState: themeState,
              controller: controller,
            ),
          ),
        ],
      ),
    );
  }
}

class _StudioAccordionCard extends StatelessWidget {
  const _StudioAccordionCard({
    required this.title,
    required this.summary,
    required this.icon,
    required this.expanded,
    required this.onToggle,
    required this.child,
  });

  final String title;
  final String summary;
  final IconData icon;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: tokens.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusSheet),
            side: BorderSide(
              color: expanded
                  ? tokens.accentPrimary.withValues(alpha: 0.48)
                  : tokens.borderHairline,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onToggle,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.gutterMd,
                vertical: tokens.gutterMd,
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: tokens.accentPrimary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 18, color: tokens.accentPrimary),
                  ),
                  SizedBox(width: tokens.gutterMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: tokens.titleCard),
                        Text(
                          summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0.0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.expand_more_rounded,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: expanded
              ? Padding(
                  padding: EdgeInsets.only(top: tokens.gutterSm),
                  child: child,
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
