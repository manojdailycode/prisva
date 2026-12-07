part of '../settings_subscreens.dart';

class PlayerSubtitlesSettingsScreen extends ConsumerWidget {
  const PlayerSubtitlesSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final prefs = ref.watch(playerPreferencesProvider);
    final controller = ref.read(playerPreferencesProvider.notifier);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        title: Text('Player & Subtitles', style: tokens.titleSection),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterLg,
          tokens.gutterLg,
          MediaQuery.paddingOf(context).bottom + tokens.gutterXl + 16,
        ),
        children: [
          Text('Video Engine (libmpv)', style: tokens.titleSection),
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
                  title: Text(
                    'Hardware Decoding (MediaCodec)',
                    style: tokens.titleCard,
                  ),
                  value: prefs.hardwareDecoding,
                  onChanged: controller.setHardwareDecoding,
                ),
                Divider(height: 1, color: tokens.borderHairline),
                ListTile(
                  title: Text(
                    'Double-Tap Skip Interval',
                    style: tokens.titleCard,
                  ),
                  trailing: PopupMenuButton<int>(
                    color: tokens.surfaceElevated,
                    onSelected: controller.setSkipSeconds,
                    itemBuilder: (_) => const [5, 10, 15, 30]
                        .map(
                          (sec) => PopupMenuItem(
                            value: sec,
                            child: Text('$sec sec'),
                          ),
                        )
                        .toList(),
                    child: Text(
                      '${prefs.skipSeconds} sec ›',
                      style: tokens.metaLabel.copyWith(
                        color: tokens.accentPrimary,
                      ),
                    ),
                  ),
                ),
                Divider(height: 1, color: tokens.borderHairline),
                SwitchListTile.adaptive(
                  title: Text(
                    'Auto-Skip Intro & Outro',
                    style: tokens.titleCard,
                  ),
                  value: prefs.autoSkipIntro,
                  onChanged: controller.setAutoSkipIntro,
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text('Subtitle Styling Preview', style: tokens.titleSection),
          SizedBox(height: tokens.gutterSm),
          Container(
            height: 120,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: MediaItem.defaultArtworkColors),
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              border: Border.all(color: tokens.borderHairline),
            ),
            alignment: Alignment.bottomCenter,
            padding: EdgeInsets.all(tokens.gutterMd),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.gutterMd,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: prefs.subtitleBgOpacity),
                borderRadius: BorderRadius.circular(tokens.radiusSm),
              ),
              child: Text(
                'The prism refracts light.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: prefs.subtitleFontSize,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  shadows: prefs.subtitleOutline
                      ? const [Shadow(blurRadius: 3, color: Colors.black)]
                      : null,
                ),
              ),
            ),
          ),
          SizedBox(height: tokens.gutterMd),
          Text(
            'Font Size (${prefs.subtitleFontSize.round()}pt)',
            style: tokens.metaLabel,
          ),
          Slider(
            min: 14,
            max: 26,
            divisions: 6,
            value: prefs.subtitleFontSize,
            onChanged: controller.setSubtitleFontSize,
          ),
          Text(
            'Background Opacity (${(prefs.subtitleBgOpacity * 100).round()}%)',
            style: tokens.metaLabel,
          ),
          Slider(
            min: 0,
            max: 0.9,
            divisions: 9,
            value: prefs.subtitleBgOpacity,
            onChanged: controller.setSubtitleBgOpacity,
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text('Text Outline', style: tokens.titleCard),
            value: prefs.subtitleOutline,
            onChanged: controller.setSubtitleOutline,
          ),
        ],
      ),
    );
  }
}

/// `S5`: Metadata & Encrypted API Keys Vault (+ Optional HTTPS TMDB Reverse Proxy).
