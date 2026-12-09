part of 'external_source_resolver.dart';

/// Pure response parsers for Prisva JSON v2, Stremio addons, M3U playlists,
/// and declarative JS extension descriptors.
List<StreamCandidate> _parseJsonStreamsPayload({
  required dynamic data,
  required SourcePluginConfig source,
  required int latencyMs,
}) {
  final rawList = data is Map<String, dynamic>
      ? (data['streams'] as List<dynamic>? ?? const <dynamic>[])
      : (data is List<dynamic> ? data : const <dynamic>[]);

  final results = <StreamCandidate>[];
  for (var i = 0; i < rawList.length; i++) {
    final entry = rawList[i];
    if (entry is! Map) continue;
    final rawUrl = entry['url']?.toString() ?? '';
    final rawExternalUrl = entry['externalUrl']?.toString() ?? '';
    final rawYtId = entry['ytId']?.toString().trim() ?? '';
    final rawInfoHash = entry['infoHash']?.toString().trim() ?? '';
    final hints = entry['behaviorHints'] is Map
        ? entry['behaviorHints'] as Map
        : const <dynamic, dynamic>{};
    final hintFilename = hints['filename']?.toString();

    final magnetFromUrl = PrisvaSecurityGuard.validateMagnetUri(rawUrl);
    final magnetFromHash =
        magnetFromUrl == null &&
            RegExp(r'^(?:[A-Fa-f0-9]{40}|[A-Za-z2-7]{32})$')
                .hasMatch(rawInfoHash)
        ? PrisvaSecurityGuard.validateMagnetUri(
            'magnet:?xt=urn:btih:$rawInfoHash',
          )
        : null;
    final magnetUri = magnetFromUrl ?? magnetFromHash;
    Uri? safeUri = magnetUri == null
        ? PrisvaSecurityGuard.validateMediaUri(
            rawUrl,
            allowLocalNetwork: source.allowLocalNetwork,
          )
        : null;
    var forcedExternalEmbed = false;
    if (magnetUri == null && safeUri == null && rawExternalUrl.isNotEmpty) {
      safeUri = PrisvaSecurityGuard.validateMediaUri(
        rawExternalUrl,
        allowLocalNetwork: source.allowLocalNetwork,
      );
      forcedExternalEmbed = safeUri != null;
    } else if (magnetUri == null &&
        safeUri == null &&
        PrisvaSecurityGuard.sanitizeYouTubeId(rawYtId) != null) {
      final canonicalYt = PrisvaSecurityGuard.sanitizeYouTubeId(rawYtId)!;
      safeUri = Uri.tryParse('https://www.youtube.com/watch?v=$canonicalYt');
      forcedExternalEmbed = safeUri != null;
    }
    if (magnetUri == null && safeUri == null) continue;

    final resolvedUrl = (magnetUri ?? safeUri!).toString();
    final rawPrimaryLabel =
        entry['label'] ??
        entry['title'] ??
        entry['description'] ??
        entry['name'];
    final normalizedLabelSource =
        (rawPrimaryLabel ?? '${source.name} Stream ${i + 1}')
            .toString()
            .replaceAll(RegExp(r'\s*\r?\n\s*'), ' · ');
    final label = PrisvaSecurityGuard.sanitizeText(
      normalizedLabelSource,
      maxLength: 80,
    );
    final rawExplicitQuality = entry['quality']?.toString().trim();
    final inferredQuality = _inferQualityFromMetaText(
      '$label ${entry['name'] ?? ''} ${entry['description'] ?? ''} ${hintFilename ?? ''}',
    );
    final quality = PrisvaSecurityGuard.sanitizeText(
      (rawExplicitQuality != null && rawExplicitQuality.isNotEmpty)
          ? rawExplicitQuality
          : inferredQuality,
      maxLength: 24,
    );
    final format = magnetUri != null
        ? 'magnet'
        : (forcedExternalEmbed
              ? 'embed'
              : PrisvaSecurityGuard.sanitizeText(
                  entry['format']?.toString() ??
                      _inferFormatFromMediaUri(
                        safeUri!,
                        fallbackFilename: hintFilename,
                      ),
                  maxLength: 16,
                ).toLowerCase());
    final parsedEntryLangs = (entry['audioLanguages'] is List)
        ? (entry['audioLanguages'] as List)
              .map(
                (e) => PrisvaSecurityGuard.sanitizeText(
                  e.toString(),
                  maxLength: 24,
                ),
              )
              .where((s) => s.isNotEmpty)
              .toList()
        : const <String>[];
    final audioLanguages = parsedEntryLangs.isNotEmpty
        ? parsedEntryLangs
        : _extractLanguagesFromMeta(
            '${entry['title'] ?? ''} ${entry['description'] ?? ''} ${entry['name'] ?? ''}',
          );
    final rawSeeders = entry['seeders'];
    final seeders = rawSeeders is num
        ? rawSeeders.toInt()
        : _extractSeedersFromMeta(
            '${entry['title'] ?? ''} ${entry['description'] ?? ''}',
          );
    final rawProvider = entry['provider']?.toString().trim() ?? '';
    final providerName = rawProvider.isNotEmpty
        ? PrisvaSecurityGuard.sanitizeText(rawProvider, maxLength: 32)
        : _extractProviderFromMeta(
            '${entry['title'] ?? ''} ${entry['description'] ?? ''}',
          );
    final rawSize = entry['sizeBytes'] ?? hints['videoSize'];
    final sizeBytes = rawSize is num ? rawSize.toInt() : null;
    final canDownload =
        magnetUri == null &&
        format != 'embed' &&
        (entry['canDownload'] as bool? ?? true);

    final safeHeaders = <String, String>{};
    void mergeHeaders(dynamic rawMap) {
      if (rawMap is! Map) return;
      for (final pair in rawMap.entries) {
        final k = pair.key.toString().trim();
        final v = pair.value.toString().trim();
        if (k.isNotEmpty &&
            v.isNotEmpty &&
            k.toLowerCase() != 'cookie' &&
            k.toLowerCase() != 'set-cookie') {
          safeHeaders[k] = PrisvaSecurityGuard.sanitizeText(v, maxLength: 512);
        }
      }
    }

    mergeHeaders(entry['headers']);
    if (hints['proxyHeaders'] is Map) {
      mergeHeaders((hints['proxyHeaders'] as Map)['request']);
    }

    final subs = <SubtitleOption>[];
    if (entry['subtitles'] is List) {
      final rawSubs = entry['subtitles'] as List;
      for (var j = 0; j < rawSubs.length; j++) {
        final sub = rawSubs[j];
        if (sub is! Map) continue;
        final subUri = PrisvaSecurityGuard.validateMediaUri(
          sub['url']?.toString() ?? '',
          allowLocalNetwork: source.allowLocalNetwork,
        );
        if (subUri == null) continue;
        subs.add(
          SubtitleOption(
            id: 'sub-${source.id}-$i-$j',
            label: PrisvaSecurityGuard.sanitizeText(
              sub['label']?.toString() ?? sub['lang']?.toString() ?? 'Sub',
              maxLength: 40,
            ),
            languageCode: PrisvaSecurityGuard.sanitizeText(
              sub['lang']?.toString() ?? 'und',
              maxLength: 12,
            ),
            url: subUri.toString(),
          ),
        );
      }
    }

    results.add(
      StreamCandidate(
        id: entry['id']?.toString().trim().isNotEmpty == true
            ? entry['id'].toString().trim()
            : '${source.id}-$i',
        sourceName: source.name,
        label: label.isEmpty ? '${source.name} · Auto' : label,
        url: resolvedUrl,
        quality: quality.isEmpty ? 'Auto' : quality,
        format: format.isEmpty ? 'm3u8' : format,
        latencyMs: latencyMs,
        headers: safeHeaders,
        subtitles: subs,
        canDownload: canDownload,
        isMagnet: magnetUri != null,
        sizeBytes: sizeBytes,
        audioLanguages: audioLanguages,
        seeders: seeders,
        providerName: providerName,
        purpose: entry['purpose']?.toString().trim().toLowerCase(),
        allowLocalNetwork: source.allowLocalNetwork,
      ),
    );
  }
  return results;
}

