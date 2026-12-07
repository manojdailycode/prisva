import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:prisva_app/core/config/feature_flags.dart';
import 'package:prisva_app/core/network/doh_resolver.dart';
import 'package:prisva_app/core/network/resilient_dio_client.dart';
import 'package:prisva_app/core/permissions/prisva_permission_service.dart';
import 'package:prisva_app/core/security/prisva_security_guard.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/glass_container.dart';
import 'package:prisva_app/core/widgets/glass_pill_button.dart';
import 'package:prisva_app/core/widgets/prisva_toast.dart';
import 'package:prisva_app/data/metadata/anilist_jikan_service.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/data/metadata/metadata_credentials_controller.dart';
import 'package:prisva_app/data/metadata/tmdb_metadata_service.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/notifications/notifications_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_account_controller.dart';
import 'package:prisva_app/features/sources_settings/sources_settings_screen.dart';

/// `S3`: iPhone Display & Apple TV+ Liquid Glass Theme Studio.
class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  static String _moodSubtitle(PrisvaMood mood) {
    switch (mood) {
      case PrisvaMood.platinum:
        return 'Apple Neutral Glass';
      case PrisvaMood.bronze:
        return 'Warm Cinema Gold';
      case PrisvaMood.emerald:
        return 'Deep Obsidian Mint';
      case PrisvaMood.crimson:
        return 'Velvet Theater Red';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final themeState = ref.watch(themeControllerProvider);
    final controller = ref.read(themeControllerProvider.notifier);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: const Text('Appearance'),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterLg,
          tokens.gutterLg,
          MediaQuery.paddingOf(context).bottom + tokens.gutterXl + 16,
        ),
        children: [
          // Live iPhone Streaming Preview Card
          Container(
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
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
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
                        'IPHONE LIQUID GLASS',
                        style: tokens.badgeMicro.copyWith(
                          color: tokens.accentPrimary,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      themeState.themeMode.name.toUpperCase(),
                      style: tokens.badgeMicro.copyWith(
                        color: tokens.textSecondary,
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
                          Text(themeState.mood.label, style: tokens.titleSection),
                          const SizedBox(height: 2),
                          Text(
                            _moodSubtitle(themeState.mood),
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
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                        ),
                        child: Text(
                          'Home',
                          style: tokens.badgeMicro.copyWith(
                            color: tokens.onAccent,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'Library',
                          style: tokens.badgeMicro.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Text(
                          'Offline',
                          style: tokens.badgeMicro.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'DISPLAY MODE',
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
          SizedBox(height: tokens.gutterSm),
          GlassContainer(
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            padding: const EdgeInsets.all(4),
            child: Row(
              children: ThemeMode.values.map((mode) {
                final active = themeState.themeMode == mode;
                final label = mode.name[0].toUpperCase() + mode.name.substring(1);
                return Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      controller.setThemeMode(mode);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      constraints: const BoxConstraints(minHeight: 40),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active ? tokens.accentPrimary : Colors.transparent,
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                      ),
                      child: Text(
                        label,
                        style: tokens.metaLabel.copyWith(
                          fontWeight: FontWeight.w600,
                          color: active ? tokens.onAccent : tokens.textSecondary,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'IPHONE CINEMA MOODS',
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
          SizedBox(height: tokens.gutterSm),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            crossAxisSpacing: tokens.gutterMd,
            mainAxisSpacing: tokens.gutterMd,
            childAspectRatio: 2.15,
            children: PrisvaMood.values.map((mood) {
              final active = themeState.mood == mood;
              final swatch = tokens.isDark ? mood.darkSwatch : mood.lightSwatch;
              return Material(
                color: active
                    ? tokens.accentPrimary.withValues(alpha: 0.14)
                    : tokens.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusCard),
                  side: BorderSide(
                    color: active ? tokens.accentPrimary : tokens.borderHairline,
                    width: active ? 1.5 : 1.0,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    controller.setMood(mood);
                  },
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.gutterMd,
                      vertical: tokens.gutterSm,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: swatch,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.35),
                              width: 1.5,
                            ),
                          ),
                          child: active
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 16,
                                  color: mood == PrisvaMood.platinum && tokens.isDark
                                      ? Colors.black
                                      : Colors.white,
                                )
                              : null,
                        ),
                        SizedBox(width: tokens.gutterSm),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                mood.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.metaLabel.copyWith(
                                  color: tokens.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                _moodSubtitle(mood),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.badgeMicro.copyWith(
                                  color: tokens.textSecondary,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'LIQUID GLASS EFFECTS',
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
                SwitchListTile.adaptive(
                  title: Text('Ambient Poster Glow', style: tokens.titleCard),
                  subtitle: Text(
                    'Soft radial cinema tint behind Hero artwork',
                    style: tokens.metaLabel,
                  ),
                  value: themeState.ambientGlow,
                  onChanged: controller.setAmbientGlow,
                ),
                Divider(height: 1, indent: 16, color: tokens.borderHairline),
                SwitchListTile.adaptive(
                  title: Text('Reduce Transparency', style: tokens.titleCard),
                  subtitle: Text(
                    'High-contrast solid glass chrome',
                    style: tokens.metaLabel,
                  ),
                  value: themeState.reduceTransparency,
                  onChanged: controller.setReduceTransparency,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `S4`: Player & Subtitles Preferences screen with live preview box.
class PlayerSubtitlesSettingsScreen extends ConsumerWidget {
  const PlayerSubtitlesSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final prefs = ref.watch(playerPreferencesProvider);
    final controller = ref.read(playerPreferencesProvider.notifier);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        title: Text('Player & Subtitles', style: tokens.titleSection),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterLg,
          tokens.gutterLg,
          MediaQuery.paddingOf(context).bottom + tokens.gutterXl + 16,
        ),
        children: [
          Text('Video Engine (libmpv)', style: tokens.titleSection),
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
                SwitchListTile.adaptive(
                  title: Text(
                    'Hardware Decoding (MediaCodec)',
                    style: tokens.titleCard,
                  ),
                  value: prefs.hardwareDecoding,
                  onChanged: controller.setHardwareDecoding,
                ),
                Divider(height: 1, color: tokens.borderHairline),
                ListTile(
                  title: Text(
                    'Double-Tap Skip Interval',
                    style: tokens.titleCard,
                  ),
                  trailing: PopupMenuButton<int>(
                    color: tokens.surfaceElevated,
                    onSelected: controller.setSkipSeconds,
                    itemBuilder: (_) => const [5, 10, 15, 30]
                        .map(
                          (sec) => PopupMenuItem(
                            value: sec,
                            child: Text('$sec sec'),
                          ),
                        )
                        .toList(),
                    child: Text(
                      '${prefs.skipSeconds} sec ›',
                      style: tokens.metaLabel.copyWith(
                        color: tokens.accentPrimary,
                      ),
                    ),
                  ),
                ),
                Divider(height: 1, color: tokens.borderHairline),
                SwitchListTile.adaptive(
                  title: Text(
                    'Auto-Skip Intro & Outro',
                    style: tokens.titleCard,
                  ),
                  value: prefs.autoSkipIntro,
                  onChanged: controller.setAutoSkipIntro,
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text('Subtitle Styling Preview', style: tokens.titleSection),
          SizedBox(height: tokens.gutterSm),
          Container(
            height: 120,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: MediaItem.defaultArtworkColors),
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              border: Border.all(color: tokens.borderHairline),
            ),
            alignment: Alignment.bottomCenter,
            padding: EdgeInsets.all(tokens.gutterMd),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.gutterMd,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: prefs.subtitleBgOpacity),
                borderRadius: BorderRadius.circular(tokens.radiusSm),
              ),
              child: Text(
                'The prism refracts light.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: prefs.subtitleFontSize,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  shadows: prefs.subtitleOutline
                      ? const [Shadow(blurRadius: 3, color: Colors.black)]
                      : null,
                ),
              ),
            ),
          ),
          SizedBox(height: tokens.gutterMd),
          Text(
            'Font Size (${prefs.subtitleFontSize.round()}pt)',
            style: tokens.metaLabel,
          ),
          Slider(
            min: 14,
            max: 26,
            divisions: 6,
            value: prefs.subtitleFontSize,
            onChanged: controller.setSubtitleFontSize,
          ),
          Text(
            'Background Opacity (${(prefs.subtitleBgOpacity * 100).round()}%)',
            style: tokens.metaLabel,
          ),
          Slider(
            min: 0,
            max: 0.9,
            divisions: 9,
            value: prefs.subtitleBgOpacity,
            onChanged: controller.setSubtitleBgOpacity,
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text('Text Outline', style: tokens.titleCard),
            value: prefs.subtitleOutline,
            onChanged: controller.setSubtitleOutline,
          ),
        ],
      ),
    );
  }
}

/// `S5`: Metadata & Encrypted API Keys Vault (+ Optional HTTPS TMDB Reverse Proxy).
class MetadataKeysScreen extends ConsumerStatefulWidget {
  const MetadataKeysScreen({super.key});

  @override
  ConsumerState<MetadataKeysScreen> createState() => _MetadataKeysScreenState();
}

class _MetadataKeysScreenState extends ConsumerState<MetadataKeysScreen> {
  late final TextEditingController _keyController;
  late final TextEditingController _proxyController;
  bool _obscureKey = true;
  bool _runningDiagnostics = false;
  List<_ApiProbeResult> _diagnostics = const [];

  @override
  void initState() {
    super.initState();
    final creds = ref.read(metadataCredentialsProvider);
    _keyController = TextEditingController(text: creds.tmdbApiKey);
    _proxyController = TextEditingController(text: creds.tmdbProxyUrl);
  }

  @override
  void dispose() {
    _keyController.dispose();
    _proxyController.dispose();
    super.dispose();
  }

  Future<void> _runLiveDiagnostics() async {
    if (_runningDiagnostics) return;
    setState(() => _runningDiagnostics = true);

    final creds = ref.read(metadataCredentialsProvider);
    final tmdb = ref.read(tmdbMetadataServiceProvider);
    final anilist = ref.read(anilistJikanServiceProvider);
    final client = ref.read(resilientDioClientProvider);

    final tmdbKey = _keyController.text.trim().isNotEmpty
        ? _keyController.text.trim()
        : creds.tmdbApiKey;
    final proxy = _proxyController.text.trim().isNotEmpty
        ? _proxyController.text.trim()
        : creds.tmdbProxyUrl;

    Future<_ApiProbeResult> testTmdb() async {
      if (!PrisvaSecurityGuard.isValidTmdbCredential(tmdbKey)) {
        return const _ApiProbeResult(
          name: 'TMDB API (Movies & Series)',
          ok: false,
          detail: 'No valid TMDB key entered yet',
        );
      }
      final sw = Stopwatch()..start();
      final items = await tmdb
          .fetchTrendingAndUpcoming(
            apiKey: tmdbKey,
            proxyUrl: proxy,
            language: creds.metadataLanguage,
            includeAdult: creds.includeAdult,
          )
          .timeout(const Duration(seconds: 7), onTimeout: () => const []);
      sw.stop();
      if (items.isEmpty) {
        return _ApiProbeResult(
          name: 'TMDB API (Movies & Series)',
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          detail: 'Failed or timed out — check key/proxy',
        );
      }
      final via = proxy.isNotEmpty
          ? 'Proxy'
          : (DohResolver.hasCachedResolution('api.themoviedb.org')
                ? 'DoH Bypass'
                : 'Direct TLS');
      return _ApiProbeResult(
        name: 'TMDB API (Movies & Series)',
        ok: true,
        latencyMs: sw.elapsedMilliseconds,
        detail: '$via · ${items.length} items (e.g. ${items.first.title})',
      );
    }

    Future<_ApiProbeResult> testAniList() async {
      final sw = Stopwatch()..start();
      final items = await anilist
          .fetchTrendingAnime(
            includeAdult: creds.includeAdult,
            proxyUrl: proxy,
          )
          .timeout(const Duration(seconds: 7), onTimeout: () => const []);
      sw.stop();
      if (items.isEmpty) {
        return _ApiProbeResult(
          name: 'AniList GraphQL (No Key)',
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          detail: 'No response',
        );
      }
      return _ApiProbeResult(
        name: 'AniList GraphQL (No Key)',
        ok: true,
        latencyMs: sw.elapsedMilliseconds,
        detail: '${items.length} live anime (e.g. ${items.first.title})',
      );
    }

    Future<_ApiProbeResult> testKitsu() async {
      final sw = Stopwatch()..start();
      try {
        final res = await client
            .getJson(
              AniListJikanService.kitsuTrendingUri(limit: 1),
              headers: const {'Accept': 'application/vnd.api+json'},
              maxRetries: 0,
            )
            .timeout(const Duration(seconds: 6));
        sw.stop();
        final dataList =
            (res.data is Map<String, dynamic>
                ? (res.data as Map<String, dynamic>)['data'] as List?
                : null) ??
            const [];
        final ok = res.statusCode == 200 && dataList.isNotEmpty;
        return _ApiProbeResult(
          name: 'Kitsu CDN Fallback (No Key)',
          ok: ok,
          latencyMs: sw.elapsedMilliseconds,
          detail: ok
              ? 'HTTP 200 · Cloudflare CDN Ready'
              : 'HTTP ${res.statusCode ?? 0} · Unavailable',
        );
      } catch (_) {
        sw.stop();
        return _ApiProbeResult(
          name: 'Kitsu CDN Fallback (No Key)',
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          detail: 'Timed out',
        );
      }
    }

    Future<_ApiProbeResult> testJikan() async {
      final sw = Stopwatch()..start();
      final viaProxy = proxy.isNotEmpty;
      try {
        final res = await client
            .getJson(
              AniListJikanService.jikanUri(
                '/v4/top/anime?filter=airing&limit=1',
                proxyUrl: proxy,
              ),
              headers: const {
                'User-Agent': 'Prisva/1.0 (https://github.com/prisva-app)',
              },
              maxRetries: 0,
            )
            .timeout(const Duration(seconds: 4));
        sw.stop();
        final ok = res.statusCode == 200;
        return _ApiProbeResult(
          name: 'Jikan MAL (Tertiary)',
          ok: ok,
          latencyMs: sw.elapsedMilliseconds,
          detail: ok
              ? (viaProxy
                    ? 'Proxy HTTP 200 OK · Ready'
                    : 'HTTP 200 OK · Fallback Ready')
              : 'HTTP ${res.statusCode} · AniList & Kitsu Active',
        );
      } catch (_) {
        sw.stop();
        return _ApiProbeResult(
          name: 'Jikan MAL (Tertiary)',
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          detail: viaProxy
              ? 'Proxy/Upstream Jikan timeout (AniList + Kitsu active)'
              : 'Hetzner origin timed out on ISP (AniList + Kitsu active)',
        );
      }
    }

    Future<_ApiProbeResult> testImageCdn() async {
      final sw = Stopwatch()..start();
      try {
        final uri = Uri.parse(
          MetadataCredentialsController.buildTmdbImageUrl(
            '/1E5baAaEse26fej7uHcjOgEE2t2.jpg',
            size: 'w185',
            proxyUrl: proxy,
          ),
        );
        final res = await client
            .probeBytes(uri)
            .timeout(const Duration(seconds: 6));
        sw.stop();
        final bytes = res.data?.length ?? 0;
        final ok = res.statusCode == 200 && bytes > 100;
        return _ApiProbeResult(
          name: 'TMDB Image CDN (image.tmdb.org)',
          ok: ok,
          latencyMs: sw.elapsedMilliseconds,
          detail: ok
              ? 'HTTP 200 · ${(bytes / 1024).toStringAsFixed(1)} KB poster loaded'
              : 'HTTP ${res.statusCode ?? 0} failed',
        );
      } catch (_) {
        sw.stop();
        return _ApiProbeResult(
          name: 'TMDB Image CDN (image.tmdb.org)',
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          detail: 'Blocked or timed out',
        );
      }
    }

    final results = await Future.wait([
      testTmdb(),
      testImageCdn(),
      testAniList(),
      testKitsu(),
      testJikan(),
    ]);

    if (!mounted) return;
    setState(() {
      _diagnostics = results;
      _runningDiagnostics = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final creds = ref.watch(metadataCredentialsProvider);
    final controller = ref.read(metadataCredentialsProvider.notifier);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        title: Text('Metadata & API Keys', style: tokens.titleSection),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterLg,
          tokens.gutterLg,
          MediaQuery.paddingOf(context).bottom + tokens.gutterXl + 16,
        ),
        children: [
          Container(
            padding: EdgeInsets.all(tokens.gutterLg),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Movies & Series — TMDB',
                        style: tokens.titleCard,
                      ),
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.gutterSm,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (creds.hasTmdbKey ? tokens.success : tokens.warning)
                                .withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                      ),
                      child: Text(
                        creds.hasTmdbKey ? 'TMDB Live ✓' : 'Key Required',
                        style: tokens.badgeMicro.copyWith(
                          color: creds.hasTmdbKey
                              ? tokens.success
                              : tokens.warning,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: tokens.gutterMd),
                TextField(
                  controller: _keyController,
                  obscureText: _obscureKey,
                  style: tokens.bodyPrimary,
                  decoration: InputDecoration(
                    labelText: 'TMDB API Key (v3 or v4)',
                    hintText: 'Paste your own TMDB API key',
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(
                            _obscureKey
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _obscureKey = !_obscureKey),
                        ),
                        IconButton(
                          icon: const Icon(Icons.paste_rounded),
                          onPressed: () async {
                            final data = await Clipboard.getData('text/plain');
                            if (data?.text != null) {
                              _keyController.text = data!.text!.trim();
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: tokens.gutterMd),
                TextField(
                  controller: _proxyController,
                  keyboardType: TextInputType.url,
                  style: tokens.bodyPrimary,
                  decoration: const InputDecoration(
                    labelText: 'Custom HTTPS TMDB Proxy (Optional)',
                    hintText: 'https://your-tmdb-worker.workers.dev',
                    helperText:
                        'Bypass ISP timeouts on api.themoviedb.org safely over HTTPS.',
                  ),
                ),
                SizedBox(height: tokens.gutterMd),
                if (creds.statusMessage != null) ...[
                  Text(
                    creds.statusMessage!,
                    style: tokens.metaLabel.copyWith(
                      color: (creds.lastVerificationOk ?? false)
                          ? tokens.success
                          : tokens.warning,
                    ),
                  ),
                  SizedBox(height: tokens.gutterSm),
                ],
                Row(
                  children: [
                    Expanded(
                      child: GlassPillButton(
                        label: creds.isVerifying
                            ? 'Verifying...'
                            : 'Verify & Save Key',
                        isPrimary: true,
                        onTap: () async {
                          final ok = await controller.saveAndVerify(
                            rawKey: _keyController.text,
                            rawProxyUrl: _proxyController.text,
                          );
                          if (ok) {
                            ref.invalidate(liveCatalogProvider);
                          }
                        },
                      ),
                    ),
                    if (creds.hasTmdbKey) ...[
                      SizedBox(width: tokens.gutterSm),
                      IconButton(
                        tooltip: 'Remove stored key',
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: tokens.danger,
                        ),
                        onPressed: () async {
                          _keyController.clear();
                          await controller.clearKey();
                          ref.invalidate(liveCatalogProvider);
                        },
                      ),
                    ],
                  ],
                ),
                SizedBox(height: tokens.gutterSm),
                Text(
                  'Encrypted on-device inside Android Keystore. Never uploaded.',
                  style: tokens.badgeMicro.copyWith(color: tokens.textMuted),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text('Anime — Built-in Providers', style: tokens.titleSection),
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
                ListTile(
                  title: Text('AniList GraphQL', style: tokens.titleCard),
                  subtitle: Text(
                    'Active · Primary · No Key Needed',
                    style: tokens.badgeMicro.copyWith(color: tokens.success),
                  ),
                  trailing: Icon(
                    Icons.check_circle_outline_rounded,
                    color: tokens.success,
                  ),
                ),
                Divider(height: 1, indent: 16, color: tokens.borderHairline),
                ListTile(
                  title: Text('Kitsu Edge API', style: tokens.titleCard),
                  subtitle: Text(
                    'Active · Fast CDN Fallback · No Key Needed',
                    style: tokens.badgeMicro.copyWith(color: tokens.success),
                  ),
                  trailing: Icon(
                    Icons.check_circle_outline_rounded,
                    color: tokens.success,
                  ),
                ),
                Divider(height: 1, indent: 16, color: tokens.borderHairline),
                ListTile(
                  title: Text('Jikan (MyAnimeList)', style: tokens.titleCard),
                  subtitle: Text(
                    'Tertiary Fallback · Uses Proxy if Configured',
                    style: tokens.badgeMicro.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  trailing: Icon(
                    Icons.layers_outlined,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Row(
            children: [
              Expanded(
                child: Text('Real-Time API Diagnostics', style: tokens.titleSection),
              ),
              GlassPillButton(
                label: _runningDiagnostics ? 'Testing...' : 'Test All APIs',
                icon: Icons.network_check_rounded,
                isPrimary: true,
                minHeight: 38,
                horizontalPadding: 14,
                onTap: _runLiveDiagnostics,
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
            child: _diagnostics.isEmpty
                ? Padding(
                    padding: EdgeInsets.all(tokens.gutterLg),
                    child: Text(
                      'Tap "Test All APIs" to verify live TMDB API, Image CDN (with DoH bypass), AniList GraphQL, Kitsu CDN fallback, and Jikan latency.',
                      style: tokens.metaLabel.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  )
                : Column(
                    children: _diagnostics.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final item = entry.value;
                      return Column(
                        children: [
                          ListTile(
                            leading: Icon(
                              item.ok
                                  ? Icons.check_circle_rounded
                                  : Icons.warning_amber_rounded,
                              color: item.ok ? tokens.success : tokens.warning,
                            ),
                            title: Text(item.name, style: tokens.titleCard),
                            subtitle: Text(
                              item.detail,
                              style: tokens.badgeMicro.copyWith(
                                color: item.ok
                                    ? tokens.success
                                    : tokens.textSecondary,
                              ),
                            ),
                            trailing: item.latencyMs != null
                                ? Text(
                                    '${item.latencyMs}ms',
                                    style: tokens.badgeMicro.copyWith(
                                      color: tokens.textSecondary,
                                    ),
                                  )
                                : null,
                          ),
                          if (idx < _diagnostics.length - 1)
                            Divider(height: 1, color: tokens.borderHairline),
                        ],
                      );
                    }).toList(),
                  ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text('Catalog Preferences', style: tokens.titleSection),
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
                SwitchListTile.adaptive(
                  title: Text(
                    'Show Adult / 18+ Results',
                    style: tokens.titleCard,
                  ),
                  value: creds.includeAdult,
                  onChanged: controller.setIncludeAdult,
                ),
                Divider(height: 1, color: tokens.borderHairline),
                ListTile(
                  title: Text(
                    'Refresh Metadata Cache',
                    style: tokens.titleCard,
                  ),
                  trailing: const Icon(Icons.refresh_rounded),
                  onTap: () => ref.read(liveCatalogProvider.notifier).refreshCatalog(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `S6`: Privacy, App Permissions, Storage & Guest Local Backup (.json) Screen.
class PrivacyStorageScreen extends ConsumerWidget {
  const PrivacyStorageScreen({super.key});

  String _accessLabel(PrisvaPermissionAccess? access) {
    switch (access) {
      case PrisvaPermissionAccess.granted:
        return 'Allowed';
      case PrisvaPermissionAccess.permanentlyDenied:
      case PrisvaPermissionAccess.restricted:
        return 'Off in Settings';
      case PrisvaPermissionAccess.denied:
        return 'Ask When Needed';
      case null:
        return 'Checking...';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final flags = ref.watch(featureFlagsProvider);
    final flagController = ref.read(featureFlagsProvider.notifier);
    final permMap = ref.watch(permissionsStatusProvider).valueOrNull;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        title: const Text('Privacy & Permissions'),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterLg,
          tokens.gutterLg,
          MediaQuery.paddingOf(context).bottom + tokens.gutterXl + 16,
        ),
        children: [
          Text(
            'APP PERMISSIONS (JUST-IN-TIME)',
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
                ...PrisvaPermissionScope.values.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final scope = entry.value;
                  final access = permMap?[scope];
                  final isGranted = access == PrisvaPermissionAccess.granted;
                  final isOff =
                      access == PrisvaPermissionAccess.permanentlyDenied ||
                      access == PrisvaPermissionAccess.restricted;
                  return Column(
                    children: [
                      ListTile(
                        leading: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: (isGranted
                                    ? tokens.success
                                    : tokens.accentPrimary)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Icon(
                            scope == PrisvaPermissionScope.mediaStorage
                                ? Icons.video_file_outlined
                                : Icons.notifications_active_outlined,
                            size: 18,
                            color: isGranted
                                ? tokens.success
                                : tokens.accentPrimary,
                          ),
                        ),
                        title: Text(scope.title, style: tokens.titleCard),
                        subtitle: Text(
                          scope.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.metaLabel,
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isGranted
                                ? tokens.success.withValues(alpha: 0.15)
                                : (isOff
                                      ? tokens.danger.withValues(alpha: 0.15)
                                      : tokens.surfaceElevated),
                            borderRadius: BorderRadius.circular(
                              tokens.radiusPill,
                            ),
                            border: Border.all(
                              color: isGranted
                                  ? tokens.success.withValues(alpha: 0.4)
                                  : tokens.borderHairline,
                            ),
                          ),
                          child: Text(
                            _accessLabel(access),
                            style: tokens.badgeMicro.copyWith(
                              color: isGranted
                                  ? tokens.success
                                  : (isOff
                                        ? tokens.danger
                                        : tokens.textSecondary),
                            ),
                          ),
                        ),
                        onTap: () async {
                          final service = ref.read(
                            prisvaPermissionServiceProvider,
                          );
                          if (isGranted) {
                            PrisvaToast.show(
                              context,
                              '${scope.title} is already allowed.',
                            );
                            return;
                          }
                          await service.ensurePermission(
                            context,
                            scope,
                            forcePrompt: true,
                          );
                          ref.invalidate(permissionsStatusProvider);
                        },
                      ),
                      if (idx == 0)
                        Divider(
                          height: 1,
                          indent: 62,
                          color: tokens.borderHairline,
                        ),
                    ],
                  );
                }),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'PRIVACY',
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
                SwitchListTile.adaptive(
                  title: Text('Incognito Mode', style: tokens.titleCard),
                  subtitle: Text(
                    'Pause watch history & tracker syncing',
                    style: tokens.metaLabel,
                  ),
                  value: flags.incognitoMode,
                  onChanged: flagController.toggleIncognito,
                ),
                Divider(height: 1, indent: 16, color: tokens.borderHairline),
                ListTile(
                  title: Text(
                    'Clear Watch History',
                    style: tokens.titleCard.copyWith(color: tokens.danger),
                  ),
                  onTap: () {
                    ref.read(libraryControllerProvider.notifier).clearHistory();
                    PrisvaToast.show(
                      context,
                      'Watch history cleared',
                      icon: Icons.delete_sweep_outlined,
                    );
                  },
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'STORAGE BREAKDOWN',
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
                Padding(
                  padding: EdgeInsets.all(tokens.gutterLg),
                  child: Text(
                    'Device-local encrypted vault · Zero cloud tracking unless signed in',
                    style: tokens.metaLabel.copyWith(color: tokens.textPrimary),
                  ),
                ),
                Divider(height: 1, indent: 16, color: tokens.borderHairline),
                SwitchListTile.adaptive(
                  title: Text(
                    'Auto-Delete Watched Downloads',
                    style: tokens.titleCard,
                  ),
                  value: flags.autoDeleteWatched,
                  onChanged: flagController.toggleAutoDeleteWatched,
                ),
                Divider(height: 1, indent: 16, color: tokens.borderHairline),
                ListTile(
                  title: Text(
                    'Clear Image & Thumbnail Cache',
                    style: tokens.titleCard,
                  ),
                  onTap: () {
                    PaintingBinding.instance.imageCache.clear();
                    PrisvaToast.show(
                      context,
                      'Cleared image memory cache',
                      icon: Icons.cleaning_services_outlined,
                    );
                  },
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          Text(
            'BACKUP & RESTORE (DOWNLOADS .JSON)',
            style: tokens.badgeMicro.copyWith(
              color: tokens.textSecondary,
              letterSpacing: 0.7,
            ),
          ),
          SizedBox(height: tokens.gutterSm),
          Consumer(
            builder: (context, ref, _) {
              final libState = ref.watch(libraryControllerProvider);
              final sources = ref.watch(sourcesControllerProvider);
              final alertsCount = ref
                  .watch(notificationsControllerProvider)
                  .items
                  .where((i) => i.category == NotificationCategory.upcoming)
                  .length;
              final prefs = ref.watch(sharedPreferencesProvider);
              final lastBackupIso =
                  prefs.getString('prisva_last_local_backup_at');
              final lastBackupFile =
                  prefs.getString('prisva_last_local_backup_file');
              final lastBackupDt = lastBackupIso != null
                  ? DateTime.tryParse(lastBackupIso)
                  : null;
              final lastBackupText = lastBackupDt != null
                  ? 'Last backup: ${_formatBackupStamp(lastBackupDt)}${lastBackupFile != null ? ' · $lastBackupFile' : ''}'
                  : 'No local backup saved yet';

              return Material(
                color: tokens.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusSheet),
                  side: BorderSide(color: tokens.borderHairline),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.all(tokens.gutterLg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Includes ${libState.entries.length} library · ${libState.history.length} history · ${sources.length} sources · $alertsCount alerts',
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            lastBackupText,
                            style: tokens.badgeMicro.copyWith(
                              color: lastBackupDt != null
                                  ? tokens.success
                                  : tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, indent: 16, color: tokens.borderHairline),
                    ListTile(
                      title: Text(
                        'Export Backup (.json)',
                        style: tokens.titleCard,
                      ),
                      subtitle: Text(
                        'Save dated Prisva-Backup.json to Downloads or Drive (keys excluded)',
                        style: tokens.metaLabel,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        final now = DateTime.now();
                        final stamp =
                            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
                        final fileName = 'Prisva-Backup-$stamp.json';
                        final alerts =
                            ref.read(notificationsControllerProvider).items;
                        final jsonStr = ref
                            .read(libraryControllerProvider.notifier)
                            .exportBackupJson(sources: sources, alerts: alerts);
                        try {
                          final savedUri = await FilePicker.saveFile(
                            dialogTitle: 'Save Prisva Backup to Downloads',
                            fileName: fileName,
                            bytes: utf8.encode(jsonStr),
                          );
                          if (savedUri == null) return;
                          await prefs.setString(
                            'prisva_last_local_backup_at',
                            now.toIso8601String(),
                          );
                          await prefs.setString(
                            'prisva_last_local_backup_file',
                            fileName,
                          );
                          ref.invalidate(libraryControllerProvider);
                          if (!context.mounted) return;
                          PrisvaToast.show(
                            context,
                            'Saved $fileName ✓',
                            icon: Icons.download_done_rounded,
                          );
                        } catch (_) {
                          if (!context.mounted) return;
                          PrisvaToast.show(
                            context,
                            'Could not open Downloads file picker',
                            icon: Icons.error_outline_rounded,
                            isError: true,
                          );
                        }
                      },
                    ),
                    Divider(height: 1, indent: 16, color: tokens.borderHairline),
                    ListTile(
                      title: Text(
                        'Import Backup (.json)',
                        style: tokens.titleCard,
                      ),
                      subtitle: Text(
                        'Pick a saved Prisva-Backup JSON file to restore Library, History, Sources & Alerts',
                        style: tokens.metaLabel,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        final allowed = await ref
                            .read(prisvaPermissionServiceProvider)
                            .ensurePermission(
                              context,
                              PrisvaPermissionScope.mediaStorage,
                            );
                        if (!allowed || !context.mounted) return;
                        try {
                          final picked = await FilePicker.pickFile(
                            type: FileType.custom,
                            allowedExtensions: ['json'],
                          );
                          if (picked != null) {
                            final raw = utf8.decode(await picked.readAsBytes());
                            final result = ref
                                .read(libraryControllerProvider.notifier)
                                .importFullBackupJson(raw);
                            if (result.ok) {
                              ref
                                  .read(sourcesControllerProvider.notifier)
                                  .mergeBackupSources(result.sources);
                              ref
                                  .read(
                                    notificationsControllerProvider.notifier,
                                  )
                                  .applyCloudAlerts(result.alerts);
                            }
                            if (!context.mounted) return;
                            PrisvaToast.show(
                              context,
                              result.ok
                                  ? 'Restored ${result.restoredLibraryCount} titles, ${result.restoredHistoryCount} history'
                                  : 'Invalid backup JSON',
                              isError: !result.ok,
                            );
                          }
                        } catch (_) {}
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  static String _formatBackupStamp(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year} $hh:$mm';
  }
}

/// `S7`: Manage All Sources screen with priority reordering & ping test.
class ManageAllSourcesScreen extends ConsumerWidget {
  const ManageAllSourcesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final sources = ref.watch(sourcesControllerProvider);
    final controller = ref.read(sourcesControllerProvider.notifier);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        title: Text('Manage Sources', style: tokens.titleSection),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Add Source',
            onPressed: () => showAddSourceSheet(context),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.gutterLg,
              vertical: tokens.gutterSm,
            ),
            child: Text(
              'Swipe right/left or tap trash to delete. Drag handles to set priority order.',
              style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
            ),
          ),
          Expanded(
            child: sources.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(tokens.gutterLg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.extension_off_outlined,
                            size: 40,
                            color: tokens.textSecondary,
                          ),
                          SizedBox(height: tokens.gutterMd),
                          Text('No Sources Added', style: tokens.titleSection),
                          SizedBox(height: tokens.gutterXs),
                          Text(
                            'Tap + to add your JSON, JS, or M3U8 media source.',
                            textAlign: TextAlign.center,
                            style: tokens.metaLabel.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ReorderableListView.builder(
                    padding: EdgeInsets.all(tokens.gutterLg),
                    itemCount: sources.length,
                    onReorderItem: controller.reorder,
                    itemBuilder: (context, index) {
                      final src = sources[index];
                      return Padding(
                        key: ValueKey('manage-${src.id}'),
                        padding: EdgeInsets.only(bottom: tokens.gutterSm),
                        child: Dismissible(
                          key: ValueKey('dismiss-manage-${src.id}'),
                          direction: DismissDirection.horizontal,
                          onDismissed: (_) => controller.removeSource(src.id),
                          background: Container(
                            alignment: Alignment.centerLeft,
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.gutterLg,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.danger.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(
                                tokens.radiusCard,
                              ),
                            ),
                            child: Icon(
                              Icons.delete_outline_rounded,
                              color: tokens.danger,
                            ),
                          ),
                          secondaryBackground: Container(
                            alignment: Alignment.centerRight,
                            padding: EdgeInsets.symmetric(
                              horizontal: tokens.gutterLg,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.danger.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(
                                tokens.radiusCard,
                              ),
                            ),
                            child: Icon(
                              Icons.delete_outline_rounded,
                              color: tokens.danger,
                            ),
                          ),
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
                              leading: ReorderableDragStartListener(
                                index: index,
                                child: Icon(
                                  Icons.drag_handle_rounded,
                                  color: tokens.textSecondary,
                                ),
                              ),
                              title: Text(src.name, style: tokens.titleCard),
                              subtitle: Text(
                                '${src.kind.name.toUpperCase()} · ${src.isOnline ? 'Online${src.latencyMs > 0 ? ' · ${src.latencyMs}ms' : ''}' : 'Offline'}',
                                style: tokens.badgeMicro.copyWith(
                                  color: src.isOnline
                                      ? tokens.success
                                      : tokens.warning,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Switch.adaptive(
                                    value: src.isEnabled,
                                    onChanged: (v) =>
                                        controller.toggleSource(src.id, v),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete source',
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      color: tokens.danger,
                                    ),
                                    onPressed: () =>
                                        controller.removeSource(src.id),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.all(tokens.gutterLg),
              child: SizedBox(
                width: double.infinity,
                child: GlassPillButton(
                  label: 'Test All Sources',
                  icon: Icons.network_check_rounded,
                  onTap: controller.pingAllSources,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

@immutable
class _ApiProbeResult {
  const _ApiProbeResult({
    required this.name,
    required this.ok,
    required this.detail,
    this.latencyMs,
  });

  final String name;
  final bool ok;
  final String detail;
  final int? latencyMs;
}
