part of '../settings_subscreens.dart';

/// Settings screen for Preferred Content Languages and customizable Home rows.
class ContentPreferencesScreen extends ConsumerWidget {
  const ContentPreferencesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final prefs = ref.watch(contentPreferencesProvider);
    final controller = ref.read(contentPreferencesProvider.notifier);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        title: Text(
          'Content & Home Feed',
          style: tokens.titleCard.copyWith(fontSize: 18),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterMd,
          tokens.gutterLg,
          bottomInset + 36,
        ),
        children: [
          _PrefSectionHeader('PREFERRED CONTENT LANGUAGES'),
          Container(
            padding: EdgeInsets.all(tokens.gutterLg),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  prefs.isUniversalMode
                      ? 'Universal Discovery (All Languages)'
                      : 'Prioritizing: ${prefs.formattedLanguagesSummary()}',
                  style: tokens.titleCard,
                ),
                const SizedBox(height: 6),
                Text(
                  'Select one or more languages to prioritize regional movies, series, and anime rows. Leave empty for Universal discovery.',
                  style: tokens.bodyPrimary.copyWith(
                    color: tokens.textSecondary,
                    fontSize: 13,
                  ),
                ),
                SizedBox(height: tokens.gutterMd),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterSm,
                  children: kSupportedContentLanguages.map((lang) {
                    final selected = prefs.preferredLanguages.contains(
                      lang.code,
                    );
                    return ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Material(
                        color: selected
                            ? tokens.accentPrimary.withValues(alpha: 0.16)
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
                          onTap: () => controller.toggleLanguage(lang.code),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (selected) ...[
                                  Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: tokens.accentPrimary,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Flexible(
                                  child: Text(
                                    lang.nativeLabel == lang.name
                                        ? lang.name
                                        : '${lang.nativeLabel} · ${lang.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: tokens.metaLabel.copyWith(
                                      color: selected
                                          ? tokens.accentPrimary
                                          : tokens.textPrimary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                if (!prefs.isUniversalMode) ...[
                  SizedBox(height: tokens.gutterMd),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await controller.skipToUniversal();
                        if (context.mounted) {
                          PrisvaToast.show(
                            context,
                            'Switched to Universal discovery',
                          );
                        }
                      },
                      icon: const Icon(Icons.public_rounded, size: 18),
                      label: const Text('Reset to Universal'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: tokens.gutterLg),
          Container(
            padding: EdgeInsets.all(tokens.gutterMd),
            decoration: BoxDecoration(
              color: tokens.surfaceElevated,
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.tune_rounded,
                  color: tokens.accentSecondary,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'App interface text, Home discovery languages, and in-player Audio/Subtitle defaults are stored separately. Configure player tracks in Player & Subtitles.',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterLg),
          _PrefSectionHeader('HOME DISCOVERY SECTIONS'),
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusCard),
              side: BorderSide(color: tokens.borderHairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (
                  var i = 0;
                  i < kCustomizableHomeSectionLabels.entries.length;
                  i++
                ) ...[
                  Builder(
                    builder: (context) {
                      final entry = kCustomizableHomeSectionLabels.entries
                          .elementAt(i);
                      final enabled = prefs.isSectionEnabled(entry.key);
                      return SwitchListTile.adaptive(
                        value: enabled,
                        activeTrackColor: tokens.accentPrimary,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        title: Text(
                          entry.value,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.titleCard.copyWith(fontSize: 15),
                        ),
                        onChanged: (v) =>
                            controller.setSectionEnabled(entry.key, v),
                      );
                    },
                  ),
                  if (i < kCustomizableHomeSectionLabels.entries.length - 1)
                    Divider(
                      height: 1,
                      indent: 16,
                      color: tokens.borderHairline,
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PrefSectionHeader extends StatelessWidget {
  const _PrefSectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.gutterSm),
      child: Text(
        text,
        style: tokens.badgeMicro.copyWith(
          color: tokens.textMuted,
          letterSpacing: 0.7,
        ),
      ),
    );
  }
}
