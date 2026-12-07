import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/data/sources/external_source_resolver.dart';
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

/// Offline Download Mirror & Subtitle Selection Bottom Sheet.
Future<void> showDownloadOptionsSheet(
  BuildContext context, {
  required MediaItem item,
  List<StreamCandidate> streams = const [],
  String? episodeLabel,
  int seasonNumber = 1,
  int episodeNumber = 1,
  bool isDub = false,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (ctx) => _DownloadOptionsSheet(
      item: item,
      initialStreams: streams,
      episodeLabel: episodeLabel,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
      isDub: isDub,
    ),
  );
}

class _DownloadOptionsSheet extends ConsumerStatefulWidget {
  const _DownloadOptionsSheet({
    required this.item,
    required this.initialStreams,
    this.episodeLabel,
    this.seasonNumber = 1,
    this.episodeNumber = 1,
    this.isDub = false,
  });

  final MediaItem item;
  final List<StreamCandidate> initialStreams;
  final String? episodeLabel;
  final int seasonNumber;
  final int episodeNumber;
  final bool isDub;

  @override
  ConsumerState<_DownloadOptionsSheet> createState() =>
      _DownloadOptionsSheetState();
}

class _DownloadOptionsSheetState extends ConsumerState<_DownloadOptionsSheet> {
  int _selectedIdx = 0;
  bool _includeSubtitles = true;
  bool _isResolving = false;
  bool _isEnqueuing = false;
  late List<StreamCandidate> _streams;

  @override
  void initState() {
    super.initState();
    _streams = widget.initialStreams;
    if (_streams.isEmpty) {
      Future.microtask(_resolveMirrorsIfNeeded);
    }
  }

  Future<void> _resolveMirrorsIfNeeded() async {
    if (!mounted) return;
    final enabledSources = ref
        .read(sourcesControllerProvider)
        .where((s) => s.isEnabled)
        .toList();
    if (enabledSources.isEmpty) return;

    setState(() => _isResolving = true);
    try {
      final mode = ref.read(featureFlagsProvider).sourcePriorityMode;
      final resolved = await ref
          .read(externalSourceResolverProvider)
          .resolveStreams(
            sources: enabledSources,
            priorityMode: mode,
            query: StreamResolutionQuery(
              item: widget.item,
              season: widget.seasonNumber,
              episode: widget.episodeNumber,
              isDub: widget.isDub,
            ),
          );
      if (!mounted) return;
      setState(() {
        _streams = resolved;
        _selectedIdx = 0;
        _isResolving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isResolving = false);
    }
  }

  static String _sizeLabelFor(StreamCandidate s) {
    final bytes = s.sizeBytes;
    if (bytes != null && bytes > 0) {
      if (bytes >= 1024 * 1024 * 1024) {
        return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
      }
      return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
    }
    return s.format.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final enabledSources = ref
        .watch(sourcesControllerProvider)
        .where((s) => s.isEnabled)
        .toList();
    final downloadable = _streams.where((s) => s.isDownloadable).toList();
    final selectedStream =
        downloadable.isNotEmpty && _selectedIdx < downloadable.length
        ? downloadable[_selectedIdx]
        : null;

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
              Text('Download for Offline', style: tokens.titleSection),
              Text(
                widget.episodeLabel != null
                    ? '${widget.item.title} · ${widget.episodeLabel}'
                    : widget.item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
              SizedBox(height: tokens.gutterMd),
              if (enabledSources.isEmpty)
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(tokens.gutterMd),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Text(
                    'Add an enabled JSON or M3U streaming source first to save movies, episodes, or HLS streams offline.',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                )
              else if (_isResolving)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: tokens.gutterMd),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: tokens.accentPrimary,
                        ),
                      ),
                      SizedBox(width: tokens.gutterMd),
                      Expanded(
                        child: Text(
                          'Checking active sources for downloadable MP4, MKV, or HLS streams…',
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else if (downloadable.isEmpty)
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(tokens.gutterMd),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Text(
                    'No downloadable stream found. WebView embed pages and magnet links can only be streamed or opened externally.',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                )
              else ...[
                ...List.generate(downloadable.length, (i) {
                  final candidate = downloadable[i];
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
                        title: Text(
                          candidate.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.titleCard,
                        ),
                        subtitle: Text(
                          '${candidate.sourceName} · ${candidate.quality}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                        trailing: Text(
                          _sizeLabelFor(candidate),
                          style: tokens.badgeMicro.copyWith(
                            color: active
                                ? tokens.accentPrimary
                                : tokens.textSecondary,
                          ),
                        ),
                        onTap: () => setState(() => _selectedIdx = i),
                      ),
                    ),
                  );
                }),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Include Subtitle Tracks',
                    style: tokens.titleCard,
                  ),
                  value: _includeSubtitles,
                  onChanged: (v) => setState(() => _includeSubtitles = v),
                ),
              ],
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
                    : (downloadable.isEmpty
                          ? GlassPillButton(
                              label: _isResolving
                                  ? 'Checking Sources…'
                                  : 'Close',
                              isPrimary: false,
                              onTap: () => Navigator.of(context).pop(),
                            )
                          : GlassPillButton(
                              label: _isEnqueuing
                                  ? 'Starting Download…'
                                  : 'Download Offline (${selectedStream != null ? _sizeLabelFor(selectedStream) : ''})',
                              icon: Icons.download_rounded,
                              isPrimary: true,
                              onTap: () async {
                                if (_isEnqueuing || selectedStream == null) {
                                  return;
                                }
                                setState(() => _isEnqueuing = true);
                                await ref
                                    .read(prisvaPermissionServiceProvider)
                                    .ensurePermission(
                                      context,
                                      PrisvaPermissionScope.notifications,
                                      optionalFeature: true,
                                    );
                                ref.invalidate(permissionsStatusProvider);
                                final result = await ref
                                    .read(offlineControllerProvider.notifier)
                                    .enqueueStreamDownload(
                                      item: widget.item,
                                      stream: selectedStream,
                                      includeSubtitles: _includeSubtitles,
                                      episodeLabel: widget.episodeLabel,
                                    );
                                if (!context.mounted) return;
                                Navigator.of(context).pop();
                                PrisvaToast.show(
                                  context,
                                  result.ok
                                      ? 'Downloading ${widget.item.title} offline'
                                      : (result.errorMessage ??
                                            'Download unavailable for this mirror'),
                                  icon: result.ok
                                      ? Icons.download_done_rounded
                                      : Icons.info_outline_rounded,
                                );
                              },
                            )),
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
