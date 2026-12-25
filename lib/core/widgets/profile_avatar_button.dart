import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

Future<void> showPrisvaProfileSheet(BuildContext context) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (sheetContext) => Consumer(
      builder: (ctx, ref, _) {
        final t = ctx.tokens;
        final account = ref.watch(accountSessionProvider);
        final themeState = ref.watch(themeControllerProvider);
        final themeCtrl = ref.read(themeControllerProvider.notifier);
        final sources = ref.watch(sourcesControllerProvider);
        final activeSources = sources.where((s) => s.isEnabled).length;

        void openRoute(String route) {
          Navigator.of(sheetContext).pop();
          context.push(route);
        }

        return SafeArea(
          top: false,
          child: FractionallySizedBox(
            heightFactor: 0.88,
            child: Material(
              color: t.surfaceElevated.withValues(
                alpha: t.isDark ? 0.96 : 0.98,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(t.radiusHero),
                ),
                side: BorderSide(color: t.glassRimTopLeft),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  t.gutterLg,
                  t.gutterMd,
                  t.gutterLg,
                  MediaQuery.paddingOf(sheetContext).bottom + t.gutterMd,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: EdgeInsets.only(bottom: t.gutterMd),
                        decoration: BoxDecoration(
                          color: t.textMuted.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(t.radiusPill),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Profile & Quick Studio',
                            style: t.titleSection,
                          ),
                        ),
                        GlassCircleButton(
                          size: 36,
                          icon: CupertinoIcons.xmark,
                          semanticLabel: 'Close profile menu',
                          onTap: () => Navigator.of(sheetContext).pop(),
                        ),
                      ],
                    ),
                    SizedBox(height: t.gutterMd),
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          // 1. Account Identity Card
                          GlassContainer(
                            borderRadius: BorderRadius.circular(t.radiusSheet),
                            padding: EdgeInsets.all(t.gutterMd),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(t.radiusCard),
                              onTap: () => openRoute(
                                account.isSignedIn
                                    ? '/account-sync'
                                    : '/signin',
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 22,
                                    backgroundColor: account.isSignedIn
                                        ? t.accentPrimary
                                        : t.surface,
                                    child: account.isSignedIn
                                        ? Text(
                                            account.displayName[0]
                                                .toUpperCase(),
                                            style: t.titleCard.copyWith(
                                              color: t.onAccent,
                                            ),
                                          )
                                        : Icon(
                                            CupertinoIcons.person,
                                            color: t.textPrimary,
                                          ),
                                  ),
                                  SizedBox(width: t.gutterMd),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          account.isSignedIn
                                              ? account.displayName
                                              : 'Sign in & Cloud Sync',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: t.titleCard,
                                        ),
                                        Text(
                                          account.isSignedIn
                                              ? '${account.email} · ${account.lastSyncedLabel}'
                                              : 'Sync watch history, lists & custom sources',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: t.metaLabel.copyWith(
                                            color: account.isSignedIn
                                                ? t.success
                                                : t.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    CupertinoIcons.chevron_forward,
                                    size: 16,
                                    color: t.textMuted,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: t.gutterMd),

                          // 2. Quick Look & Liquid Glass Bar
                          GlassContainer(
                            borderRadius: BorderRadius.circular(t.radiusSheet),
                            padding: EdgeInsets.all(t.gutterMd),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      CupertinoIcons.sparkles,
                                      size: 15,
                                      color: t.accentPrimary,
                                    ),
                                    SizedBox(width: t.gutterXs),
                                    Expanded(
                                      child: Text(
                                        'Instant Look & Glass',
                                        style: t.titleCard,
                                      ),
                                    ),
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () =>
                                          openRoute('/settings/appearance'),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 4,
                                        ),
                                        child: Text(
                                          'Studio ›',
                                          style: t.metaLabel.copyWith(
                                            color: t.accentPrimary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                SizedBox(height: t.gutterSm),
                                Row(
                                  children: [
                                    for (final m in const [
                                      (
                                        ThemeMode.system,
                                        'Auto',
                                        CupertinoIcons.device_phone_portrait,
                                      ),
                                      (
                                        ThemeMode.light,
                                        'Light',
                                        CupertinoIcons.sun_max_fill,
                                      ),
                                      (
                                        ThemeMode.dark,
                                        'Dark',
                                        CupertinoIcons.moon_fill,
                                      ),
                                    ])
                                      Expanded(
                                        child: Padding(
                                          padding: EdgeInsets.only(
                                            right: m.$1 == ThemeMode.dark
                                                ? 0
                                                : t.gutterXs,
                                          ),
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              themeCtrl.setThemeMode(m.$1);
                                            },
                                            child: AnimatedContainer(
                                              duration:
                                                  PrisvaMotion.resolveDuration(
                                                    ctx,
                                                    PrisvaMotion.stateShift,
                                                  ),
                                              constraints: const BoxConstraints(
                                                minHeight: 44,
                                              ),
                                              decoration: BoxDecoration(
                                                color:
                                                    themeState.themeMode == m.$1
                                                    ? t.accentPrimary
                                                    : t.surface,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      t.radiusPill,
                                                    ),
                                                border: Border.all(
                                                  color:
                                                      themeState.themeMode ==
                                                          m.$1
                                                      ? t.accentPrimary
                                                      : t.borderHairline,
                                                ),
                                              ),
                                              child: MediaQuery(
                                                data: MediaQuery.of(ctx).copyWith(
                                                  textScaler:
                                                      PrisvaLayout.clampedChromeTextScaler(
                                                        ctx,
                                                      ),
                                                ),
                                                child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 6,
                                                        ),
                                                    child: Row(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          m.$3,
                                                          size: 13,
                                                          color:
                                                              themeState
                                                                      .themeMode ==
                                                                  m.$1
                                                              ? t.onAccent
                                                              : t.textSecondary,
                                                        ),
                                                        const SizedBox(
                                                          width: 4,
                                                        ),
                                                        Text(
                                                          m.$2,
                                                          maxLines: 1,
                                                          softWrap: false,
                                                          style: t.badgeMicro.copyWith(
                                                            color:
                                                                themeState
                                                                        .themeMode ==
                                                                    m.$1
                                                                ? t.onAccent
                                                                : t.textPrimary,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                SizedBox(height: t.gutterSm),
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      for (final p in const [
                                        ('signature', 'Liquid Glass'),
                                        ('dribbble_cinema', 'Cinema'),
                                        ('oled_minimal', 'OLED Pure'),
                                        ('apple_editorial', 'Editorial'),
                                      ])
                                        Padding(
                                          padding: EdgeInsets.only(
                                            right: t.gutterXs,
                                          ),
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              themeCtrl.applyStudioPreset(p.$1);
                                            },
                                            child: Container(
                                              constraints: const BoxConstraints(
                                                minHeight: 32,
                                              ),
                                              padding: EdgeInsets.symmetric(
                                                horizontal: t.gutterMd,
                                                vertical: 5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: t.surface,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      t.radiusPill,
                                                    ),
                                                border: Border.all(
                                                  color: t.borderHairline,
                                                ),
                                              ),
                                              alignment: Alignment.center,
                                              child: Text(
                                                p.$2,
                                                style: t.badgeMicro.copyWith(
                                                  color: t.textPrimary,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: t.gutterLg),

                          // 3. Grouped Menu Sections
                          _ProfileSectionGroup(
                            title: 'CUSTOMIZATION & CONTENT',
                            children: [
                              _ProfileMenuRow(
                                icon: CupertinoIcons.paintbrush,
                                tint: t.accentPrimary,
                                title: 'Appearance & Glass Studio',
                                subtitle:
                                    '${themeState.designStyle.label} · ${themeState.useCustomColor ? 'Custom Color' : themeState.mood.label}',
                                onTap: () => openRoute('/settings/appearance'),
                              ),
                              Divider(
                                height: 1,
                                indent: 56,
                                color: t.borderHairline,
                              ),
                              _ProfileMenuRow(
                                icon: CupertinoIcons.slider_horizontal_3,
                                tint: t.accentSecondary,
                                title: 'Home & Content',
                                subtitle: 'Languages, sections & discovery',
                                onTap: () =>
                                    openRoute('/settings/content-preferences'),
                              ),
                              Divider(
                                height: 1,
                                indent: 56,
                                color: t.borderHairline,
                              ),
                              _ProfileMenuRow(
                                icon: CupertinoIcons.captions_bubble,
                                tint: t.accentPrimary,
                                title: 'Playback & Subtitles',
                                subtitle: 'Player gestures, tracks & aspect',
                                onTap: () => openRoute('/settings/player'),
                              ),
                            ],
                          ),
                          SizedBox(height: t.gutterMd),
                          _ProfileSectionGroup(
                            title: 'SOURCES & SYSTEM',
                            children: [
                              _ProfileMenuRow(
                                icon: CupertinoIcons.cube_box,
                                tint: t.success,
                                title: 'Sources',
                                subtitle: activeSources > 0
                                    ? '$activeSources enabled'
                                    : 'Add JSON, Worker, or M3U8 endpoint',
                                onTap: () => openRoute('/sources'),
                              ),
                              Divider(
                                height: 1,
                                indent: 56,
                                color: t.borderHairline,
                              ),
                              _ProfileMenuRow(
                                icon: CupertinoIcons.lock_circle,
                                tint: t.warning,
                                title: 'Metadata & API Keys',
                                subtitle: 'TMDB · AniList · Proxy rules',
                                onTap: () => openRoute('/settings/metadata'),
                              ),
                              Divider(
                                height: 1,
                                indent: 56,
                                color: t.borderHairline,
                              ),
                              _ProfileMenuRow(
                                icon: CupertinoIcons.shield,
                                tint: t.accentPrimary,
                                title: 'Privacy & Diagnostics',
                                subtitle: 'Permissions, backup & runtime logs',
                                onTap: () => openRoute('/settings/privacy'),
                              ),
                              Divider(
                                height: 1,
                                indent: 56,
                                color: t.borderHairline,
                              ),
                              _ProfileMenuRow(
                                icon: CupertinoIcons.info_circle,
                                tint: t.textSecondary,
                                title: 'About & Updates',
                                subtitle: 'License, GitHub & release info',
                                onTap: () => openRoute('/settings/about'),
                              ),
                            ],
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
      },
    ),
  );
}

class _ProfileSectionGroup extends StatelessWidget {
  const _ProfileSectionGroup({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: 4, bottom: tokens.gutterXs),
          child: Text(
            title,
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
        ),
        Material(
          color: tokens.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusSheet),
            side: BorderSide(color: tokens.borderHairline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _ProfileMenuRow extends StatelessWidget {
  const _ProfileMenuRow({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ListTile(
      leading: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, size: 17, color: tint),
      ),
      title: Text(title, style: tokens.titleCard),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
      ),
      trailing: Icon(
        CupertinoIcons.chevron_forward,
        size: 16,
        color: tokens.textMuted,
      ),
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
    );
  }
}

class ProfileAvatarButton extends StatelessWidget {
  const ProfileAvatarButton({
    super.key,
    this.size = 44,
    this.onDarkMedia = false,
    this.crystalClear = true,
  });

  final double size;
  final bool onDarkMedia;
  final bool crystalClear;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return GlassCircleButton(
      size: size,
      icon: CupertinoIcons.person,
      semanticLabel: 'Profile and settings',
      crystalClear: crystalClear,
      onDarkMedia: onDarkMedia,
      iconColor: onDarkMedia && !crystalClear
          ? tokens.heroTextPrimary
          : tokens.textPrimary,
      onTap: () => showPrisvaProfileSheet(context),
    );
  }
}
