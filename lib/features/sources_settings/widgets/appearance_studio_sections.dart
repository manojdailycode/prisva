part of '../settings_subscreens.dart';

class _StudioSectionLabel extends StatelessWidget {
  const _StudioSectionLabel(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Text(
      title,
      style: tokens.badgeMicro.copyWith(
        color: tokens.textSecondary,
        letterSpacing: 0.7,
      ),
    );
  }
}

class _LiveStudioPreviewCard extends StatelessWidget {
  const _LiveStudioPreviewCard({
    required this.tokens,
    required this.themeState,
  });

  final PrisvaTokens tokens;
  final PrisvaThemeState themeState;

  @override
  Widget build(BuildContext context) {
    final badgeLabel = themeState.designStyle == PrisvaDesignStyle.liquidGlass
        ? 'IPHONE LIQUID GLASS'
        : themeState.designStyle.label.toUpperCase();
    final activeTitle = themeState.useCustomColor
        ? 'Custom Palette'
        : themeState.mood.label;

    return Container(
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
        border: Border.all(
          color: tokens.hasAccentBorderGlow
              ? tokens.accentPrimary.withValues(alpha: 0.65)
              : tokens.borderHairline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Container(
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
                    badgeLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.badgeMicro.copyWith(
                      color: tokens.accentPrimary,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '${themeState.themeMode.name.toUpperCase()} · ${themeState.bottomNavStyle.label.toUpperCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: tokens.badgeMicro.copyWith(
                    color: tokens.textSecondary,
                  ),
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
                    Text(activeTitle, style: tokens.titleSection),
                    const SizedBox(height: 2),
                    Text(
                      '${themeState.designStyle.label} · ${themeState.cardSizePreset.label} Cards',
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
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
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
                      borderRadius: BorderRadius.circular(tokens.radiusPill),
                    ),
                    child: Text(
                      'Home',
                      maxLines: 1,
                      softWrap: false,
                      style: tokens.badgeMicro.copyWith(color: tokens.onAccent),
                    ),
                  ),
                  for (final label in const ['Discover', 'Library'])
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        style: tokens.badgeMicro.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UniversalColorStudioSection extends StatelessWidget {
  const _UniversalColorStudioSection({
    required this.tokens,
    required this.themeState,
    required this.controller,
  });

  final PrisvaTokens tokens;
  final PrisvaThemeState themeState;
  final ThemeController controller;

  Future<void> _pickColorForSlot(
    BuildContext context, {
    required String slotTitle,
    required Color initialColor,
    required ValueChanged<Color> onSelected,
  }) async {
    var chosen = initialColor;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tokens.surfaceElevated,
        title: Text('Pick $slotTitle', style: tokens.titleSection),
        content: SingleChildScrollView(
          child: ColorPicker(
            color: chosen,
            onColorChanged: (c) => chosen = c,
            pickersEnabled: const <ColorPickerType, bool>{
              ColorPickerType.wheel: true,
              ColorPickerType.primary: true,
              ColorPickerType.accent: true,
              ColorPickerType.bw: true,
            },
            enableShadesSelection: true,
            showColorCode: true,
            colorCodeHasColor: true,
            width: 34,
            height: 34,
            borderRadius: 17,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      onSelected(chosen);
    }
  }

  Future<void> _saveThemeDialog(BuildContext context) async {
    final saved = await showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (_) => _TextInputPromptDialog(
        title: 'Save Theme Preset',
        confirmLabel: 'Save',
        initialValue: 'My Custom Theme',
        labelText: 'Theme Name',
        autofocus: true,
      ),
    );
    if (saved != null && saved.trim().isNotEmpty && context.mounted) {
      await controller.saveCurrentThemeAs(saved);
      if (context.mounted) {
        PrisvaToast.show(context, 'Saved "$saved"');
      }
    }
  }

  Future<void> _importThemeDialog(BuildContext context) async {
    final raw = await showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (_) => const _TextInputPromptDialog(
        title: 'Import Theme JSON',
        confirmLabel: 'Import',
        hintText: '{"name":"Neon","accentArgb":...}',
        maxLines: 4,
      ),
    );
    if (raw != null && raw.trim().isNotEmpty && context.mounted) {
      final ok = await controller.importThemeJson(raw);
      if (context.mounted) {
        PrisvaToast.show(
          context,
          ok ? 'Imported custom theme' : 'Invalid theme JSON',
          isError: !ok,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final contrastOk =
        PrisvaTokens.contrastRatio(tokens.onAccent, tokens.accentPrimary) >=
        4.5;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: _StudioSectionLabel('UNIVERSAL CUSTOM COLOR STUDIO'),
            ),
            if (themeState.useCustomColor)
              TextButton(
                onPressed: controller.clearCustomColors,
                child: const Text('Reset'),
              ),
          ],
        ),
        SizedBox(height: tokens.gutterSm),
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
                Text(
                  'Pick any color (Wheel, RGB, Hex) for every UI slot — WCAG contrast auto-balanced.',
                  style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
                ),
                SizedBox(height: tokens.gutterMd),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterSm,
                  children: [
                    _ColorSlotChip(
                      label: 'Primary Accent',
                      color:
                          themeState.customAccentColor ?? tokens.accentPrimary,
                      onTap: () => _pickColorForSlot(
                        context,
                        slotTitle: 'Primary Accent',
                        initialColor:
                            themeState.customAccentColor ??
                            tokens.accentPrimary,
                        onSelected: (c) =>
                            controller.setCustomColors(accent: c),
                      ),
                    ),
                    _ColorSlotChip(
                      label: 'Secondary',
                      color:
                          themeState.customSecondaryColor ??
                          tokens.accentSecondary,
                      onTap: () => _pickColorForSlot(
                        context,
                        slotTitle: 'Secondary Accent',
                        initialColor:
                            themeState.customSecondaryColor ??
                            tokens.accentSecondary,
                        onSelected: (c) =>
                            controller.setCustomColors(secondary: c),
                      ),
                    ),
                    _ColorSlotChip(
                      label: 'Canvas',
                      color: themeState.customCanvasColor ?? tokens.canvas,
                      onTap: () => _pickColorForSlot(
                        context,
                        slotTitle: 'Canvas Background',
                        initialColor:
                            themeState.customCanvasColor ?? tokens.canvas,
                        onSelected: (c) =>
                            controller.setCustomColors(canvas: c),
                      ),
                    ),
                    _ColorSlotChip(
                      label: 'Card Surface',
                      color: themeState.customSurfaceColor ?? tokens.surface,
                      onTap: () => _pickColorForSlot(
                        context,
                        slotTitle: 'Card Surface',
                        initialColor:
                            themeState.customSurfaceColor ?? tokens.surface,
                        onSelected: (c) =>
                            controller.setCustomColors(surface: c),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.gutterMd),
                Row(
                  children: [
                    Icon(
                      contrastOk
                          ? Icons.verified_outlined
                          : Icons.warning_amber_rounded,
                      size: 16,
                      color: contrastOk ? tokens.success : tokens.warning,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        contrastOk
                            ? 'CTA Contrast >= 4.5:1 (WCAG AA Verified)'
                            : 'Low contrast detected — auto-adjusted onAccent',
                        style: tokens.badgeMicro.copyWith(
                          color: contrastOk ? tokens.success : tokens.warning,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.gutterMd),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterSm,
                  children: [
                    GlassPillButton(
                      label: 'Save Theme',
                      icon: Icons.bookmark_add_outlined,
                      minHeight: 38,
                      horizontalPadding: 12,
                      onTap: () => _saveThemeDialog(context),
                    ),
                    GlassPillButton(
                      label: 'Export JSON',
                      icon: Icons.copy_rounded,
                      minHeight: 38,
                      horizontalPadding: 12,
                      onTap: () async {
                        final raw = controller.exportCurrentThemeJson();
                        await Clipboard.setData(ClipboardData(text: raw));
                        if (context.mounted) {
                          PrisvaToast.show(context, 'Theme JSON copied');
                        }
                      },
                    ),
                    GlassPillButton(
                      label: 'Import',
                      icon: Icons.download_rounded,
                      minHeight: 38,
                      horizontalPadding: 12,
                      onTap: () => _importThemeDialog(context),
                    ),
                  ],
                ),
                if (themeState.savedThemes.isNotEmpty) ...[
                  SizedBox(height: tokens.gutterMd),
                  Divider(height: 1, color: tokens.borderHairline),
                  SizedBox(height: tokens.gutterSm),
                  Text('Saved Themes', style: tokens.metaLabel),
                  SizedBox(height: tokens.gutterXs),
                  Wrap(
                    spacing: tokens.gutterSm,
                    runSpacing: tokens.gutterSm,
                    children: themeState.savedThemes.map((saved) {
                      final dot = saved.accentArgb != null
                          ? Color(saved.accentArgb!)
                          : tokens.accentPrimary;
                      return InputChip(
                        avatar: CircleAvatar(backgroundColor: dot),
                        label: Text(saved.name),
                        onPressed: () => controller.applySavedTheme(saved),
                        onDeleted: () => controller.deleteSavedTheme(saved.id),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TextInputPromptDialog extends StatefulWidget {
  const _TextInputPromptDialog({
    required this.title,
    required this.confirmLabel,
    this.initialValue = '',
    this.labelText,
    this.hintText,
    this.maxLines = 1,
    this.autofocus = false,
  });

  final String title;
  final String confirmLabel;
  final String initialValue;
  final String? labelText;
  final String? hintText;
  final int maxLines;
  final bool autofocus;

  @override
  State<_TextInputPromptDialog> createState() => _TextInputPromptDialogState();
}

class _TextInputPromptDialogState extends State<_TextInputPromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return AlertDialog(
      backgroundColor: tokens.surfaceElevated,
      title: Text(widget.title, style: tokens.titleSection),
      content: TextField(
        controller: _controller,
        autofocus: widget.autofocus,
        maxLines: widget.maxLines,
        decoration: InputDecoration(
          labelText: widget.labelText,
          hintText: widget.hintText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _ColorSlotChip extends StatelessWidget {
  const _ColorSlotChip({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return InkWell(
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: tokens.surfaceLow,
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          border: Border.all(color: tokens.borderHairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white54),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.metaLabel.copyWith(color: tokens.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeHeroAndCardStudioSection extends StatelessWidget {
  const _HomeHeroAndCardStudioSection({
    required this.tokens,
    required this.themeState,
    required this.controller,
  });

  final PrisvaTokens tokens;
  final PrisvaThemeState themeState;
  final ThemeController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _StudioSectionLabel('HOME HERO & CARD SIZES'),
        SizedBox(height: tokens.gutterSm),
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
                Text(
                  'Movies / Series / Anime Placement',
                  style: tokens.titleCard,
                ),
                SizedBox(height: tokens.gutterXs),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterXs,
                  children: PrisvaCategoryBarPosition.values.map((pos) {
                    return ChoiceChip(
                      label: Text(pos.label),
                      selected: themeState.categoryBarPosition == pos,
                      onSelected: (_) => controller.setCategoryBarPosition(pos),
                    );
                  }).toList(),
                ),
                SizedBox(height: tokens.gutterMd),
                Text('Hero Banner Style', style: tokens.titleCard),
                SizedBox(height: tokens.gutterXs),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterXs,
                  children: PrisvaHeroStyle.values.map((style) {
                    return ChoiceChip(
                      label: Text(style.label),
                      selected: themeState.heroStyle == style,
                      onSelected: (_) => controller.setHeroStyle(style),
                    );
                  }).toList(),
                ),
                SizedBox(height: tokens.gutterMd),
                Text('Hero Banner Height', style: tokens.titleCard),
                SizedBox(height: tokens.gutterXs),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterXs,
                  children: PrisvaHeroHeightMode.values.map((mode) {
                    return ChoiceChip(
                      label: Text(mode.label),
                      selected: themeState.heroHeightMode == mode,
                      onSelected: (_) => controller.setHeroHeightMode(mode),
                    );
                  }).toList(),
                ),
                SizedBox(height: tokens.gutterMd),
                Text('Hero Inline Trailer Preview', style: tokens.titleCard),
                SizedBox(height: tokens.gutterXs),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterXs,
                  children: PrisvaHeroPreviewMode.values.map((mode) {
                    return ChoiceChip(
                      label: Text(mode.label),
                      selected: themeState.heroPreviewMode == mode,
                      onSelected: (_) => controller.setHeroPreviewMode(mode),
                    );
                  }).toList(),
                ),
                SizedBox(height: tokens.gutterMd),
                Text('Card Size Density', style: tokens.titleCard),
                SizedBox(height: tokens.gutterXs),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterXs,
                  children: PrisvaCardSizePreset.values.map((size) {
                    return ChoiceChip(
                      label: Text(size.label),
                      selected: themeState.cardSizePreset == size,
                      onSelected: (_) => controller.setCardSizePreset(size),
                    );
                  }).toList(),
                ),
                SizedBox(height: tokens.gutterMd),
                Text('Card Corner Roundness', style: tokens.titleCard),
                SizedBox(height: tokens.gutterXs),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterXs,
                  children: PrisvaCardRadiusPreset.values.map((r) {
                    return ChoiceChip(
                      label: Text(r.label),
                      selected: themeState.cardRadiusPreset == r,
                      onSelected: (_) => controller.setCardRadiusPreset(r),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BottomNavStudioSection extends StatelessWidget {
  const _BottomNavStudioSection({
    required this.tokens,
    required this.themeState,
    required this.controller,
  });

  final PrisvaTokens tokens;
  final PrisvaThemeState themeState;
  final ThemeController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _StudioSectionLabel('BOTTOM NAVIGATION CUSTOMIZER'),
        SizedBox(height: tokens.gutterSm),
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
                Text('Navigation Bar Style', style: tokens.titleCard),
                SizedBox(height: tokens.gutterXs),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterXs,
                  children: PrisvaBottomNavStyle.values.map((style) {
                    return ChoiceChip(
                      label: Text(style.label),
                      selected: themeState.bottomNavStyle == style,
                      onSelected: (_) => controller.setBottomNavStyle(style),
                    );
                  }).toList(),
                ),
                SizedBox(height: tokens.gutterMd),
                Text('Search Button Placement', style: tokens.titleCard),
                SizedBox(height: tokens.gutterXs),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterXs,
                  children: PrisvaNavSearchPlacement.values.map((p) {
                    return ChoiceChip(
                      label: Text(p.label),
                      selected: themeState.navSearchPlacement == p,
                      onSelected: (_) => controller.setNavSearchPlacement(p),
                    );
                  }).toList(),
                ),
                SizedBox(height: tokens.gutterMd),
                Text('Tab Labels & Scroll Behavior', style: tokens.titleCard),
                SizedBox(height: tokens.gutterXs),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterXs,
                  children: [
                    ...PrisvaNavLabelMode.values.map((m) {
                      return ChoiceChip(
                        label: Text('Labels: ${m.label}'),
                        selected: themeState.navLabelMode == m,
                        onSelected: (_) => controller.setNavLabelMode(m),
                      );
                    }),
                    ...PrisvaNavScrollBehavior.values.map((b) {
                      return ChoiceChip(
                        label: Text('Scroll: ${b.label}'),
                        selected: themeState.navScrollBehavior == b,
                        onSelected: (_) => controller.setNavScrollBehavior(b),
                      );
                    }),
                  ],
                ),
                SizedBox(height: tokens.gutterMd),
                Text('Visible Tabs & Order', style: tokens.titleCard),
                SizedBox(height: tokens.gutterXs),
                Wrap(
                  spacing: tokens.gutterSm,
                  runSpacing: tokens.gutterXs,
                  children: themeState.navTabOrder.map((tabId) {
                    final label = switch (tabId) {
                      'home' => 'Home (Pinned)',
                      'discover' => 'Discover',
                      'library' => 'Library',
                      'offline' => 'Downloads',
                      _ => tabId,
                    };
                    final visible =
                        tabId == 'home' ||
                        !themeState.hiddenNavTabs.contains(tabId);
                    final idx = themeState.navTabOrder.indexOf(tabId);
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FilterChip(
                          label: Text(label),
                          selected: visible,
                          onSelected: tabId == 'home'
                              ? null
                              : (_) => controller.toggleNavTabVisibility(tabId),
                        ),
                        if (idx > 0)
                          IconButton(
                            icon: const Icon(
                              Icons.chevron_left_rounded,
                              size: 18,
                            ),
                            tooltip: 'Move $label left',
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              final next = List<String>.from(
                                themeState.navTabOrder,
                              );
                              final moved = next.removeAt(idx);
                              next.insert(idx - 1, moved);
                              controller.setNavTabOrder(next);
                            },
                          ),
                      ],
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
