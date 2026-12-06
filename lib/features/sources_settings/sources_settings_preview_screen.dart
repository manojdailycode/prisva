import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';

/// Temporary Step-1 views for Library, Offline, Search & Notifications,
/// plus live dynamic Theme/Mood/FeatureFlag testing inside Sources & Settings.
class SimpleStageScreen extends StatelessWidget {
  const SimpleStageScreen({
    super.key,
    required this.title,
    required this.subtitle,
    this.showBackButton = false,
  });

  final String title;
  final String subtitle;
  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        leading: showBackButton
            ? IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded),
                onPressed: () => context.pop(),
              )
            : null,
        title: Text(title, style: tokens.titleSection),
      ),
      body: Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterLg,
          tokens.gutterLg,
          bottomInset + 108,
        ),
        child: Center(
          child: GlassContainer(
            padding: EdgeInsets.all(tokens.gutterXl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.layers_outlined,
                  size: 36,
                  color: tokens.accentPrimary,
                ),
                SizedBox(height: tokens.gutterMd),
                Text(
                  title,
                  style: tokens.titleSection,
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: tokens.gutterSm),
                Text(
                  subtitle,
                  style: tokens.metaLabel,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Interactive Sources & Settings hub allowing live Theme, Mood & Flag verification in Step 1.
class SourcesSettingsPreviewScreen extends ConsumerWidget {
  const SourcesSettingsPreviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final themeState = ref.watch(themeControllerProvider);
    final flags = ref.watch(featureFlagsProvider);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterLg,
            tokens.gutterLg,
            bottomInset + 108,
          ),
          children: [
            Text('Sources & Settings', style: tokens.displayHero),
            SizedBox(height: tokens.gutterLg),
            // Guest Account Card (Before Login)
            Container(
              padding: EdgeInsets.all(tokens.gutterLg),
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(tokens.radiusSheet),
                border: Border.all(color: tokens.borderHairline),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: tokens.surfaceLow,
                    child: Icon(
                      Icons.person_outline_rounded,
                      color: tokens.textPrimary,
                    ),
                  ),
                  SizedBox(width: tokens.gutterMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Sign in to Prisva', style: tokens.titleCard),
                        Text(
                          'Sync library, history & sources across devices',
                          style: tokens.metaLabel,
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: tokens.textMuted),
                ],
              ),
            ),
            SizedBox(height: tokens.gutterXl),
            Text('Appearance & Color Mood', style: tokens.titleSection),
            SizedBox(height: tokens.gutterMd),
            Material(
              color: tokens.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(tokens.radiusSheet),
                side: BorderSide(color: tokens.borderHairline),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: EdgeInsets.all(tokens.gutterLg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Theme Mode', style: tokens.titleCard),
                    SizedBox(height: tokens.gutterSm),
                    Row(
                      children: ThemeMode.values.map((mode) {
                        final active = themeState.themeMode == mode;
                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.gutterXs / 2,
                            ),
                            child: ChoiceChip(
                              label: Text(
                                mode.name[0].toUpperCase() +
                                    mode.name.substring(1),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              selected: active,
                              selectedColor: tokens.accentPrimary,
                              labelStyle: tokens.metaLabel.copyWith(
                                color: active
                                    ? tokens.onAccent
                                    : tokens.textPrimary,
                              ),
                              onSelected: (_) => ref
                                  .read(themeControllerProvider.notifier)
                                  .setThemeMode(mode),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    SizedBox(height: tokens.gutterLg),
                    Text('Signature Mood (Zero Blue)', style: tokens.titleCard),
                    SizedBox(height: tokens.gutterSm),
                    Wrap(
                      spacing: tokens.gutterSm,
                      runSpacing: tokens.gutterSm,
                      children: PrisvaMood.values.map((mood) {
                        final selected = themeState.mood == mood;
                        final swatch = tokens.isDark
                            ? mood.darkSwatch
                            : mood.lightSwatch;
                        return ChoiceChip(
                          avatar: CircleAvatar(
                            backgroundColor: swatch,
                            radius: 8,
                          ),
                          label: Text(mood.label),
                          selected: selected,
                          selectedColor: tokens.accentPrimary,
                          labelStyle: tokens.metaLabel.copyWith(
                            color: selected
                                ? tokens.onAccent
                                : tokens.textPrimary,
                          ),
                          onSelected: (_) => ref
                              .read(themeControllerProvider.notifier)
                              .setMood(mood),
                        );
                      }).toList(),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Ambient Poster Glow',
                        style: tokens.titleCard,
                      ),
                      value: themeState.ambientGlow,
                      onChanged: (v) => ref
                          .read(themeControllerProvider.notifier)
                          .setAmbientGlow(v),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Reduce Transparency',
                        style: tokens.titleCard,
                      ),
                      value: themeState.reduceTransparency,
                      onChanged: (v) => ref
                          .read(themeControllerProvider.notifier)
                          .setReduceTransparency(v),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: tokens.gutterXl),
            Text('Dynamic Feature Flags', style: tokens.titleSection),
            SizedBox(height: tokens.gutterMd),
            Material(
              color: tokens.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(tokens.radiusSheet),
                side: BorderSide(color: tokens.borderHairline),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.gutterLg,
                  vertical: tokens.gutterSm,
                ),
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Incognito Mode', style: tokens.titleCard),
                      subtitle: Text(
                        'Pause watch history & tracker syncing',
                        style: tokens.metaLabel,
                      ),
                      value: flags.incognitoMode,
                      onChanged: (v) => ref
                          .read(featureFlagsProvider.notifier)
                          .toggleIncognito(v),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Auto-Delete Watched Downloads',
                        style: tokens.titleCard,
                      ),
                      value: flags.autoDeleteWatched,
                      onChanged: (v) => ref
                          .read(featureFlagsProvider.notifier)
                          .toggleAutoDeleteWatched(v),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Auto-Skip Anime Filler',
                        style: tokens.titleCard,
                      ),
                      value: flags.autoSkipFiller,
                      onChanged: (v) => ref
                          .read(featureFlagsProvider.notifier)
                          .toggleAutoSkipFiller(v),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
