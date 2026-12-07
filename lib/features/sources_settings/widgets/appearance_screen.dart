part of '../settings_subscreens.dart';

/// `S3`: iPhone Display & Apple TV+ Liquid Glass Theme Studio.
class AppearanceScreen extends ConsumerWidget {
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
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final themeState = ref.watch(themeControllerProvider);
    final controller = ref.read(themeControllerProvider.notifier);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(title: const Text('Appearance')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterLg,
          tokens.gutterLg,
          MediaQuery.paddingOf(context).bottom + tokens.gutterXl + 16,
        ),
        children: [
          // Live iPhone Streaming Preview Card
          Container(
            padding: EdgeInsets.all(tokens.gutterLg),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tokens.accentPrimary.withValues(alpha: 0.24),
                  tokens.surfaceElevated,
                  tokens.surface,
                ],
              ),
              borderRadius: BorderRadius.circular(tokens.radiusHero),
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.glassFill,
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                        border: Border.all(color: tokens.borderHairline),
                      ),
                      child: Text(
                        'IPHONE LIQUID GLASS',
                        style: tokens.badgeMicro.copyWith(
                          color: tokens.accentPrimary,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      themeState.themeMode.name.toUpperCase(),
                      style: tokens.badgeMicro.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.gutterMd),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            themeState.mood.label,
                            style: tokens.titleSection,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _moodSubtitle(themeState.mood),
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GlassPillButton(
                      label: 'Play',
                      icon: Icons.play_arrow_rounded,
                      isPrimary: true,
                      minHeight: 40,
                      horizontalPadding: 16,
                      onTap: () {},
                    ),
                  ],
                ),
                SizedBox(height: tokens.gutterMd),
                GlassContainer(
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.accentPrimary,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                        ),
                        child: Text(
                          'Home',
                          style: tokens.badgeMicro.copyWith(
                            color: tokens.onAccent,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'Library',
                          style: tokens.badgeMicro.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Text(
                          'Offline',
                          style: tokens.badgeMicro.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'DISPLAY MODE',
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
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
          SizedBox(height: tokens.gutterXl),
          Text(
            'IPHONE CINEMA MOODS',
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
          SizedBox(height: tokens.gutterSm),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            crossAxisSpacing: tokens.gutterMd,
            mainAxisSpacing: tokens.gutterMd,
            childAspectRatio: 2.15,
            children: PrisvaMood.values.map((mood) {
              final active = themeState.mood == mood;
              final swatch = tokens.isDark ? mood.darkSwatch : mood.lightSwatch;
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
                                  color:
                                      mood == PrisvaMood.platinum &&
                                          tokens.isDark
                                      ? Colors.black
                                      : Colors.white,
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
                                _moodSubtitle(mood),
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
          SizedBox(height: tokens.gutterXl),
          Text(
            'LIQUID GLASS EFFECTS',
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
          SizedBox(height: tokens.gutterSm),
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              side: BorderSide(color: tokens.borderHairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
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
        ],
      ),
    );
  }
}

/// `S4`: Player & Subtitles Preferences screen with live preview box.
