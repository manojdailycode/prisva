import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';

Future<void> showPrisvaProfileSheet(BuildContext context) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: FractionallySizedBox(
        heightFactor: 0.86,
        child: Container(
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterLg,
            tokens.gutterLg,
            MediaQuery.paddingOf(sheetContext).bottom + tokens.gutterMd,
          ),
          decoration: BoxDecoration(
            color: tokens.surfaceElevated.withValues(
              alpha: tokens.isDark ? 0.96 : 0.98,
            ),
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(tokens.radiusHero),
            ),
            border: Border.all(color: tokens.glassRimTopLeft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: EdgeInsets.only(bottom: tokens.gutterLg),
                  decoration: BoxDecoration(
                    color: tokens.textMuted.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(tokens.radiusPill),
                  ),
                ),
              ),
              Text('Profile & Settings', style: tokens.titleSection),
              SizedBox(height: tokens.gutterMd),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    for (final entry in _profileEntries)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(entry.icon, color: tokens.accentPrimary),
                        title: Text(entry.label, style: tokens.bodyPrimary),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: tokens.textMuted,
                        ),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          context.push(entry.route);
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ProfileAvatarButton extends StatelessWidget {
  const ProfileAvatarButton({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      button: true,
      label: 'Profile and settings',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          showPrisvaProfileSheet(context);
        },
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: tokens.glassFill,
            shape: BoxShape.circle,
            border: Border.all(color: tokens.glassRimTopLeft),
          ),
          alignment: Alignment.center,
          child: Icon(Icons.person_outline_rounded, color: tokens.textPrimary),
        ),
      ),
    );
  }
}

class _ProfileEntry {
  const _ProfileEntry(this.label, this.route, this.icon);

  final String label;
  final String route;
  final IconData icon;
}

const _profileEntries = <_ProfileEntry>[
  _ProfileEntry('Account & Sync', '/account-sync', Icons.cloud_sync_outlined),
  _ProfileEntry(
    'Home & Content',
    '/settings/content-preferences',
    Icons.tune_rounded,
  ),
  _ProfileEntry('Sources', '/sources', Icons.extension_outlined),
  _ProfileEntry(
    'Playback & Subtitles',
    '/settings/player',
    Icons.subtitles_outlined,
  ),
  _ProfileEntry(
    'Appearance & Glass',
    '/settings/appearance',
    Icons.palette_outlined,
  ),
  _ProfileEntry(
    'Metadata & API Keys',
    '/settings/metadata',
    Icons.key_outlined,
  ),
  _ProfileEntry(
    'Privacy & Storage',
    '/settings/privacy',
    Icons.privacy_tip_outlined,
  ),
  _ProfileEntry(
    'About & Updates',
    '/settings/about',
    Icons.info_outline_rounded,
  ),
];
