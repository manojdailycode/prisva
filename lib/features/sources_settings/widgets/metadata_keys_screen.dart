part of '../settings_subscreens.dart';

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
          .fetchTrendingAnime(includeAdult: creds.includeAdult, proxyUrl: proxy)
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
                    helperText: 'Bypass ISP timeouts on api.themoviedb.org safely over HTTPS.',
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
                child: Text(
                  'Real-Time API Diagnostics',
                  style: tokens.titleSection,
                ),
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
                  onTap: () =>
                      ref.read(liveCatalogProvider.notifier).refreshCatalog(),
                ),
              ],
            ),
          ),
          SizedBox(height: tokens.gutterXl),
          const _RuntimeLogsCard(),
        ],
      ),
    );
  }
}

class _RuntimeLogsCard extends StatefulWidget {
  const _RuntimeLogsCard();

  @override
  State<_RuntimeLogsCard> createState() => _RuntimeLogsCardState();
}

class _RuntimeLogsCardState extends State<_RuntimeLogsCard> {
  int _refreshTick = 0;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final errorCount = PrisvaLogger.errorLogs.length;
    final totalCount = PrisvaLogger.recentLogs.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Runtime Logs ($errorCount Errors · $totalCount Events)',
          style: tokens.titleSection,
        ),
        SizedBox(height: tokens.gutterXs),
        Wrap(
          spacing: tokens.gutterXs,
          runSpacing: tokens.gutterXs,
          children: [
            TextButton.icon(
              onPressed: () {
                setState(() => _refreshTick++);
                PrisvaToast.show(context, 'Refreshed runtime logs');
              },
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Refresh'),
            ),
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(
                    text: PrisvaLogger.exportDiagnosticsText(limit: 50),
                  ),
                );
                if (context.mounted) {
                  PrisvaToast.show(context, 'Diagnostics logs copied');
                }
              },
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: const Text('Copy'),
            ),
            TextButton.icon(
              onPressed: () {
                PrisvaLogger.clear();
                setState(() => _refreshTick++);
                PrisvaToast.show(
                  context,
                  'Runtime logs cleared',
                  icon: Icons.delete_sweep_outlined,
                );
              },
              icon: Icon(
                Icons.delete_sweep_outlined,
                size: 16,
                color: tokens.danger,
              ),
              label: Text('Clear', style: TextStyle(color: tokens.danger)),
            ),
          ],
        ),
        SizedBox(height: tokens.gutterXs),
        Container(
          key: ValueKey<int>(_refreshTick),
          width: double.infinity,
          padding: EdgeInsets.all(tokens.gutterMd),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(tokens.radiusCard),
            border: Border.all(color: tokens.borderHairline),
          ),
          child: SelectableText(
            PrisvaLogger.exportDiagnosticsText(limit: 12),
            style: tokens.badgeMicro.copyWith(
              fontFamily: 'monospace',
              color: tokens.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

/// `S6`: Privacy, App Permissions, Storage & Guest Local Backup (.json) Screen.
