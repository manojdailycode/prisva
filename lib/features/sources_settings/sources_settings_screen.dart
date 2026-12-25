import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/config/app_release_config.dart';
import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/layout/prisva_layout.dart';
import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/core/theme/prisva_motion.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/features/personalization/content_preferences_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';

/// Opens the Add Source Bottom Sheet (`JSON URL`, `JS Script`, `M3U Playlist`).
Future<void> showAddSourceSheet(BuildContext context) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (_) => const _AddSourceSheet(),
  );
}

class _AddSourceSheet extends ConsumerStatefulWidget {
  const _AddSourceSheet();

  @override
  ConsumerState<_AddSourceSheet> createState() => _AddSourceSheetState();
}

class _AddSourceSheetState extends ConsumerState<_AddSourceSheet> {
  SourceKind _kind = SourceKind.json;
  final _nameController = TextEditingController();
  final _urlController = TextEditingController();
  bool _allowLocalLan = false;
  bool _isSubmitting = false;
  String? _errorMsg;

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomInset =
        MediaQuery.viewInsetsOf(context).bottom +
        MediaQuery.paddingOf(context).bottom;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: GlassContainer(
          enableBlur: true,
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
              Text('Add Custom Source', style: tokens.titleSection),
              SizedBox(height: tokens.gutterMd),
              GlassContainer(
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: SourceKind.values.map((k) {
                    final active = _kind == k;
                    return Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _kind = k);
                        },
                        child: AnimatedContainer(
                          duration: PrisvaMotion.resolveDuration(
                            context,
                            PrisvaMotion.stateShift,
                          ),
                          constraints: const BoxConstraints(minHeight: 44),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: active
                                ? tokens.accentPrimary
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusPill,
                            ),
                          ),
                          child: Text(
                            k.name.toUpperCase(),
                            style: tokens.badgeMicro.copyWith(
                              color: active
                                  ? tokens.onAccent
                                  : tokens.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              SizedBox(height: tokens.gutterMd),
              TextField(
                controller: _nameController,
                style: tokens.bodyPrimary,
                decoration: const InputDecoration(
                  labelText: 'Source Name (Optional)',
                  hintText: 'Auto-detected from manifest.json',
                ),
              ),
              SizedBox(height: tokens.gutterSm),
              TextField(
                controller: _urlController,
                keyboardType: TextInputType.url,
                style: tokens.bodyPrimary,
                decoration: InputDecoration(
                  labelText: 'Endpoint URL',
                  hintText: _kind == SourceKind.json
                      ? 'https://example.com/manifest.json'
                      : (_kind == SourceKind.js
                            ? 'https://example.com/extension.js'
                            : 'https://example.com/playlist.m3u8'),
                ),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Allow Local LAN Server (192.168.x.x)',
                  style: tokens.metaLabel,
                ),
                value: _allowLocalLan,
                onChanged: (v) => setState(() => _allowLocalLan = v),
              ),
              if (_errorMsg != null) ...[
                Text(
                  _errorMsg!,
                  style: tokens.metaLabel.copyWith(color: tokens.danger),
                ),
                SizedBox(height: tokens.gutterSm),
              ],
              SizedBox(
                width: double.infinity,
                child: GlassPillButton(
                  label: _isSubmitting
                      ? 'Validating…'
                      : 'Validate & Add Source',
                  isPrimary: true,
                  isLoading: _isSubmitting,
                  onTap: () async {
                    if (_isSubmitting) return;
                    setState(() {
                      _isSubmitting = true;
                      _errorMsg = null;
                    });
                    final err = await ref
                        .read(sourcesControllerProvider.notifier)
                        .addValidatedSource(
                          name: _nameController.text,
                          rawUrl: _urlController.text,
                          kind: _kind,
                          allowLocalNetwork: _allowLocalLan,
                        );
                    if (!mounted || !context.mounted) return;
                    if (err != null) {
                      setState(() {
                        _isSubmitting = false;
                        _errorMsg = err;
                      });
                    } else {
                      Navigator.of(context).pop();
                    }
                  },
                ),
              ),
              SizedBox(height: tokens.gutterSm),
              SizedBox(
                width: double.infinity,
                child: GlassPillButton(
                  label: 'Backend JSON / Worker Template',
                  icon: Icons.code_rounded,
                  isPrimary: false,
                  onTap: () => showBackendTemplateSheet(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows copyable starter schemas for Prisva Manifest v2, Cloudflare Workers, and Stremio addons.
Future<void> showBackendTemplateSheet(BuildContext context) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: tokens.scrimTop,
    builder: (_) => const _BackendTemplateSheet(),
  );
}

enum _BackendTemplateTab { prisvaJson, workerJs, stremioAddon }

class _BackendTemplateSheet extends StatefulWidget {
  const _BackendTemplateSheet();

  @override
  State<_BackendTemplateSheet> createState() => _BackendTemplateSheetState();
}

class _BackendTemplateSheetState extends State<_BackendTemplateSheet> {
  _BackendTemplateTab _tab = _BackendTemplateTab.prisvaJson;
  bool _copied = false;

  static const String _prisvaJsonTemplate = '''{
  "id": "my-prisva-source",
  "name": "My Private Media Server",
  "version": "2.0.0",
  "types": ["movie", "series", "anime"],
  "streams": [
    {
      "id": "cdn-4k",
      "label": "Main CDN · 4K HDR",
      "url": "https://cdn.example.com/movie/master.m3u8",
      "quality": "4K",
      "format": "m3u8",
      "canDownload": true,
      "sizeBytes": 2450000000,
      "audioLanguages": ["en", "ja"],
      "headers": { "Referer": "https://cdn.example.com/" },
      "subtitles": [
        { "lang": "en", "label": "English", "url": "https://cdn.example.com/en.vtt" }
      ]
    }
  ]
}''';

  static const String _workerJsTemplate = '''export default {
  async fetch(request) {
    const url = new URL(request.url);
    if (url.pathname.endsWith("/manifest.json")) {
      return Response.json({
        id: "prisva-cf-worker",
        name: "My Worker Source",
        version: "2.0.0",
        types: ["movie", "series", "anime"]
      });
    }
    // Called as /streams/{movie|series|anime}/{id}.json?tmdbId=...&imdbId=...
    return Response.json({
      streams: [{
        id: "direct-1080",
        label: "Worker CDN 1080p",
        url: "https://your-r2-cdn.example.com/video.mp4",
        quality: "1080p",
        format: "mp4",
        canDownload: true
      }]
    });
  }
};''';

  static const String _stremioTemplate =
      '''// Paste any standard Stremio addon manifest.json URL:
// https://your-addon.example.com/manifest.json
// Prisva auto-detects Stremio manifests and queries:
//   Movies: /stream/movie/{imdbId}.json
//   Series: /stream/series/{imdbId}:{season}:{episode}.json
{
  "id": "org.example.addon",
  "name": "Stremio Addon",
  "resources": ["stream"],
  "types": ["movie", "series", "anime"],
  "idPrefixes": ["tt", "tmdb:"]
}''';

  String get _activeCode => switch (_tab) {
    _BackendTemplateTab.prisvaJson => _prisvaJsonTemplate,
    _BackendTemplateTab.workerJs => _workerJsTemplate,
    _BackendTemplateTab.stremioAddon => _stremioTemplate,
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.78;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: GlassContainer(
          enableBlur: true,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(tokens.radiusHero),
          ),
          fillColor: tokens.surfaceElevated.withValues(
            alpha: tokens.isDark ? 0.96 : 0.98,
          ),
          padding: EdgeInsets.fromLTRB(
            tokens.gutterLg,
            tokens.gutterMd,
            tokens.gutterLg,
            tokens.gutterLg + bottomInset,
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
              Text('Backend & Addon Templates', style: tokens.titleSection),
              SizedBox(height: tokens.gutterXs),
              Text(
                'Expose /streams/{type}/{id}.json or any Stremio /manifest.json addon. '
                'Set canDownload: true for offline saves.',
                style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
              ),
              SizedBox(height: tokens.gutterMd),
              GlassContainer(
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    for (final entry in const [
                      (_BackendTemplateTab.prisvaJson, 'JSON v2'),
                      (_BackendTemplateTab.workerJs, 'Worker'),
                      (_BackendTemplateTab.stremioAddon, 'Stremio'),
                    ])
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _tab = entry.$1;
                              _copied = false;
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            constraints: const BoxConstraints(minHeight: 36),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _tab == entry.$1
                                  ? tokens.accentPrimary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(
                                tokens.radiusPill,
                              ),
                            ),
                            child: Text(
                              entry.$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokens.badgeMicro.copyWith(
                                color: _tab == entry.$1
                                    ? tokens.onAccent
                                    : tokens.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(height: tokens.gutterMd),
              Flexible(
                child: SingleChildScrollView(
                  child: GlassContainer(
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                    padding: EdgeInsets.all(tokens.gutterMd),
                    fillColor: tokens.surfaceElevated.withValues(
                      alpha: tokens.isDark ? 0.55 : 0.72,
                    ),
                    child: SelectableText(
                      _activeCode,
                      style: tokens.metaLabel.copyWith(
                        fontFamily: 'monospace',
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: tokens.gutterMd),
              SizedBox(
                width: double.infinity,
                child: GlassPillButton(
                  label: _copied ? 'Copied Template' : 'Copy Template',
                  icon: _copied ? Icons.check_rounded : Icons.copy_rounded,
                  isPrimary: true,
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: _activeCode));
                    if (!mounted) return;
                    setState(() => _copied = true);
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

/// Complete Tab 4: Sources, Backends & Settings Hub aligned with `sources_settings_liquid_platinum`.
class SourcesSettingsScreen extends ConsumerWidget {
  const SourcesSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final account = ref.watch(accountSessionProvider);
    final sources = ref.watch(sourcesControllerProvider);
    final sourceController = ref.read(sourcesControllerProvider.notifier);
    final themeState = ref.watch(themeControllerProvider);
    final contentPrefs = ref.watch(contentPreferencesProvider);
    final creds = ref.watch(metadataCredentialsProvider);
    final flags = ref.watch(featureFlagsProvider);
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final onlineCount = sources.where((s) => s.isEnabled && s.isOnline).length;

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          topInset + tokens.gutterMd,
          tokens.gutterLg,
          bottomInset + 108,
        ),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Sources',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.displayHero,
                ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.gutterMd,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(tokens.radiusPill),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: tokens.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$onlineCount Online',
                      style: tokens.badgeMicro.copyWith(
                        color: tokens.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.gutterLg),
          // Top Apple Profile Card (Before vs After Login)
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              side: BorderSide(color: tokens.borderHairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => context.push(
                account.isSignedIn ? '/account-sync' : '/signin',
              ),
              child: Padding(
                padding: EdgeInsets.all(tokens.gutterLg),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: account.isSignedIn
                          ? tokens.accentPrimary
                          : tokens.surfaceLow,
                      child: account.isSignedIn
                          ? Text(
                              account.displayName[0].toUpperCase(),
                              style: tokens.titleCard.copyWith(
                                color: tokens.onAccent,
                              ),
                            )
                          : Icon(
                              Icons.person_outline_rounded,
                              color: tokens.textPrimary,
                            ),
                    ),
                    SizedBox(width: tokens.gutterMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            account.isSignedIn
                                ? account.displayName
                                : 'Sign in to Prisva',
                            style: tokens.titleCard,
                          ),
                          Text(
                            account.isSignedIn
                                ? '${account.email} · ${account.lastSyncedLabel}'
                                : 'Sync library, history & sources across devices',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokens.metaLabel.copyWith(
                              color: account.isSignedIn
                                  ? tokens.success
                                  : tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: tokens.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Row(
            children: [
              Expanded(
                child: Text('Active Sources', style: tokens.titleSection),
              ),
              GlassPillButton(
                label: 'Add Source',
                icon: Icons.add_rounded,
                isPrimary: true,
                minHeight: 38,
                horizontalPadding: 14,
                onTap: () => showAddSourceSheet(context),
              ),
            ],
          ),
          SizedBox(height: tokens.gutterMd),
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              side: BorderSide(color: tokens.borderHairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: sources.isEmpty
                ? Padding(
                    padding: EdgeInsets.all(tokens.gutterLg),
                    child: Column(
                      children: [
                        Text(
                          'No sources added yet. Prisva ships zero demo/copyrighted backends — add your own JSON, JS, or M3U8 endpoint.',
                          textAlign: TextAlign.center,
                          style: tokens.metaLabel.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      ...sources.map(
                        (src) => Dismissible(
                          key: ValueKey('src-tile-${src.id}'),
                          direction: DismissDirection.horizontal,
                          onDismissed: (_) =>
                              sourceController.removeSource(src.id),
                          background: Container(
                            color: tokens.danger.withValues(alpha: 0.16),
                            alignment: Alignment.centerLeft,
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.gutterLg,
                            ),
                            child: Icon(
                              Icons.delete_outline_rounded,
                              color: tokens.danger,
                            ),
                          ),
                          secondaryBackground: Container(
                            color: tokens.danger.withValues(alpha: 0.16),
                            alignment: Alignment.centerRight,
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.gutterLg,
                            ),
                            child: Icon(
                              Icons.delete_outline_rounded,
                              color: tokens.danger,
                            ),
                          ),
                          child: Column(
                            children: [
                              ListTile(
                                title: Text(src.name, style: tokens.titleCard),
                                subtitle: Text(
                                  () {
                                    final purposes = <String>[
                                      if (src.enableStreaming) 'Stream',
                                      if (src.enableDirectDownload) 'Download',
                                      if (src.enableTorrents) 'Torrent',
                                    ];
                                    final status = src.isOnline
                                        ? 'Online${src.latencyMs > 0 ? ' · ${src.latencyMs}ms' : ''}'
                                        : 'Offline';
                                    final purposeLabel = purposes.isEmpty
                                        ? 'Muted'
                                        : purposes.join(' · ');
                                    return '${src.kind.name.toUpperCase()} · $status · $purposeLabel';
                                  }(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: tokens.metaLabel.copyWith(
                                    color: src.isOnline
                                        ? tokens.success
                                        : tokens.textSecondary,
                                  ),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Switch.adaptive(
                                      value: src.isEnabled,
                                      onChanged: (v) => sourceController
                                          .toggleSource(src.id, v),
                                    ),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: tokens.textSecondary,
                                    ),
                                  ],
                                ),
                                onTap: () =>
                                    context.push('/settings/sources/${src.id}'),
                                onLongPress: () =>
                                    context.push('/settings/sources/${src.id}'),
                              ),
                              Divider(height: 1, color: tokens.borderHairline),
                            ],
                          ),
                        ),
                      ),
                      ListTile(
                        title: Text(
                          'Manage & Priority (${flags.sourcePriorityMode == SourcePriorityMode.autoBestQuality ? 'Auto Best' : 'My Order'})',
                          style: tokens.titleCard,
                        ),
                        subtitle:
                            sources.where((s) => s.isEnabled).length >
                                SourcesController.recommendedMaxEnabledSources
                            ? Text(
                                '${sources.where((s) => s.isEnabled).length} active — <=15 recommended for fastest play',
                                style: tokens.badgeMicro.copyWith(
                                  color: tokens.warning,
                                ),
                              )
                            : null,
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push('/settings/sources'),
                      ),
                    ],
                  ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'THEMES & PLAYBACK',
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
          SizedBox(height: tokens.gutterSm),
          GlassContainer(
            borderRadius: BorderRadius.circular(tokens.radiusSheet),
            padding: EdgeInsets.all(tokens.gutterMd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      CupertinoIcons.sparkles,
                      size: 16,
                      color: tokens.accentPrimary,
                    ),
                    SizedBox(width: tokens.gutterXs),
                    Expanded(
                      child: Text(
                        'Quick Look & Liquid Glass',
                        style: tokens.titleCard,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.push('/settings/appearance'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Customize ›',
                        style: tokens.metaLabel.copyWith(
                          color: tokens.accentPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.gutterSm),
                Row(
                  children: [
                    for (final mode in const [
                      (
                        ThemeMode.system,
                        'Auto',
                        CupertinoIcons.device_phone_portrait,
                      ),
                      (ThemeMode.light, 'Light', CupertinoIcons.sun_max_fill),
                      (ThemeMode.dark, 'Dark', CupertinoIcons.moon_fill),
                    ])
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: mode.$1 == ThemeMode.dark
                                ? 0
                                : tokens.gutterXs,
                          ),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(themeControllerProvider.notifier)
                                  .setThemeMode(mode.$1);
                            },
                            child: AnimatedContainer(
                              duration: PrisvaMotion.resolveDuration(
                                context,
                                PrisvaMotion.stateShift,
                              ),
                              constraints: const BoxConstraints(minHeight: 44),
                              decoration: BoxDecoration(
                                color: themeState.themeMode == mode.$1
                                    ? tokens.accentPrimary
                                    : tokens.surfaceElevated,
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusPill,
                                ),
                                border: Border.all(
                                  color: themeState.themeMode == mode.$1
                                      ? tokens.accentPrimary
                                      : tokens.borderHairline,
                                ),
                              ),
                              child: MediaQuery(
                                data: MediaQuery.of(context).copyWith(
                                  textScaler:
                                      PrisvaLayout.clampedChromeTextScaler(
                                        context,
                                      ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          mode.$3,
                                          size: 14,
                                          color: themeState.themeMode == mode.$1
                                              ? tokens.onAccent
                                              : tokens.textSecondary,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          mode.$2,
                                          maxLines: 1,
                                          softWrap: false,
                                          style: tokens.badgeMicro.copyWith(
                                            color:
                                                themeState.themeMode == mode.$1
                                                ? tokens.onAccent
                                                : tokens.textPrimary,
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
                SizedBox(height: tokens.gutterSm),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final preset in const [
                        ('signature', 'Liquid Glass'),
                        ('dribbble_cinema', 'Cinema'),
                        ('oled_minimal', 'OLED Pure'),
                        ('apple_editorial', 'Editorial'),
                      ])
                        Padding(
                          padding: EdgeInsets.only(right: tokens.gutterSm),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(themeControllerProvider.notifier)
                                  .applyStudioPreset(preset.$1);
                            },
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 34),
                              padding: EdgeInsets.symmetric(
                                horizontal: tokens.gutterMd,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.surfaceElevated,
                                borderRadius: BorderRadius.circular(
                                  tokens.radiusPill,
                                ),
                                border: Border.all(
                                  color: tokens.borderHairline,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                preset.$2,
                                style: tokens.badgeMicro.copyWith(
                                  color: tokens.textPrimary,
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
          SizedBox(height: tokens.gutterMd),
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              side: BorderSide(color: tokens.borderHairline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _SettingsNavRow(
                  icon: CupertinoIcons.paintbrush,
                  iconTint: tokens.accentPrimary,
                  title: 'Appearance & Design Studio',
                  subtitle:
                      '${switch (themeState.themeMode) {
                        ThemeMode.light => 'Light',
                        ThemeMode.dark => themeState.oledTrueBlack ? 'OLED Black' : 'Dark',
                        ThemeMode.system => 'System',
                      }} · ${themeState.designStyle.label} · ${themeState.useCustomColor ? 'Custom Color' : themeState.mood.label}',
                  onTap: () => context.push('/settings/appearance'),
                ),
                Divider(height: 1, indent: 60, color: tokens.borderHairline),
                _SettingsNavRow(
                  icon: CupertinoIcons.captions_bubble,
                  iconTint: tokens.accentSecondary,
                  title: 'Player & Subtitles',
                  subtitle: 'Hardware · .ASS / .SRT',
                  onTap: () => context.push('/settings/player'),
                ),
                Divider(height: 1, indent: 60, color: tokens.borderHairline),
                _SettingsNavRow(
                  icon: CupertinoIcons.globe,
                  iconTint: tokens.accentPrimary,
                  title: 'Content Languages & Home Rows',
                  subtitle: contentPrefs.formattedLanguagesSummary(),
                  onTap: () => context.push('/settings/content-preferences'),
                ),
                Divider(height: 1, indent: 60, color: tokens.borderHairline),
                _SettingsNavRow(
                  icon: CupertinoIcons.lock_circle,
                  iconTint: tokens.warning,
                  title: 'Metadata & API Keys',
                  subtitle: creds.hasTmdbKey
                      ? (creds.hasValidProxy
                            ? 'TMDB Proxy Active · AniList Live'
                            : 'TMDB Active · AniList Live')
                      : 'AniList Live · Add TMDB Key',
                  onTap: () => context.push('/settings/metadata'),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'PRIVACY & PERMISSIONS',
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
            child: Consumer(
              builder: (context, ref, _) {
                final perms = ref.watch(permissionsStatusProvider).valueOrNull;
                final allGranted =
                    perms != null &&
                    perms.values.every(
                      (v) => v == PrisvaPermissionAccess.granted,
                    );
                final permSubtitle = perms == null
                    ? 'Storage & Release Alerts (Just-in-time)'
                    : (allGranted
                          ? 'Videos & Alerts Allowed'
                          : 'Just-in-time · Tap to manage');
                return Column(
                  children: [
                    _SettingsNavRow(
                      icon: Icons.verified_user_outlined,
                      iconTint: tokens.success,
                      title: 'App Permissions',
                      subtitle: permSubtitle,
                      onTap: () => context.push('/settings/privacy'),
                    ),
                    Divider(
                      height: 1,
                      indent: 60,
                      color: tokens.borderHairline,
                    ),
                    _SettingsNavRow(
                      icon: Icons.shield_outlined,
                      iconTint: tokens.accentPrimary,
                      title: 'Privacy & Storage',
                      subtitle: flags.incognitoMode
                          ? 'Incognito Active · Local Vault'
                          : 'History & JSON Backup',
                      onTap: () => context.push('/settings/privacy'),
                    ),
                  ],
                );
              },
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'OPEN SOURCE & UPDATES',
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
            child: _SettingsNavRow(
              icon: Icons.auto_awesome_outlined,
              iconTint: tokens.accentPrimary,
              title: 'About Prisva & Updates',
              subtitle:
                  'v${AppReleaseConfig.appVersion} · ${AppReleaseConfig.licenseName} · GitHub & Website',
              onTap: () => context.push('/settings/about'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsNavRow extends StatelessWidget {
  const _SettingsNavRow({
    required this.icon,
    required this.iconTint,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconTint;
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
          color: iconTint.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, size: 18, color: iconTint),
      ),
      title: Text(title, style: tokens.titleCard),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: tokens.metaLabel,
      ),
      trailing: Icon(Icons.chevron_right_rounded, color: tokens.textSecondary),
      onTap: onTap,
    );
  }
}
