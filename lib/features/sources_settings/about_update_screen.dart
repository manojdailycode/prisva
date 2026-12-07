import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:prisva_app/core/config/app_release_config.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/updates/app_update_service.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';

/// Open Source, App Updater, Official Website & License screen (`/settings/about`).
class AboutPrisvaScreen extends ConsumerWidget {
  const AboutPrisvaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final updateState = ref.watch(appUpdateControllerProvider);
    final updateController = ref.read(appUpdateControllerProvider.notifier);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        title: Text('About & Updates', style: tokens.titleSection),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterLg,
          tokens.gutterLg,
          MediaQuery.paddingOf(context).bottom + tokens.gutterXl + 16,
        ),
        children: [
          GlassContainer(
            padding: EdgeInsets.all(tokens.gutterLg),
            borderRadius: BorderRadius.circular(tokens.radiusSheet),
            child: Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: tokens.surfaceElevated,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Image.asset(
                    'assets/icon/icon_foreground.png',
                    fit: BoxFit.contain,
                  ),
                ),
                SizedBox(width: tokens.gutterMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppReleaseConfig.appName,
                        style: tokens.titleSection,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Version ${AppReleaseConfig.appVersion} (Build ${AppReleaseConfig.buildNumber})',
                        style: tokens.metaLabel.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _StatusPill(
                            label: AppReleaseConfig.licenseName,
                            color: tokens.accentPrimary,
                          ),
                          _StatusPill(
                            label: 'Zero Trackers',
                            color: tokens.success,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'APP UPDATES (GITHUB RELEASES)',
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
            child: Padding(
              padding: EdgeInsets.all(tokens.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              updateState.status ==
                                      UpdateCheckStatus.updateAvailable
                                  ? 'Update Available: ${updateState.info?.latestTag ?? ''}'
                                  : (updateState.status ==
                                            UpdateCheckStatus.upToDate
                                        ? 'Up to Date'
                                        : 'Check for App Updates'),
                              style: tokens.titleCard,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              updateState.message ??
                                  'Checks GitHub Releases for newer signed builds.',
                              style: tokens.metaLabel.copyWith(
                                color:
                                    updateState.status ==
                                        UpdateCheckStatus.updateAvailable
                                    ? tokens.success
                                    : tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      GlassPillButton(
                        label: updateState.status == UpdateCheckStatus.checking
                            ? 'Checking…'
                            : 'Check',
                        isPrimary: true,
                        minHeight: 40,
                        horizontalPadding: 16,
                        onTap: () {
                          if (updateState.status !=
                              UpdateCheckStatus.checking) {
                            updateController.checkNow();
                          }
                        },
                      ),
                    ],
                  ),
                  if (updateState.status == UpdateCheckStatus.updateAvailable &&
                      updateState.info != null) ...[
                    SizedBox(height: tokens.gutterMd),
                    if (updateState.info!.releaseNotes.isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(tokens.gutterMd),
                        decoration: BoxDecoration(
                          color: tokens.surfaceLow,
                          borderRadius: BorderRadius.circular(
                            tokens.radiusCard,
                          ),
                          border: Border.all(color: tokens.borderHairline),
                        ),
                        child: Text(
                          updateState.info!.releaseNotes,
                          maxLines: 6,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    SizedBox(height: tokens.gutterMd),
                    SizedBox(
                      width: double.infinity,
                      child: GlassPillButton(
                        label: updateState.info!.apkSizeMb != null
                            ? 'Download APK (${updateState.info!.apkSizeMb!.toStringAsFixed(1)} MB)'
                            : 'Download Latest APK',
                        icon: Icons.download_rounded,
                        isPrimary: true,
                        onTap: () => _openExternal(
                          context,
                          updateState.info!.apkDownloadUrl ??
                              updateState.info!.releasePageUrl,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'OPEN SOURCE & WEBSITE',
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
                _LinkTile(
                  icon: Icons.language_rounded,
                  title: 'Official Website & APK Downloads',
                  subtitle: AppReleaseConfig.websiteUrl,
                  onTap: () =>
                      _openExternal(context, AppReleaseConfig.websiteUrl),
                ),
                Divider(height: 1, indent: 56, color: tokens.borderHairline),
                _LinkTile(
                  icon: Icons.code_rounded,
                  title: 'Source Code (GitHub)',
                  subtitle: AppReleaseConfig.githubRepoUrl,
                  onTap: () =>
                      _openExternal(context, AppReleaseConfig.githubRepoUrl),
                ),
                Divider(height: 1, indent: 56, color: tokens.borderHairline),
                _LinkTile(
                  icon: Icons.new_releases_outlined,
                  title: 'All Releases & Checksums',
                  subtitle: 'Verify SHA-256 & read release notes',
                  onTap: () =>
                      _openExternal(context, AppReleaseConfig.releasesPageUrl),
                ),
                Divider(height: 1, indent: 56, color: tokens.borderHairline),
                _LinkTile(
                  icon: Icons.bug_report_outlined,
                  title: 'Report Bug or Feature Idea',
                  subtitle: 'GitHub Issues',
                  onTap: () =>
                      _openExternal(context, AppReleaseConfig.issuesUrl),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'LICENSE',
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
            child: _LinkTile(
              icon: Icons.gavel_rounded,
              title: 'Open Source License (${AppReleaseConfig.licenseName})',
              subtitle: 'View license terms & freedoms',
              onTap: () => _showLicenseSheet(context),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openExternal(BuildContext context, String rawUrl) async {
    final safeUri = PrisvaSecurityGuard.validateExternalUrl(rawUrl);
    if (safeUri == null) return;
    final launched = await launchUrl(
      safeUri,
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      PrisvaToast.show(
        context,
        'Could not open link cleanly',
        icon: Icons.error_outline_rounded,
        isError: true,
      );
    }
  }

  Future<void> _showLicenseSheet(BuildContext context) {
    final tokens = context.tokens;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: tokens.scrimTop,
      builder: (ctx) => SafeArea(
        top: false,
        child: GlassContainer(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(tokens.radiusHero),
          ),
          fillColor: tokens.surfaceElevated.withValues(
            alpha: tokens.isDark ? 0.94 : 0.97,
          ),
          padding: EdgeInsets.all(tokens.gutterLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'GNU General Public License v3.0',
                style: tokens.titleSection,
              ),
              SizedBox(height: tokens.gutterSm),
              Text(
                'Prisva Cinema is free, open-source software licensed under GNU GPL v3.0.\n\n'
                '• You can run, inspect, modify, and share the source code freely.\n'
                '• Any modified distributions or APKs must also be released under GPL v3.0 with matching source code.\n'
                '• Built cleanly with zero ads, zero telemetry trackers, and BYO metadata/sources.',
                style: tokens.bodyPrimary.copyWith(color: tokens.textSecondary),
              ),
              SizedBox(height: tokens.gutterLg),
              SizedBox(
                width: double.infinity,
                child: GlassPillButton(
                  label: 'Read Full LICENSE on GitHub',
                  icon: Icons.open_in_new_rounded,
                  isPrimary: true,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _openExternal(context, AppReleaseConfig.licenseUrl);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(tokens.radiusPill),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Text(label, style: tokens.badgeMicro.copyWith(color: color)),
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ListTile(
      leading: Icon(icon, size: 20, color: tokens.accentPrimary),
      title: Text(title, style: tokens.titleCard),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: tokens.textSecondary),
      onTap: onTap,
    );
  }
}
