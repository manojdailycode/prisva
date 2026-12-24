import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/features/personalization/content_preferences_controller.dart';

class HomeEditResult {
  const HomeEditResult({
    required this.previousDisabledSectionIds,
    required this.previousPreset,
    required this.previousLanguages,
  });

  final List<String> previousDisabledSectionIds;
  final String previousPreset;
  final List<String> previousLanguages;
}

Future<HomeEditResult?> showEditHomeSheet(BuildContext context) {
  return showModalBottomSheet<HomeEditResult>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _EditHomeSheet(),
  );
}

class _EditHomeSheet extends ConsumerStatefulWidget {
  const _EditHomeSheet();

  @override
  ConsumerState<_EditHomeSheet> createState() => _EditHomeSheetState();
}

class _EditHomeSheetState extends ConsumerState<_EditHomeSheet> {
  late final List<String> _previousDisabled;
  late final String _previousPreset;
  late final List<String> _previousLanguages;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(contentPreferencesProvider);
    _previousDisabled = List<String>.from(initial.disabledSectionIds);
    _previousPreset = initial.homePreset;
    _previousLanguages = List<String>.from(initial.preferredLanguages);
  }

  void _done() {
    Navigator.of(context).pop(
      HomeEditResult(
        previousDisabledSectionIds: _previousDisabled,
        previousPreset: _previousPreset,
        previousLanguages: _previousLanguages,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final prefs = ref.watch(contentPreferencesProvider);
    final controller = ref.read(contentPreferencesProvider.notifier);
    return PopScope<HomeEditResult?>(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop && result == null) {
          final controller = ref.read(contentPreferencesProvider.notifier);
          controller.restoreHomeConfiguration(
            disabledSectionIds: _previousDisabled,
            presetId: _previousPreset,
          );
          controller.setPreferredLanguages(
            _previousLanguages,
            markPromptCompleted: false,
          );
        }
      },
      child: SafeArea(
        top: false,
        child: FractionallySizedBox(
          heightFactor: 0.86,
          child: Material(
            color: tokens.surfaceElevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(tokens.radiusHero),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    tokens.gutterLg,
                    tokens.gutterLg,
                    tokens.gutterLg,
                    tokens.gutterSm,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Edit Home', style: tokens.titleSection),
                            Text(
                              'Choose a preset, rows, and languages.',
                              style: tokens.metaLabel.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      tokens.gutterLg,
                      0,
                      tokens.gutterLg,
                      tokens.gutterLg,
                    ),
                    children: [
                      Text('Presets', style: tokens.titleCard),
                      SizedBox(height: tokens.gutterSm),
                      Wrap(
                        spacing: tokens.gutterSm,
                        runSpacing: tokens.gutterSm,
                        children: [
                          for (final preset in kHomePresetLabels.entries)
                            ChoiceChip(
                              label: Text(preset.value),
                              selected: prefs.homePreset == preset.key,
                              onSelected: (_) =>
                                  controller.setHomePreset(preset.key),
                            ),
                          ChoiceChip(
                            label: const Text('Custom'),
                            selected: prefs.homePreset == 'custom',
                            onSelected: null,
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.gutterLg),
                      Text('Home rows', style: tokens.titleCard),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.play_circle_outline_rounded,
                          color: tokens.accentPrimary,
                        ),
                        title: Text(
                          'Continue Watching',
                          style: tokens.bodyPrimary,
                        ),
                        subtitle: Text(
                          'Always shown first when you have progress.',
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                        trailing: const Icon(Icons.lock_outline_rounded),
                      ),
                      for (final entry
                          in kCustomizableHomeSectionLabels.entries)
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text(entry.value, style: tokens.bodyPrimary),
                          value: prefs.isSectionEnabled(entry.key),
                          onChanged: (enabled) =>
                              controller.setSectionEnabled(entry.key, enabled),
                        ),
                      SizedBox(height: tokens.gutterLg),
                      Text('Content languages', style: tokens.titleCard),
                      SizedBox(height: tokens.gutterXs),
                      Text(
                        prefs.isUniversalMode
                            ? 'Universal discovery is on.'
                            : 'Prioritizing ${prefs.formattedLanguagesSummary()}.',
                        style: tokens.metaLabel.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                      SizedBox(height: tokens.gutterSm),
                      Wrap(
                        spacing: tokens.gutterSm,
                        runSpacing: tokens.gutterSm,
                        children: [
                          for (final language in kSupportedContentLanguages)
                            FilterChip(
                              label: Text(language.nativeLabel),
                              selected: prefs.preferredLanguages.contains(
                                language.code,
                              ),
                              onSelected: (_) =>
                                  controller.toggleLanguage(language.code),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    tokens.gutterLg,
                    tokens.gutterSm,
                    tokens.gutterLg,
                    tokens.gutterMd,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _done,
                      child: const Text('Done'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
