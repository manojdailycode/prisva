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
  final _tokenController = TextEditingController();
  bool _allowLocalLan = false;
  bool _isSubmitting = false;
  String? _errorMsg;

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    _tokenController.dispose();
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
              SizedBox(height: tokens.gutterSm),
              TextField(
                controller: _tokenController,
                obscureText: true,
                keyboardType: TextInputType.visiblePassword,
                style: tokens.bodyPrimary,
                decoration: const InputDecoration(
                  labelText: 'Bearer Token / Gateway Secret (Optional)',
                  hintText: 'Stored encrypted in Android Keystore',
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
                          authToken: _tokenController.text,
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

enum _BackendTemplateTab { prisvaJson, workerJs, nodeEnv, stremioJs }

class _BackendTemplateSheet extends StatefulWidget {
  const _BackendTemplateSheet();

  @override
  State<_BackendTemplateSheet> createState() => _BackendTemplateSheetState();
}

class _BackendTemplateSheetState extends State<_BackendTemplateSheet> {
  _BackendTemplateTab _tab = _BackendTemplateTab.prisvaJson;
  bool _copied = false;

  static const String _prisvaJsonTemplate = '''// PRISVA BACKEND CONTRACT (Copy-Paste Spec for Any AI or Custom Server)
//
// SUPPORTED & AUTO-SYNCED FEATURES:
// 1. Order: App pings GET /manifest.json first, syncs types + capabilities automatically,
//    then queries GET /streams/{movie|series|anime}/{id}.json only for enabled types.
// 2. WebView Embeds: format="embed", canDownload=false, behaviorHints.sandbox=true.
// 3. Direct Play / Offline DL: format="m3u8"|"mp4"|"mkv", canDownload=true, headers, subtitles.
// 4. Torrents: format="magnet"|"torrent", canDownload=false (opens external torrent/debrid app).
//
// NOT SUPPORTED (SECURITY & MOBILE LIMITS):
// - No built-in BitTorrent P2P daemon inside Prisva; magnets hand off via intent.
// - Never mark "embed" or "magnet" as canDownload=true (filtered out by app).
// - Production URLs must be HTTPS (HTTP blocked unless user enables Allow Local LAN).
// - Localhost/private/cloud-metadata IPs are blocked by SSRF validation.
//
// ---------------------------------------------------------------------------
// STEP 1: GET /manifest.json
{
  "id": "my-prisva-gateway",
  "name": "My Private Media Gateway",
  "version": "2.0.0",
  "schemaVersion": "2.1",
  "types": ["movie", "series", "anime"],
  "capabilities": ["streams", "download-v2", "streaming", "direct-download", "torrent-magnets"],
  "sources": {
    "streaming": [
      { "id": "embed-1", "name": "WebView Mirror 1", "format": "embed", "types": ["movie", "series", "anime"] },
      { "id": "r2-cdn", "name": "Direct CDN", "format": "m3u8", "types": ["movie", "series"] }
    ],
    "directDownload": [
      { "id": "r2-cdn", "name": "Direct CDN", "formats": ["m3u8", "mp4"], "types": ["movie", "series"] }
    ]
  }
}

// STEP 2: GET /streams/{movie|series|anime}/{id}.json?tmdbId=...&imdbId=...&season=1&episode=1&purpose=...
{
  "streams": [
    {
      "id": "cdn-4k",
      "label": "Main CDN · 4K HDR",
      "url": "https://cdn.example.com/movie/master.m3u8",
      "quality": "4K",
      "format": "m3u8",
      "purpose": "download",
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

  static const String _workerJsTemplate = '''// Dynamic Env-Driven Cloudflare Worker (Add unlimited links in Wrangler/Dashboard ENV — zero code edits)
// Folder layout in prisva_external_backend: src/{env_config,security,normalize,router}.mjs + src/sources/*
// Supports dynamic types: declare per-source types or movieUrl/seriesUrl/animeUrl so /manifest.json scopes automatically.
export default {
  async fetch(request, env) {
    const auth = request.headers.get("authorization") || "";
    if (env.GATEWAY_SECRET && auth !== "Bearer " + env.GATEWAY_SECRET) {
      return Response.json({ error: "Unauthorized" }, { status: 401 });
    }
    const url = new URL(request.url);
    const embeds = JSON.parse(env.WEBVIEW_SOURCES || "[]");
    const cdns = JSON.parse(env.STREAM_SOURCES || "[]");

    if (url.pathname.endsWith("/manifest.json")) {
      return Response.json({
        id: env.SOURCE_ID || "prisva-cf-worker",
        name: env.SOURCE_NAME || "My Dynamic Gateway",
        version: "2.0.0",
        schemaVersion: "2.1",
        types: ["movie", "series", "anime"],
        sources: { streaming: embeds.map(s => ({ id: s.id, name: s.name, format: "embed" })) }
      });
    }

    const tmdbId = url.searchParams.get("tmdbId") || "";
    const s = url.searchParams.get("season") || "1";
    const e = url.searchParams.get("episode") || "1";
    const fill = (tpl) => tpl.replaceAll("{tmdbId}", tmdbId).replaceAll("{season}", s).replaceAll("{episode}", e);

    return Response.json({
      streams: [
        ...embeds.map(w => ({
          id: w.id, label: w.name, format: "embed", canDownload: false,
          behaviorHints: { sandbox: true },
          url: fill(url.pathname.includes("/series/") ? w.seriesUrl : w.movieUrl)
        })),
        ...cdns.map(c => ({
          id: c.id, label: c.name, format: c.format || "m3u8",
          quality: c.quality || "1080p", canDownload: true, url: fill(c.url)
        }))
      ]
    });
  }
};''';

  static const String _nodeEnvTemplate =
      '''# prisva_external_backend .env (Zero code edits needed per source!)
# Architecture:
#   src/env_config.mjs      -> parses WEBVIEW_SOURCES, STREAM_SOURCES, TORRENT_INDEXERS_JSON
#   src/sources/webview.mjs -> embed mirrors (movieUrl/seriesUrl/animeUrl auto-scope types!)
#   src/sources/streams.mjs -> direct HLS/MP4/MKV CDN streams (Download + /playlist.m3u8)
#   src/sources/torrents.mjs-> Stremio/Torrentio, custom JSON indexers & direct torrent fallback
#   src/sources/jellyfin.mjs-> private Jellyfin proxy via HMAC-signed URLs
PORT=8787
SOURCE_NAME=My Private Multi-Source Hub
GATEWAY_SECRET=replace-with-strong-secret-token

# Add unlimited WebView mirrors (movie-only omits seriesUrl/animeUrl -> manifest auto-scopes to ["movie"]):
WEBVIEW_SOURCES=[{"id":"wv-1","name":"Mirror 1","movieUrl":"https://embed.example/m/{tmdbId}","seriesUrl":"https://embed.example/tv/{tmdbId}/{season}/{episode}"}]

# Add unlimited Direct HLS / MP4 / MKV streams (auto-feeds Download & /playlist.m3u8):
STREAM_SOURCES=[{"id":"r2-1","name":"My CDN","url":"https://cdn.example/{tmdbId}.m3u8","format":"m3u8","quality":"4K","canDownload":true}]

# Multi-upstream Stremio/Prisva aggregation + Custom JSON Torrent Indexers:
PRISVA_UPSTREAMS=
STREMIO_UPSTREAMS=
TORRENT_INDEXERS_JSON=[]

# Optional Jellyfin (API key stays server-side via HMAC-signed /proxy/jellyfin URLs):
JELLYFIN_BASE_URL=
JELLYFIN_API_KEY=''';

  static const String _stremioJsTemplate =
      '''// Option A: Standard Stremio Addon (/manifest.json)
// Prisva queries ONLY categories declared in manifest.types (e.g. ["movie"] skips series/anime).
// Queries /stream/movie/{imdbId}.json & /stream/series/{imdbId}:{season}:{episode}.json
{
  "id": "org.example.addon",
  "name": "Stremio Addon",
  "resources": ["stream"],
  "types": ["movie", "series", "anime"],
  "idPrefixes": ["tt", "tmdb:"]
}

// Option B: Single-File Prisva Declarative .js Extension
const manifest = { id: "custom-js", name: "JS Extension", version: "2.0.0", types: ["movie", "series", "anime"] };
function getStreams(ctx) {
  if (!ctx.tmdbId) return [];
  const path = ctx.type === "series" ? "/tv/" + ctx.tmdbId + "/" + ctx.season + "/" + ctx.episode : "/movie/" + ctx.tmdbId;
  return [{ id: "js-1", label: "Auto Mirror", url: "https://cdn.example.com" + path, quality: "1080p", format: "embed", canDownload: false }];
}''';

  String get _activeCode => switch (_tab) {
    _BackendTemplateTab.prisvaJson => _prisvaJsonTemplate,
    _BackendTemplateTab.workerJs => _workerJsTemplate,
    _BackendTemplateTab.nodeEnv => _nodeEnvTemplate,
    _BackendTemplateTab.stremioJs => _stremioJsTemplate,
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
                'Expose /manifest.json + /streams/{type}/{id}.json, deploy the env-driven '
                'Worker/Node gateway, or lock with a Keystore Bearer Token.',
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
                      (_BackendTemplateTab.nodeEnv, 'Node .env'),
                      (_BackendTemplateTab.stremioJs, 'Stremio'),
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
                  'Sources & Settings',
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
                        color: onlineCount > 0
                            ? tokens.success
                            : tokens.textMuted,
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
          Text(
            'ACCOUNT & SYNC',
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
          SizedBox(height: tokens.gutterSm),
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
                              CupertinoIcons.person,
                              size: 20,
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
                                : 'Sync library, history & sources',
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
                    SizedBox(width: tokens.gutterSm),
                    Icon(
                      CupertinoIcons.chevron_forward,
                      size: 16,
                      color: tokens.textMuted,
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
                                      if (src.enableDirectDownload) 'DL',
                                      if (src.enableTorrents) 'Torrent',
                                    ];
                                    final status = src.isOnline
                                        ? (src.latencyMs > 0
                                              ? '${src.latencyMs}ms'
                                              : 'Online')
                                        : 'Offline';
                                    final purposeLabel = purposes.isEmpty
                                        ? 'Muted'
                                        : purposes.join(', ');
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
                                    Container(
                                      width: 1,
                                      height: 20,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      color: tokens.borderHairline,
                                    ),
                                    Icon(
                                      CupertinoIcons.chevron_forward,
                                      size: 16,
                                      color: tokens.textMuted,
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
                        trailing: Icon(
                          CupertinoIcons.chevron_forward,
                          size: 16,
                          color: tokens.textMuted,
                        ),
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.titleCard,
                      ),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => context.push('/settings/appearance'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Studio',
                              style: tokens.metaLabel.copyWith(
                                color: tokens.accentPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              CupertinoIcons.chevron_forward,
                              size: 13,
                              color: tokens.accentPrimary,
                            ),
                          ],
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
                Row(
                  children: [
                    for (final preset in const [
                      (
                        'signature',
                        'Glass',
                        PrisvaDesignStyle.liquidGlass,
                        false,
                      ),
                      (
                        'dribbble_cinema',
                        'Cinema',
                        PrisvaDesignStyle.neonDepth,
                        false,
                      ),
                      (
                        'oled_minimal',
                        'OLED',
                        PrisvaDesignStyle.oledCinema,
                        true,
                      ),
                      (
                        'apple_editorial',
                        'Editorial',
                        PrisvaDesignStyle.editorialMinimal,
                        false,
                      ),
                    ])
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: preset.$1 == 'apple_editorial' ? 0 : 6,
                          ),
                          child: () {
                            final active =
                                themeState.designStyle == preset.$3 &&
                                (!preset.$4 || themeState.oledTrueBlack);
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref
                                    .read(themeControllerProvider.notifier)
                                    .applyStudioPreset(preset.$1);
                              },
                              child: AnimatedContainer(
                                duration: PrisvaMotion.resolveDuration(
                                  context,
                                  PrisvaMotion.stateShift,
                                ),
                                constraints: const BoxConstraints(
                                  minHeight: 38,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: active
                                      ? tokens.accentPrimary.withValues(
                                          alpha: 0.14,
                                        )
                                      : tokens.surfaceElevated,
                                  borderRadius: BorderRadius.circular(
                                    tokens.radiusPill,
                                  ),
                                  border: Border.all(
                                    color: active
                                        ? tokens.accentPrimary
                                        : tokens.borderHairline,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: MediaQuery(
                                  data: MediaQuery.of(context).copyWith(
                                    textScaler:
                                        PrisvaLayout.clampedChromeTextScaler(
                                          context,
                                        ),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      preset.$2,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: tokens.badgeMicro.copyWith(
                                        color: active
                                            ? tokens.accentPrimary
                                            : tokens.textPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }(),
                        ),
                      ),
                  ],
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
                  title: 'Languages & Home Rows',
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
                      icon: CupertinoIcons.checkmark_shield,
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
                      icon: CupertinoIcons.lock_shield,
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
              icon: CupertinoIcons.info_circle,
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
        child: Icon(icon, size: 17, color: iconTint),
      ),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: tokens.titleCard,
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: tokens.metaLabel,
      ),
      trailing: Icon(
        CupertinoIcons.chevron_forward,
        size: 16,
        color: tokens.textMuted,
      ),
      onTap: onTap,
    );
  }
}