int? _extractSeedersFromMeta(String text) {
  final match = RegExp(r'👤\s*(\d+)').firstMatch(text);
  return match != null ? int.tryParse(match.group(1)!) : null;
}

String? _extractProviderFromMeta(String text) {
  final match = RegExp(r'⚙️\s*([^\r\n]+)').firstMatch(text);
  if (match == null) return null;
  final clean = PrisvaSecurityGuard.sanitizeText(
    match.group(1)!,
    maxLength: 32,
  );
  return clean.isEmpty ? null : clean;
}

List<String> _extractLanguagesFromMeta(String text) {
  if (text.isEmpty) return const [];
  final out = <String>[];
  void add(String code) {
    if (!out.contains(code)) out.add(code);
  }

  const flagMap = <String, String>{
    '🇬🇧': 'EN',
    '🇺🇸': 'EN',
    '🇮🇳': 'HI',
    '🇯🇵': 'JP',
    '🇫🇷': 'FR',
    '🇪🇸': 'ES',
    '🇲🇽': 'ES',
    '🇵🇹': 'PT',
    '🇧🇷': 'PT',
    '🇮🇹': 'IT',
    '🇷🇺': 'RU',
    '🇵🇱': 'PL',
    '🇩🇪': 'DE',
    '🇰🇷': 'KO',
    '🇨🇳': 'ZH',
  };
  for (final e in flagMap.entries) {
    if (text.contains(e.key)) add(e.value);
  }
  final lower = text.toLowerCase();
  if (lower.contains('dual audio')) {
    add('Dual Audio');
  } else if (lower.contains('multi audio')) {
    add('Multi');
  }
  if (RegExp(r'\bhindi\b', caseSensitive: false).hasMatch(lower)) {
    add('HI');
  }
  return out;
}

