import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';

/// Displays an Apple HIG / Liquid Glass pre-permission half-sheet explaining
/// why Prisva needs [scope] right when the user triggers a feature.
Future<bool> showPermissionRationaleSheet(
  BuildContext context, {
  required PrisvaPermissionScope scope,
  bool isFirstTime = true,
}) async {
  final tokens = context.tokens;
  final result = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (ctx) => _PermissionSheetBody(
      scope: scope,
      isSettingsFallback: false,
      isFirstTime: isFirstTime,
    ),
  );
  return result ?? false;
}

/// Displays an iPhone-style Liquid Glass sheet when [scope] was permanently
/// denied in system settings, offering a 1-tap jump to Settings.
Future<void> showPermissionSettingsSheet(
  BuildContext context, {
  required PrisvaPermissionScope scope,
  required Future<bool> Function() onOpenSettings,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (ctx) => _PermissionSheetBody(
      scope: scope,
      isSettingsFallback: true,
      isFirstTime: false,
      onOpenSettings: onOpenSettings,
    ),
  );
}

class _PermissionSheetBody extends ConsumerWidget {
  const _PermissionSheetBody({
    required this.scope,
    required this.isSettingsFallback,
    required this.isFirstTime,
    this.onOpenSettings,
  });

  final PrisvaPermissionScope scope;
  final bool isSettingsFallback;
  final bool isFirstTime;
  final Future<bool> Function()? onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final isMedia = scope == PrisvaPermissionScope.mediaStorage;

    final icon = isMedia
        ? Icons.folder_open_rounded
        : Icons.notifications_active_rounded;
    final title = isSettingsFallback
        ? 'Allow ${scope.title} in Settings'
        : (isMedia ? 'Access Your Device Videos' : 'Stay Updated on Releases');
    final body = isSettingsFallback
        ? 'System access for ${scope.title.toLowerCase()} is currently turned off. Enable it in Settings so Prisva can ${isMedia ? 'open your local videos and subtitles' : 'deliver release-day and download alerts'}.'
        : (isMedia
              ? 'Prisva only reads the local movies, anime episodes, or subtitle files you choose — zero background scanning or uploads.'
              : 'Get notified the moment an upcoming movie releases, a new anime episode drops, or an offline download finishes.');

    final bullets = isMedia
        ? const [
            (
              icon: Icons.lock_outline_rounded,
              text: '100% on-device — files never leave your phone',
            ),
            (
              icon: Icons.subtitles_outlined,
              text: 'Supports .MKV, .MP4, HEVC, AV1 & external .SRT/.ASS',
            ),
          ]
        : const [
            (
              icon: Icons.schedule_rounded,
              text: 'Only alerts for titles & downloads you choose',
            ),
            (
              icon: Icons.notifications_off_outlined,
              text: 'Zero spam — change anytime in Sources & Settings',
            ),
          ];

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: GlassContainer(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(tokens.radiusHero),
          ),
          fillColor: tokens.surfaceElevated.withValues(
            alpha: tokens.isDark ? 0.94 : 0.97,
          ),
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterMd,
            tokens.gutterLg,
            bottomInset + tokens.gutterXl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 44,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: tokens.textMuted.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: GlassCircleButton(
                        size: 36,
                        icon: Icons.close_rounded,
                        semanticLabel: 'Dismiss permission prompt',
                        onTap: () => Navigator.of(context).pop(false),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: tokens.gutterXs),
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          tokens.accentPrimary.withValues(alpha: 0.22),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                  GlassContainer(
                    width: 62,
                    height: 62,
                    borderRadius: BorderRadius.circular(tokens.radiusSheet),
                    child: Icon(icon, size: 28, color: tokens.accentPrimary),
                  ),
                ],
              ),
              SizedBox(height: tokens.gutterMd),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Text(
                  isSettingsFallback
                      ? 'SYSTEM SETTINGS'
                      : (isFirstTime
                            ? 'FIRST-TIME PERMISSION'
                            : 'PERMISSION REQUIRED'),
                  style: tokens.badgeMicro.copyWith(
                    color: tokens.accentPrimary,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              SizedBox(height: tokens.gutterSm),
              Text(
                title,
                textAlign: TextAlign.center,
                style: tokens.titleSection,
              ),
              SizedBox(height: tokens.gutterSm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 330),
                child: Text(
                  body,
                  textAlign: TextAlign.center,
                  style: tokens.bodyPrimary.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ),
              SizedBox(height: tokens.gutterLg),
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(tokens.gutterMd),
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(tokens.radiusCard),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < bullets.length; i++) ...[
                      Row(
                        children: [
                          Icon(
                            bullets[i].icon,
                            size: 18,
                            color: tokens.accentPrimary,
                          ),
                          SizedBox(width: tokens.gutterMd),
                          Expanded(
                            child: Text(
                              bullets[i].text,
                              style: tokens.metaLabel.copyWith(
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (i < bullets.length - 1) ...[
                        SizedBox(height: tokens.gutterSm),
                        Divider(height: 1, color: tokens.borderHairline),
                        SizedBox(height: tokens.gutterSm),
                      ],
                    ],
                  ],
                ),
              ),
              SizedBox(height: tokens.gutterXl),
              SizedBox(
                width: double.infinity,
                child: GlassPillButton(
                  label: isSettingsFallback
                      ? 'Open System Settings'
                      : (isMedia
                            ? 'Allow Video Access'
                            : 'Allow Notifications'),
                  icon: isSettingsFallback
                      ? Icons.settings_outlined
                      : Icons.check_circle_outline_rounded,
                  isPrimary: true,
                  onTap: () async {
                    if (isSettingsFallback) {
                      await onOpenSettings?.call();
                      if (context.mounted) Navigator.of(context).pop(false);
                    } else {
                      Navigator.of(context).pop(true);
                    }
                  },
                ),
              ),
              SizedBox(height: tokens.gutterXs),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.gutterMd,
                    vertical: tokens.gutterSm,
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  isSettingsFallback ? 'Maybe Later' : 'Not Now',
                  style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
