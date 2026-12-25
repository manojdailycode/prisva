part of '../settings_subscreens.dart';

/// iPhone InsetGrouped Liquid Glass Inspector for a single configured source.
/// Displays Streaming vs Direct Download vs Torrent capabilities, Movie/Series/Anime
/// category toggles, and individual sub-source / provider switches discovered from `/manifest.json`.
class SourceDetailInspectorScreen extends ConsumerStatefulWidget {
  const SourceDetailInspectorScreen({super.key, required this.sourceId});

  final String sourceId;

  @override
  ConsumerState<SourceDetailInspectorScreen> createState() =>
      _SourceDetailInspectorScreenState();
}

class _SourceDetailInspectorScreenState
    extends ConsumerState<SourceDetailInspectorScreen> {
  String _torrentCategory = 'movie';
  bool _refreshing = false;
  bool _hasAuthToken = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadAuthTokenStatus);
  }

  Future<void> _loadAuthTokenStatus() async {
    final has = await ref
        .read(sourcesControllerProvider.notifier)
        .hasSourceAuthToken(widget.sourceId);
    if (mounted) setState(() => _hasAuthToken = has);
  }

  Future<void> _editAuthTokenDialog(SourcePluginConfig src) async {
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => const _BearerTokenDialog(),
    );
    if (saved == null || !mounted) return;
    await ref
        .read(sourcesControllerProvider.notifier)
        .setSourceAuthToken(src.id, saved);
    await _loadAuthTokenStatus();
    if (!mounted) return;
    PrisvaToast.show(
      context,
      saved.trim().isEmpty
          ? 'Bearer token cleared'
          : 'Bearer token saved & synced ✓',
      icon: Icons.vpn_key_outlined,
    );
  }

  Future<void> _refreshManifest() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    await ref
        .read(sourcesControllerProvider.notifier)
        .retrySource(widget.sourceId);
    if (!mounted) return;
    setState(() => _refreshing = false);
    PrisvaToast.show(
      context,
      'Source manifest refreshed',
      icon: Icons.check_circle_outline_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final sources = ref.watch(sourcesControllerProvider);
    final controller = ref.read(sourcesControllerProvider.notifier);
    final src = sources.where((s) => s.id == widget.sourceId).firstOrNull;

    if (src == null) {
      return Scaffold(
        backgroundColor: tokens.canvas,
        appBar: AppBar(
          backgroundColor: tokens.canvas,
          foregroundColor: tokens.textPrimary,
          elevation: 0,
          title: Text('Source Details', style: tokens.titleSection),
        ),
        body: Center(
          child: Text(
            'Source removed or unavailable.',
            style: tokens.metaLabel.copyWith(color: tokens.textSecondary),
          ),
        ),
      );
    }

    final catalog = src.discoveredCatalog;
    final disabledSubs = src.disabledSubSources
        .map((e) => e.toLowerCase())
        .toSet();
    final disabledProvs = src.disabledProviders
        .map((e) => e.toLowerCase())
        .toSet();
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: tokens.canvas,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        title: Text(
          src.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tokens.titleSection,
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Manifest',
            icon: _refreshing
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: tokens.accentPrimary,
                    ),
                  )
                : const Icon(Icons.refresh_rounded),
            onPressed: _refreshManifest,
          ),
          IconButton(
            tooltip: 'Delete Source',
            icon: Icon(Icons.delete_outline_rounded, color: tokens.danger),
            onPressed: () {
              controller.removeSource(src.id);
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.gutterLg,
          tokens.gutterSm,
          tokens.gutterLg,
          bottomInset + tokens.gutterXl,
        ),
        children: [
          // Top Status & Endpoint Card
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              side: BorderSide(color: tokens.borderHairline),
            ),
            child: Padding(
              padding: EdgeInsets.all(tokens.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          src.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.titleSection,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color:
                              (src.isOnline ? tokens.success : tokens.warning)
                                  .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(
                            tokens.radiusPill,
                          ),
                        ),
                        child: Text(
                          src.isOnline
                              ? 'Online${src.latencyMs > 0 ? ' · ${src.latencyMs}ms' : ''}'
                              : 'Offline',
                          style: tokens.badgeMicro.copyWith(
                            color: src.isOnline
                                ? tokens.success
                                : tokens.warning,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.gutterXs),
                  Text(
                    src.url,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  if (src.types.isNotEmpty ||
                      src.discoveredCatalog != null) ...[
                    SizedBox(height: tokens.gutterXs),
                    Text(
                      _formatCapabilitySummary(src),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.badgeMicro.copyWith(
                        color: tokens.accentPrimary,
                      ),
                    ),
                  ],
                  SizedBox(height: tokens.gutterMd),
                  Row(
                    children: [
                      Expanded(
                        child: GlassPillButton(
                          label: _refreshing ? 'Refreshing…' : 'Test & Sync ↻',
                          icon: Icons.network_check_rounded,
                          minHeight: 44,
                          horizontalPadding: 12,
                          isPrimary: true,
                          onTap: _refreshManifest,
                        ),
                      ),
                      SizedBox(width: tokens.gutterSm),
                      GlassCircleButton(
                        size: 44,
                        icon: _hasAuthToken
                            ? Icons.key_rounded
                            : Icons.key_off_outlined,
                        semanticLabel: 'Configure Bearer Token',
                        onTap: () => _editAuthTokenDialog(src),
                      ),
                      SizedBox(width: tokens.gutterSm),
                      GlassCircleButton(
                        size: 44,
                        icon: Icons.copy_rounded,
                        semanticLabel: 'Copy Source URL',
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: src.url));
                          PrisvaToast.show(
                            context,
                            'Source URL copied',
                            icon: Icons.copy_rounded,
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          SizedBox(height: tokens.gutterXl),
          _sectionHeader(tokens, 'MEDIA CATEGORIES'),
          SizedBox(height: tokens.gutterSm),
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              side: BorderSide(color: tokens.borderHairline),
            ),
            child: Padding(
              padding: EdgeInsets.all(tokens.gutterMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Choose which catalogs query this backend:',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  SizedBox(height: tokens.gutterSm),
                  Row(
                    children: [
                      for (final cat in const [
                        ('movie', 'Movies', Icons.movie_outlined),
                        ('series', 'Series', Icons.tv_rounded),
                        ('anime', 'Anime', Icons.auto_awesome_outlined),
                      ])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: _categoryChip(
                              tokens,
                              label: cat.$2,
                              icon: cat.$3,
                              supported:
                                  src.types.isEmpty ||
                                  src.types.any(
                                    (t) => t.toLowerCase() == cat.$1,
                                  ),
                              selected: src.supportsTypeEnabled(cat.$1),
                              onTap: () {
                                final isSupported =
                                    src.types.isEmpty ||
                                    src.types.any(
                                      (t) => t.toLowerCase() == cat.$1,
                                    );
                                if (!isSupported) {
                                  PrisvaToast.show(
                                    context,
                                    '${cat.$2} is not declared in this manifest. Add it in backend .env and tap Test & Sync.',
                                    icon: Icons.info_outline_rounded,
                                  );
                                  return;
                                }
                                controller.toggleSourceCategory(
                                  src.id,
                                  cat.$1,
                                  !src.supportsTypeEnabled(cat.$1),
                                );
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          SizedBox(height: tokens.gutterXl),
          _sectionHeader(tokens, 'SOURCE PURPOSES'),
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
                  title: Text('Streaming Mirrors', style: tokens.titleCard),
                  subtitle: Text(
                    'WebView embed players & direct playback streams',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  value: src.enableStreaming,
                  onChanged: (v) =>
                      controller.toggleSourcePurpose(src.id, streaming: v),
                ),
                Divider(height: 1, color: tokens.borderHairline),
                SwitchListTile.adaptive(
                  title: Text(
                    'Direct Offline Downloads',
                    style: tokens.titleCard,
                  ),
                  subtitle: Text(
                    'Save .mp4, .mkv, or .m3u8 files inside Prisva Offline',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  value: src.enableDirectDownload,
                  onChanged: (v) =>
                      controller.toggleSourcePurpose(src.id, directDownload: v),
                ),
                Divider(height: 1, color: tokens.borderHairline),
                SwitchListTile.adaptive(
                  title: Text('Torrent Downloads', style: tokens.titleCard),
                  subtitle: Text(
                    'Download-only magnet links opened in external torrent apps',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  value: src.enableTorrents,
                  onChanged: (v) =>
                      controller.toggleSourcePurpose(src.id, torrents: v),
                ),
              ],
            ),
          ),

          if (catalog == null || catalog.isEmpty) ...[
            SizedBox(height: tokens.gutterXl),
            Material(
              color: tokens.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(tokens.radiusSheet),
                side: BorderSide(color: tokens.borderHairline),
              ),
              child: Padding(
                padding: EdgeInsets.all(tokens.gutterLg),
                child: Column(
                  children: [
                    Text(
                      src.kind == SourceKind.json
                          ? 'No v2.1 sub-source catalog discovered yet. Tap Test & Sync to load streaming, download, and torrent providers from this endpoint.'
                          : '${src.kind.name.toUpperCase()} sources act as a single direct endpoint.',
                      textAlign: TextAlign.center,
                      style: tokens.metaLabel.copyWith(
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            if (catalog.streaming.isNotEmpty) ...[
              SizedBox(height: tokens.gutterXl),
              _sectionHeader(
                tokens,
                'STREAMING SOURCES (${catalog.streaming.length})',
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
                    for (var i = 0; i < catalog.streaming.length; i++) ...[
                      if (i > 0)
                        Divider(height: 1, color: tokens.borderHairline),
                      Builder(
                        builder: (_) {
                          final item = catalog.streaming[i];
                          final enabled = !disabledSubs.contains(
                            item.id.toLowerCase(),
                          );
                          return SwitchListTile.adaptive(
                            title: Text(item.name, style: tokens.titleCard),
                            subtitle: Text(
                              '${item.format.toUpperCase()} · ${item.types.join(' / ')}',
                              style: tokens.metaLabel.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                            value: src.enableStreaming && enabled,
                            onChanged: src.enableStreaming
                                ? (v) => controller.toggleSubSource(
                                    src.id,
                                    item.id,
                                    v,
                                  )
                                : null,
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (catalog.directDownload.isNotEmpty) ...[
              SizedBox(height: tokens.gutterXl),
              _sectionHeader(
                tokens,
                'DIRECT DOWNLOAD SOURCES (${catalog.directDownload.length})',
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
                    for (var i = 0; i < catalog.directDownload.length; i++) ...[
                      if (i > 0)
                        Divider(height: 1, color: tokens.borderHairline),
                      Builder(
                        builder: (_) {
                          final item = catalog.directDownload[i];
                          final enabled = !disabledSubs.contains(
                            item.id.toLowerCase(),
                          );
                          final fmts = item.formats.isNotEmpty
                              ? item.formats
                                    .map((f) => f.toUpperCase())
                                    .join(' · ')
                              : item.format.toUpperCase();
                          return SwitchListTile.adaptive(
                            title: Text(item.name, style: tokens.titleCard),
                            subtitle: Text(
                              '$fmts · ${item.types.join(' / ')}',
                              style: tokens.metaLabel.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                            value: src.enableDirectDownload && enabled,
                            onChanged: src.enableDirectDownload
                                ? (v) => controller.toggleSubSource(
                                    src.id,
                                    item.id,
                                    v,
                                  )
                                : null,
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (catalog.torrent.isNotEmpty) ...[
              SizedBox(height: tokens.gutterXl),
              _sectionHeader(tokens, 'TORRENT PROVIDERS (DOWNLOAD ONLY)'),
              SizedBox(height: tokens.gutterSm),
              Material(
                color: tokens.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(tokens.radiusSheet),
                  side: BorderSide(color: tokens.borderHairline),
                ),
                child: Padding(
                  padding: EdgeInsets.all(tokens.gutterMd),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GlassContainer(
                        borderRadius: BorderRadius.circular(tokens.radiusPill),
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          children: [
                            for (final tab in const [
                              ('movie', 'Movies'),
                              ('series', 'Series'),
                              ('anime', 'Anime'),
                            ])
                              Expanded(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () =>
                                      setState(() => _torrentCategory = tab.$1),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    constraints: const BoxConstraints(
                                      minHeight: 34,
                                    ),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: _torrentCategory == tab.$1
                                          ? tokens.accentPrimary
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(
                                        tokens.radiusPill,
                                      ),
                                    ),
                                    child: Text(
                                      tab.$2,
                                      style: tokens.badgeMicro.copyWith(
                                        color: _torrentCategory == tab.$1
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
                      SizedBox(height: tokens.gutterSm),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          TextButton(
                            onPressed: src.enableTorrents
                                ? () => controller.setProvidersForCategory(
                                    src.id,
                                    _torrentCategory,
                                    enableAll: true,
                                  )
                                : null,
                            child: const Text('Enable All'),
                          ),
                          TextButton(
                            onPressed: src.enableTorrents
                                ? () => controller.setProvidersForCategory(
                                    src.id,
                                    _torrentCategory,
                                    enableAll: true,
                                    resetToDefaults: true,
                                  )
                                : null,
                            child: const Text('Recommended'),
                          ),
                          TextButton(
                            onPressed: src.enableTorrents
                                ? () => controller.setProvidersForCategory(
                                    src.id,
                                    _torrentCategory,
                                    enableAll: false,
                                  )
                                : null,
                            child: const Text('Disable All'),
                          ),
                        ],
                      ),
                      SizedBox(height: tokens.gutterXs),
                      Builder(
                        builder: (_) {
                          final providers = [
                            for (final idx in catalog.torrent)
                              ...(idx.providersByType[_torrentCategory] ??
                                  const <TorrentProviderDef>[]),
                          ];
                          if (providers.isEmpty) {
                            return Text(
                              'No per-provider breakdown exposed for $_torrentCategory.',
                              style: tokens.metaLabel.copyWith(
                                color: tokens.textSecondary,
                              ),
                            );
                          }
                          return Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: providers.map((p) {
                              final active =
                                  src.enableTorrents &&
                                  !disabledProvs.contains(p.id.toLowerCase());
                              return GestureDetector(
                                onTap: src.enableTorrents
                                    ? () {
                                        HapticFeedback.selectionClick();
                                        controller.toggleProvider(
                                          src.id,
                                          p.id,
                                          !active,
                                        );
                                      }
                                    : null,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? tokens.accentPrimary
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
                                  child: Text(
                                    p.name,
                                    style: tokens.badgeMicro.copyWith(
                                      color: active
                                          ? tokens.onAccent
                                          : tokens.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],

          SizedBox(height: tokens.gutterXl),
          _sectionHeader(tokens, 'SUPPORTED FORMATS & WORKFLOW'),
          SizedBox(height: tokens.gutterSm),
          Material(
            color: tokens.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusSheet),
              side: BorderSide(color: tokens.borderHairline),
            ),
            child: Padding(
              padding: EdgeInsets.all(tokens.gutterLg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• Streaming (Play): WebView embeds + direct .m3u8 / .mp4 / .mkv mirrors.',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  SizedBox(height: tokens.gutterXs),
                  Text(
                    '• Direct Download (Offline Tab): Sources with canDownload: true (.mp4, .mkv, .m3u8).',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                  SizedBox(height: tokens.gutterXs),
                  Text(
                    '• Torrent Download (External App): magnet: links hand off to Flud / LibreTorrent or copy in 1 tap.',
                    style: tokens.metaLabel.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatCapabilitySummary(SourcePluginConfig src) {
    final typesLabel = src.types.isEmpty
        ? 'All types'
        : src.types.map((t) => t[0].toUpperCase() + t.substring(1)).join(', ');
    final catalog = src.discoveredCatalog;
    if (catalog == null || catalog.isEmpty) {
      return 'Catalog: $typesLabel';
    }
    return 'Catalog: $typesLabel · '
        '${catalog.streaming.length} Stream · '
        '${catalog.directDownload.length} DL · '
        '${catalog.torrent.length} Torrent';
  }

  Widget _sectionHeader(PrisvaTokens tokens, String title) {
    return Text(
      title,
      style: tokens.badgeMicro.copyWith(
        color: tokens.textSecondary,
        letterSpacing: 0.7,
      ),
    );
  }

  Widget _categoryChip(
    PrisvaTokens tokens, {
    required String label,
    required IconData icon,
    bool supported = true,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final isActive = supported && selected;
    final foreground = !supported
        ? tokens.textMuted.withValues(alpha: 0.5)
        : (isActive ? tokens.accentPrimary : tokens.textSecondary);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: isActive
              ? tokens.accentPrimary.withValues(alpha: 0.16)
              : tokens.surfaceElevated.withValues(
                  alpha: supported ? 1.0 : 0.45,
                ),
          borderRadius: BorderRadius.circular(tokens.radiusCard),
          border: Border.all(
            color: isActive
                ? tokens.accentPrimary
                : tokens.borderHairline.withValues(
                    alpha: supported ? 1.0 : 0.4,
                  ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: foreground),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.badgeMicro.copyWith(
                  color: selected ? tokens.accentPrimary : tokens.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BearerTokenDialog extends StatefulWidget {
  const _BearerTokenDialog();

  @override
  State<_BearerTokenDialog> createState() => _BearerTokenDialogState();
}

class _BearerTokenDialogState extends State<_BearerTokenDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return AlertDialog(
      backgroundColor: tokens.surfaceElevated,
      title: Text('Bearer Token / Gateway Secret', style: tokens.titleSection),
      content: TextField(
        controller: _controller,
        obscureText: true,
        style: tokens.bodyPrimary,
        decoration: const InputDecoration(
          labelText: 'Bearer Token (leave blank to clear)',
          hintText: 'Stored encrypted in Android Keystore',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Save & Sync'),
        ),
      ],
    );
  }
}