List<StreamCandidate> _parseM3uPlaylistText({
  required String rawText,
  required SourcePluginConfig source,
  required String queryTitle,
  required int latencyMs,
}) {
  final lines = rawText.split(RegExp(r'\r?\n'));
  final allEntries = <_M3uEntry>[];
  String? pendingTitle;

  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTINF')) {
      final commaIdx = line.lastIndexOf(',');
      if (commaIdx >= 0 && commaIdx < line.length - 1) {
        pendingTitle = PrisvaSecurityGuard.sanitizeText(
          line.substring(commaIdx + 1),
          maxLength: 80,
        );
      }
      continue;
    }
    if (line.startsWith('#')) continue;

    final safeUri = PrisvaSecurityGuard.validateMediaUri(
      line,
      allowLocalNetwork: source.allowLocalNetwork,
    );
    if (safeUri == null) {
      pendingTitle = null;
      continue;
    }

    allEntries.add(
      _M3uEntry(
        title: (pendingTitle != null && pendingTitle.isNotEmpty)
            ? pendingTitle
            : '${source.name} Stream ${allEntries.length + 1}',
        uri: safeUri,
      ),
    );
    pendingTitle = null;
  }

  if (allEntries.isEmpty) return const [];

  final tokens = queryTitle
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.length >= 3)
      .toList();

  final scored = allEntries.map((entry) {
    final lower = entry.title.toLowerCase();
    var score = 0;
    for (final tok in tokens) {
      if (lower.contains(tok)) score += 1;
    }
    return (entry: entry, score: score);
  }).toList()..sort((a, b) => b.score.compareTo(a.score));

  return scored.take(12).toList().asMap().entries.map((pair) {
    final idx = pair.key;
    final entry = pair.value.entry;
    return StreamCandidate(
      id: '${source.id}-m3u-$idx',
      sourceName: source.name,
      label: entry.title,
      url: entry.uri.toString(),
      quality: 'Playlist',
      format: _inferFormatFromMediaUri(entry.uri),
      latencyMs: latencyMs,
      allowLocalNetwork: source.allowLocalNetwork,
    );
  }).toList();
}

