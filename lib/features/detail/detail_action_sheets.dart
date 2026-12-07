import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/offline/offline_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

/// Library status picker + personal score selector sheet.
Future<void> showLibraryStatusSheet(
  BuildContext context, {
  required MediaItem item,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (ctx) => _LibraryStatusSheet(item: item),
  );
}

class _LibraryStatusSheet extends ConsumerWidget {
  const _LibraryStatusSheet({required this.item});

  final MediaItem item;

  static const _options = [
    (
      status: LibraryStatus.watching,
      label: 'Watching',
      icon: Icons.play_circle_outline_rounded,
    ),
    (
      status: LibraryStatus.planning,
      label: 'Planning to Watch',
      icon: Icons.bookmark_outline_rounded,
    ),
    (
      status: LibraryStatus.completed,
      label: 'Completed',
      icon: Icons.check_circle_outline_rounded,
    ),
    (
      status: LibraryStatus.onHold,
      label: 'On Hold',
      icon: Icons.pause_circle_outline_rounded,
    ),
    (
      status: LibraryStatus.dropped,
      label: 'Dropped',
      icon: Icons.cancel_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final entry = ref.watch(
      libraryControllerProvider.select((s) => s.findByMediaId(item.id)),
    );
    final bottomInset = MediaQuery.paddingOf(context).bottom;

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
            bottomInset + tokens.gutterLg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: EdgeInsets.only(bottom: tokens.gutterMd),
                  decoration: BoxDecoration(
                    color: tokens.textMuted.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(tokens.radiusPill),
                  ),
                ),
              ),
              Text(item.title, style: tokens.titleSection),
              Text(
                'Save tracking state to Library',
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
              SizedBox(height: tokens.gutterMd),
              ..._options.map((opt) {
                final selected = entry?.status == opt.status;
                return Padding(
                  padding: EdgeInsets.only(bottom: tokens.gutterXs),
                  child: Material(
                    color: selected
                        ? tokens.accentPrimary.withValues(alpha: 0.14)
                        : tokens.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tokens.radiusCard),
                      side: BorderSide(
                        color: selected
                            ? tokens.accentPrimary
                            : tokens.borderHairline,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      leading: Icon(
                        opt.icon,
                        color: selected
                            ? tokens.accentPrimary
                            : tokens.textPrimary,
                      ),
                      title: Text(opt.label, style: tokens.titleCard),
                      trailing: selected
                          ? Icon(
                              Icons.check_rounded,
                              color: tokens.accentPrimary,
                            )
                          : null,
                      onTap: () {
                        ref
                            .read(libraryControllerProvider.notifier)
                            .setStatus(item, opt.status);
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                );
              }),
              if (entry != null) ...[
                SizedBox(height: tokens.gutterSm),
                Center(
                  child: TextButton(
                    onPressed: () {
                      ref
                          .read(libraryControllerProvider.notifier)
                          .removeEntry(item.id);
                      Navigator.of(context).pop();
                    },
                    child: Text(
                      'Remove from Library',
                      style: tokens.metaLabel.copyWith(color: tokens.danger),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Before-Download Quality & Track Options Bottom Sheet.
Future<void> showDownloadOptionsSheet(
  BuildContext context, {
  required MediaItem item,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (ctx) => _DownloadOptionsSheet(item: item),
  );
}

class _DownloadOptionsSheet extends ConsumerStatefulWidget {
  const _DownloadOptionsSheet({required this.item});

  final MediaItem item;

  @override
  ConsumerState<_DownloadOptionsSheet> createState() =>
      _DownloadOptionsSheetState();
}

class _DownloadOptionsSheetState extends ConsumerState<_DownloadOptionsSheet> {
  int _selectedIdx = 1;
  bool _includeSubtitles = true;

  static const _tiers = [
    (label: 'Best Available Source Quality', size: 'Auto'),
    (label: '1080p Full HD (When Source Supports)', size: 'Est. ~1.2 GB'),
    (label: '720p Compact (Data Saver)', size: 'Est. ~600 MB'),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final enabledSources = ref
        .watch(sourcesControllerProvider)
        .where((s) => s.isEnabled)
        .toList();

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
            bottomInset + tokens.gutterLg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: EdgeInsets.only(bottom: tokens.gutterMd),
                  decoration: BoxDecoration(
                    color: tokens.textMuted.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(tokens.radiusPill),
                  ),
                ),
              ),
              Text('Download Options (Preview)', style: tokens.titleSection),
              Text(
                enabledSources.isEmpty
                    ? '${widget.item.title} · Requires active stream source (Download engine Phase 2)'
                    : '${widget.item.title} · Source: ${enabledSources.first.name}',
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
              SizedBox(height: tokens.gutterMd),
              ...List.generate(_tiers.length, (i) {
                final tier = _tiers[i];
                final active = _selectedIdx == i;
                return Padding(
                  padding: EdgeInsets.only(bottom: tokens.gutterXs),
                  child: Material(
                    color: active
                        ? tokens.accentPrimary.withValues(alpha: 0.14)
                        : tokens.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tokens.radiusCard),
                      side: BorderSide(
                        color: active
                            ? tokens.accentPrimary
                            : tokens.borderHairline,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      title: Text(tier.label, style: tokens.titleCard),
                      trailing: Text(tier.size, style: tokens.metaLabel),
                      onTap: () => setState(() => _selectedIdx = i),
                    ),
                  ),
                );
              }),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text('Include Subtitle Tracks', style: tokens.titleCard),
                value: _includeSubtitles,
                onChanged: (v) => setState(() => _includeSubtitles = v),
              ),
              SizedBox(height: tokens.gutterMd),
              SizedBox(
                width: double.infinity,
                child: enabledSources.isEmpty
                    ? GlassPillButton(
                        label: 'Add Streaming Source First',
                        icon: Icons.extension_outlined,
                        isPrimary: true,
                        onTap: () {
                          Navigator.of(context).pop();
                          context.push('/settings/sources');
                        },
                      )
                    : GlassPillButton(
                        label:
                            'Save to Offline Queue (${_tiers[_selectedIdx].size})',
                        icon: Icons.download_rounded,
                        isPrimary: true,
                        onTap: () async {
                          await ref
                              .read(prisvaPermissionServiceProvider)
                              .ensurePermission(
                                context,
                                PrisvaPermissionScope.notifications,
                                optionalFeature: true,
                              );
                          ref.invalidate(permissionsStatusProvider);
                          if (!context.mounted) return;
                          final tier = _tiers[_selectedIdx];
                          ref
                              .read(offlineControllerProvider.notifier)
                              .enqueueDownload(
                                widget.item,
                                quality: tier.label,
                                sizeLabel: tier.size,
                              );
                          Navigator.of(context).pop();
                          PrisvaToast.show(
                            context,
                            'Saved ${widget.item.title} to Offline queue',
                            icon: Icons.download_done_rounded,
                          );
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

/// Stream / Source Mirror Picker Sheet triggered from Detail or Player HUD.
Future<void> showStreamPickerSheet(
  BuildContext context, {
  required MediaDetailBundle bundle,
  required ValueChanged<StreamCandidate> onSelectStream,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (ctx) {
      final bottomInset = MediaQuery.paddingOf(ctx).bottom;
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
              bottomInset + tokens.gutterLg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: EdgeInsets.only(bottom: tokens.gutterMd),
                    decoration: BoxDecoration(
                      color: tokens.textMuted.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(tokens.radiusPill),
                    ),
                  ),
                ),
                Text('Select Stream Source', style: tokens.titleSection),
                Text(
                  bundle.streams.isEmpty
                      ? 'No user sources active yet'
                      : 'Matched across active user sources',
                  style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
                ),
                SizedBox(height: tokens.gutterMd),
                if (bundle.streams.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(tokens.gutterLg),
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(tokens.radiusCard),
                      border: Border.all(color: tokens.borderHairline),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'Prisva has zero built-in piracy/demo streams. Add your own JSON, JS, or M3U source to stream directly.',
                          textAlign: TextAlign.center,
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                        SizedBox(height: tokens.gutterMd),
                        GlassPillButton(
                          label: 'Open Sources Manager',
                          icon: Icons.extension_outlined,
                          isPrimary: true,
                          onTap: () {
                            Navigator.of(ctx).pop();
                            context.push('/settings/sources');
                          },
                        ),
                      ],
                    ),
                  )
                else
                  ...bundle.streams.map(
                    (stream) => Padding(
                      padding: EdgeInsets.only(bottom: tokens.gutterSm),
                      child: Material(
                        color: tokens.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            tokens.radiusCard,
                          ),
                          side: BorderSide(color: tokens.borderHairline),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          title: Text(stream.label, style: tokens.titleCard),
                          subtitle: Text(
                            '${stream.sourceName} · ${stream.format} · ${stream.latencyMs}ms',
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                          trailing: Icon(
                            Icons.play_arrow_rounded,
                            color: tokens.accentPrimary,
                          ),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            onSelectStream(stream);
                          },
                        ),
                      ),
                    ),
                  ),
                SizedBox(height: tokens.gutterSm),
                if (bundle.streams.isNotEmpty)
                  Center(
                    child: TextButton.icon(
                      icon: Icon(
                        Icons.open_in_new_rounded,
                        size: 16,
                        color: tokens.textSecondary,
                      ),
                      label: Text(
                        'Open in External Player (VLC / System)',
                        style: tokens.metaLabel.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                      onPressed: () {
                        final uri = PrisvaSecurityGuard.validateMediaUri(
                          bundle.streams.first.url,
                          allowHttpStream: true,
                        );
                        Navigator.of(ctx).pop();
                        if (uri != null) {
                          launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
