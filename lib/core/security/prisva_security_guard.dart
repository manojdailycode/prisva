/// Defense-in-depth input, URL, secret, and payload sanitizer for Prisva.
class PrisvaSecurityGuard {
  PrisvaSecurityGuard._();

  static final RegExp _v3KeyRegex = RegExp(r'^[a-fA-F0-9]{32}$');
  static final RegExp _v4JwtRegex = RegExp(
    r'^[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}$',
  );
  static final RegExp _youtubeIdRegex = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static final RegExp _secretQueryRegex = RegExp(
    r'(api_key|token|key|secret|password)=([^&\s]+)',
    caseSensitive: false,
  );
  static final RegExp _bearerRegex = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );
  static final RegExp _htmlTagRegex = RegExp(r'<[^>]*>');
  static final RegExp _controlCharsRegex = RegExp(r'[\x00-\x08\x0B-\x1F\x7F]');

  /// Validates an external HTTPS endpoint or opt-in LAN media server URL.
  static Uri? validateExternalUrl(
    String rawUrl, {
    bool allowLocalNetwork = false,
  }) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty || trimmed.length > 2048) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;

    // Never accept embedded credentials in URLs.
    if (uri.userInfo.isNotEmpty) return null;

    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();

    // Cloud metadata & loopback are always blocked for untrusted remote endpoints.
    if (_isCloudMetadataHost(host)) return null;

    if (scheme == 'https') {
      if (!allowLocalNetwork && _isPrivateOrLoopbackHost(host)) {
        return null;
      }
      return uri;
    }

    if (scheme == 'http' && allowLocalNetwork) {
      if (_isLanOrLocalhost(host)) {
        return uri;
      }
    }

    return null;
  }

  /// Validates a remote media stream or poster URL (`https://` only, or `file://` for local media).
  static Uri? validateMediaUri(
    String rawUrl, {
    bool allowLocalFile = false,
    bool allowHttpStream = false,
  }) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty || trimmed.length > 2048) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return null;

    final scheme = uri.scheme.toLowerCase();
    if (allowLocalFile && scheme == 'file') {
      if (trimmed.contains('..')) return null;
      return uri;
    }
    if (scheme == 'https') {
      return _isCloudMetadataHost(uri.host.toLowerCase()) ? null : uri;
    }
    if (allowHttpStream && scheme == 'http') {
      final host = uri.host.toLowerCase();
      if (_isCloudMetadataHost(host) || host.isEmpty) return null;
      return uri;
    }
    return null;
  }

  /// Validates an explicit `magnet:?xt=urn:btih:...` URI for external torrent handoff only.
  static Uri? validateMagnetUri(String raw) {
    final trimmed = raw.replaceAll(_controlCharsRegex, '').trim();
    if (trimmed.isEmpty || trimmed.length > 4096) return null;
    if (!trimmed.toLowerCase().startsWith('magnet:?')) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme.toLowerCase() != 'magnet') return null;
    final xt = (uri.queryParameters['xt'] ?? '').trim();
    final validHash = RegExp(
      r'^urn:(?:btih:(?:[A-Fa-f0-9]{40}|[A-Za-z2-7]{32})|btmh:1220[A-Fa-f0-9]{64})$',
    ).hasMatch(xt);
    return validHash ? uri : null;
  }

  /// Validates a TMDB v3 32-hex API key or v4 JWT read-access token.
  static bool isValidTmdbCredential(String raw) {
    final trimmed = raw.trim();
    return _v3KeyRegex.hasMatch(trimmed) ||
        (_v4JwtRegex.hasMatch(trimmed) && trimmed.length >= 60);
  }

  static bool isTmdbV4Token(String raw) {
    final trimmed = raw.trim();
    return _v4JwtRegex.hasMatch(trimmed) && trimmed.length >= 60;
  }

  /// Extracts a strictly validated 11-character YouTube video ID.
  static String? sanitizeYouTubeId(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (_youtubeIdRegex.hasMatch(trimmed)) return trimmed;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (host == 'youtu.be' && uri.pathSegments.isNotEmpty) {
      final id = uri.pathSegments.first;
      return _youtubeIdRegex.hasMatch(id) ? id : null;
    }
    if (host.endsWith('youtube.com')) {
      final v = uri.queryParameters['v'];
      if (v != null && _youtubeIdRegex.hasMatch(v)) return v;
      if (uri.pathSegments.length >= 2 && uri.pathSegments.first == 'embed') {
        final id = uri.pathSegments[1];
        return _youtubeIdRegex.hasMatch(id) ? id : null;
      }
    }
    return null;
  }

  /// Strips HTML/script markup and control characters from external API text.
  static String sanitizeText(String raw, {int maxLength = 2000}) {
    var cleaned = raw
        .replaceAll(_controlCharsRegex, '')
        .replaceAll(
          RegExp(r'<script[^>]*>.*?</script>', caseSensitive: false),
          '',
        )
        .replaceAll(_htmlTagRegex, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.length > maxLength) {
      cleaned = '${cleaned.substring(0, maxLength - 1)}…';
    }
    return cleaned;
  }

  /// Redacts API keys & bearer tokens before writing diagnostic logs.
  static String redactSecrets(String input) {
    return input
        .replaceAllMapped(_secretQueryRegex, (m) => '${m.group(1)}=[REDACTED]')
        .replaceAll(_bearerRegex, 'Bearer [REDACTED]');
  }

  /// Ensures backup or downloaded filenames cannot traverse parent directories.
  static String sanitizeFileName(String raw) {
    final stripped = raw
        .replaceAll('..', '')
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .trim();
    return stripped.isEmpty ? 'prisva_backup' : stripped;
  }

  static bool _isCloudMetadataHost(String host) {
    return host == '169.254.169.254' ||
        host == 'metadata.google.internal' ||
        host == 'metadata' ||
        host.startsWith('169.254.');
  }

  static bool _isPrivateOrLoopbackHost(String host) {
    return _isLanOrLocalhost(host) || _isCloudMetadataHost(host);
  }

  static bool _isLanOrLocalhost(String host) {
    if (host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '0.0.0.0' ||
        host == '::1' ||
        host.endsWith('.local')) {
      return true;
    }
    if (host.startsWith('10.') ||
        host.startsWith('127.') ||
        host.startsWith('192.168.')) {
      return true;
    }
    final match172 = RegExp(r'^172\.(\d+)\.').firstMatch(host);
    if (match172 != null) {
      final octet = int.tryParse(match172.group(1) ?? '') ?? 0;
      if (octet >= 16 && octet <= 31) return true;
    }
    return false;
  }
}