List<StreamCandidate> _evaluateDeclarativeJsScript({
  required String scriptText,
  required SourcePluginConfig source,
  required StreamResolutionQuery query,
  required int latencyMs,
}) {
  if (!scriptText.contains('getStreams')) return const [];

  final baseMatch = RegExp(
    r'''(?:const|let|var)\s+baseUrl\s*=\s*["']([^"']*)["']''',
  ).firstMatch(scriptText);
  final extraMatch = RegExp(
    r'''(?:const|let|var)\s+extraQuery\s*=\s*["']([^"']*)["']''',
  ).firstMatch(scriptText);

  final baseUrl = (baseMatch?.group(1) ?? '').trim().replaceAll(
    RegExp(r'/+$'),
    '',
  );
  final extraQuery = (extraMatch?.group(1) ?? '').trim();

  if (baseUrl.isNotEmpty) {
    String path = '';
    if (query.item.type == MediaType.anime && query.item.anilistId != null) {
      path = '/anilist/${query.item.anilistId}/${query.episode}';
    } else if (query.item.type == MediaType.series &&
        query.item.tmdbId != null) {
      path = '/tv/${query.item.tmdbId}/${query.season}/${query.episode}';
    } else if (query.item.tmdbId != null) {
      path = '/movie/${query.item.tmdbId}';
    }
    if (path.isNotEmpty) {
      var full = '$baseUrl$path';
      if (extraQuery.isNotEmpty) {
        full = '$full?$extraQuery';
      }
      if (query.item.type == MediaType.anime && query.isDub) {
        full = full.contains('?') ? '$full&dub=1' : '$full?dub=1';
      }
      final safeUri = PrisvaSecurityGuard.validateMediaUri(
        full,
        allowLocalNetwork: source.allowLocalNetwork,
      );
      if (safeUri != null) {
        return [
          StreamCandidate(
            id: '${source.id}-js-embed',
            sourceName: source.name,
            label: '${source.name} · JS Extension',
            url: safeUri.toString(),
            quality: 'Auto',
            format: 'embed',
            latencyMs: latencyMs,
            allowLocalNetwork: source.allowLocalNetwork,
          ),
        ];
      }
    }
  }

  final urlMatch = RegExp(r'''url\s*:\s*["'](https://[^"']+)["']''')
      .firstMatch(scriptText);
  if (urlMatch != null) {
    final safeUri = PrisvaSecurityGuard.validateMediaUri(
      urlMatch.group(1)!,
      allowLocalNetwork: source.allowLocalNetwork,
    );
    if (safeUri != null) {
      return [
        StreamCandidate(
          id: '${source.id}-js-direct',
          sourceName: source.name,
          label: '${source.name} · JS Stream',
          url: safeUri.toString(),
          quality: 'Auto',
          format: _inferFormatFromMediaUri(safeUri),
          latencyMs: latencyMs,
          allowLocalNetwork: source.allowLocalNetwork,
        ),
      ];
    }
  }

  return const [];
}

String _inferFormatFromMediaUri(Uri uri, {String? fallbackFilename}) {
  final path = uri.path.toLowerCase();
  final filename = (fallbackFilename ?? '').toLowerCase();
  for (final candidate in [path, filename]) {
    if (candidate.endsWith('.m3u8')) return 'm3u8';
    if (candidate.endsWith('.mp4')) return 'mp4';
    if (candidate.endsWith('.mkv')) return 'mkv';
    if (candidate.endsWith('.mpd')) return 'mpd';
  }
  if (path.contains('/embed/')) return 'embed';
  return 'm3u8';
}

String _inferQualityFromMetaText(String text) {
  final lower = text.toLowerCase();
  if (lower.contains('2160p') || lower.contains('4k')) return '4K';
  if (lower.contains('1080p')) return '1080p';
  if (lower.contains('720p')) return '720p';
  if (lower.contains('480p')) return '480p';
  return 'Auto';
}
