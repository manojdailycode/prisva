import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';

/// Floating iOS 26 Liquid Glass 4-Tab Capsule + Detached Search Pill.
class FloatingGlassNavBar extends StatelessWidget {
  const FloatingGlassNavBar({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onSearchTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onSearchTap;

  static const _tabs = [
    (label: 'Home', icon: Icons.home_rounded, outline: Icons.home_outlined),
    (
      label: 'Library',
      icon: Icons.video_library_rounded,
      outline: Icons.video_library_outlined,
    ),
    (
      label: 'Offline',
      icon: Icons.download_for_offline_rounded,
      outline: Icons.download_for_offline_outlined,
    ),
    (
      label: 'Sources',
      icon: Icons.extension_rounded,
      outline: Icons.extension_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.gutterLg,
        tokens.gutterSm,
        tokens.gutterLg,
        bottomInset + tokens.gutterMd,
      ),
      child: MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: PrisvaLayout.clampedChromeTextScaler(context)),
        child: Row(
          children: [
            Expanded(
              child: GlassContainer(
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                padding: EdgeInsets.all(tokens.gutterXs),
                child: Row(
                  children: List.generate(_tabs.length, (index) {
                    final tab = _tabs[index];
                    final selected = currentIndex == index;
                    return Expanded(
                      child: Semantics(
                        identifier: 'nav_tab_${tab.label.toLowerCase()}',
                        selected: selected,
                        button: true,
                        label: tab.label,
                        excludeSemantics: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onTabSelected(index);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            constraints: const BoxConstraints(minHeight: 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? tokens.accentPrimary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(
                                tokens.radiusPill,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  selected ? tab.icon : tab.outline,
                                  size: 20,
                                  color: selected
                                      ? tokens.onAccent
                                      : tokens.textSecondary,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tab.label,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.badgeMicro.copyWith(
                                    fontSize: 11,
                                    color: selected
                                        ? tokens.onAccent
                                        : tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
            SizedBox(width: tokens.gutterMd),
            GlassCircleButton(
              size: 54,
              icon: Icons.search_rounded,
              semanticLabel: 'Universal search',
              onTap: onSearchTap,
            ),
          ],
        ),
      ),
    );
  }
}
