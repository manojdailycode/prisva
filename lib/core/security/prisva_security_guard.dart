import 'package:prisva_app/core/security/ip_cidr_guard.dart';

/// Defense-in-depth input, URL, secret, and payload sanitizer for Prisva.
class PrisvaSecurityGuard {
  PrisvaSecurityGuard._();

  static final RegExp _v3KeyRegex = RegExp(r'^[a-fA-F0-9]{32}$');
  static final RegExp _v4JwtRegex = RegExp(
    r'^[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}$',
  );
  static final RegExp _youtubeIdRegex = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static final RegExp _secretQueryRegex = RegExp(
    r'([?&/\s"\x27])(api[-_]?key|apikey|x-api-key|access_token|refresh_token|token|key|secret|password|passwd|auth|authorization|signature|sig|session|session_id)=([^&\s"\x27]+)',
    caseSensitive: false,
  );
  static final RegExp _bareSecretParamRegex = RegExp(
    r'^(api[-_]?key|apikey|x-api-key|access_token|refresh_token|token|key|secret|password|passwd|auth|authorization|signature|sig|session|session_id)=([^&\s]+)',
    caseSensitive: false,
  );
  static final RegExp _headerSecretRegex = RegExp(
    r'\b(Authorization|Proxy-Authorization|X-Api-Key|X-Emby-Token|X-Plex-Token|Cookie|Set-Cookie)\s*:\s*([^\r\n,;]+)',
    caseSensitive: false,
  );
  static final RegExp _bearerRegex = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );
  static final RegExp _compactJwtRegex = RegExp(
    r'\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b',
  );
  static final RegExp _htmlTagRegex = RegExp(r'<[^>]*>');
  static final RegExp _controlCharsRegex = RegExp(r'[\x00-\x08\x0B-\x1F\x7F]');

  /// Multi-label public suffixes (ccTLD second-levels & shared app hosting platforms)
  /// that must never be treated as a shared registrable parent domain.
  static const Set<String> _multiLabelPublicSuffixes = {
    'co.uk',
    'org.uk',
    'gov.uk',
    'ac.uk',
    'me.uk',
    'net.uk',
    'com.au',
    'net.au',
    'org.au',
    'edu.au',
    'co.jp',
    'ne.jp',
    'or.jp',
    'ac.jp',
    'co.in',
    'net.in',
    'org.in',
    'gov.in',
    'com.br',
    'net.br',
    'org.br',
    'com.mx',
    'co.kr',
    'com.tw',
    'com.hk',
    'com.sg',
    'co.nz',
    'co.za',
    'com.tr',
    'com.ar',
    'com.cn',
    'net.cn',
    'org.cn',
    'workers.dev',
    'pages.dev',
    'github.io',
    'gitlab.io',
    'netlify.app',
    'vercel.app',
    'herokuapp.com',
    'onrender.com',
    'cloudfront.net',
    'blogspot.com',
    'appspot.com',
  };

  /// Validates an external HTTPS endpoint or opt-in LAN media server URL.
  static Uri? validateExternalUrl(
    String rawUrl, {
    bool allowLocalNetwork = false,
  }) {
    return _validateNetworkUri(
      rawUrl,
      allowLocalNetwork: allowLocalNetwork,
      allowLocalFile: false,
    );
  }

  /// Validates a remote media stream, subtitle, or poster URL (`https://` public
  /// by default; RFC1918/ULA LAN `http://`/`https://` requires [allowLocalNetwork],
  /// and `file://` requires [allowLocalFile]).
  static Uri? validateMediaUri(
    String rawUrl, {
    bool allowLocalFile = false,
    bool allowLocalNetwork = false,
  }) {
    return _validateNetworkUri(
      rawUrl,
      allowLocalNetwork: allowLocalNetwork,
      allowLocalFile: allowLocalFile,
    );
  }

  static Uri? _validateNetworkUri(
    String rawUrl, {
    required bool allowLocalNetwork,
    required bool allowLocalFile,
  }) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty || trimmed.length > 2048) return null;
    if (_controlCharsRegex.hasMatch(trimmed)) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme) return null;

    final scheme = uri.scheme.toLowerCase();
    if (allowLocalFile && scheme == 'file') {
      if (trimmed.contains('..')) return null;
      return uri;
    }

    if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    if (scheme != 'https' && scheme != 'http') return null;

    final hostClass = IpCidrGuard.classifyHost(uri.host);
    if (hostClass == IpNetworkClass.alwaysBlocked) return null;

    if (hostClass == IpNetworkClass.privateLan) {
      return allowLocalNetwork ? uri : null;
    }

    // Globally routable public targets must always use HTTPS.
    return scheme == 'https' ? uri : null;
  }

  /// Checks whether two HTTP origins match cleanly (`scheme`, `host`, effective port).
  static bool isSameOrigin(Uri a, Uri b) {
    final portA = a.hasPort ? a.port : (a.scheme == 'https' ? 443 : 80);
    final portB = b.hasPort ? b.port : (b.scheme == 'https' ? 443 : 80);
    return a.scheme.toLowerCase() == b.scheme.toLowerCase() &&
        a.host.toLowerCase() == b.host.toLowerCase() &&
        portA == portB;
  }

  /// Public-suffix-aware same-site domain check so `video.example.co.uk` allows
  /// `cdn.example.co.uk` while rejecting `evil.co.uk` or `other.workers.dev`.
  static bool isSameRegistrableDomainOrSubdomain(
    String candidateHost,
    String allowedHost,
  ) {
    final cand = _normalizeHost(candidateHost);
    final allowed = _normalizeHost(allowedHost);
    if (cand.isEmpty || allowed.isEmpty) return false;
    if (cand == allowed || cand.endsWith('.$allowed')) return true;

    final candRoot = registrableDomain(cand);
    final allowedRoot = registrableDomain(allowed);
    if (candRoot == null || allowedRoot == null) return false;
    return candRoot == allowedRoot;
  }

  /// Extracts eTLD+1 when a host has a valid registrable domain; returns `null` for
  /// bare IP addresses, single-label hosts, or bare public suffixes (`co.uk`, `workers.dev`).
  static String? registrableDomain(String rawHost) {
    final host = _normalizeHost(rawHost);
    if (host.isEmpty || host.contains(':')) return null;
    final parts = host.split('.').where((p) => p.isNotEmpty).toList();
    if (parts.length < 2) return null;
    if (parts.every((p) => RegExp(r'^\d+$').hasMatch(p))) return null;

    if (parts.length >= 2) {
      final lastTwo = '${parts[parts.length - 2]}.${parts[parts.length - 1]}';
      if (_multiLabelPublicSuffixes.contains(lastTwo)) {
        if (parts.length == 2) return null; // Bare public suffix itself.
        return '${parts[parts.length - 3]}.$lastTwo';
      }
    }
    return '${parts[parts.length - 2]}.${parts[parts.length - 1]}';
  }

  static String _normalizeHost(String raw) {
    var h = raw.trim().toLowerCase();
    while (h.endsWith('.')) {
      h = h.substring(0, h.length - 1);
    }
    return h;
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

  /// Redacts API keys, auth headers, signatures, cookies, and JWTs before writing logs.
  static String redactSecrets(String input) {
    return input
        .replaceAllMapped(
          _bareSecretParamRegex,
          (m) => '${m.group(1)}=[REDACTED]',
        )
        .replaceAllMapped(
          _secretQueryRegex,
          (m) => '${m.group(1)}${m.group(2)}=[REDACTED]',
        )
        .replaceAllMapped(
          _headerSecretRegex,
          (m) => '${m.group(1)}: [REDACTED]',
        )
        .replaceAll(_bearerRegex, 'Bearer [REDACTED]')
        .replaceAll(_compactJwtRegex, '[REDACTED_JWT]');
  }

  /// Ensures backup or downloaded filenames cannot traverse parent directories.
  static String sanitizeFileName(String raw) {
    final stripped = raw
        .replaceAll('..', '')
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .trim();
    return stripped.isEmpty ? 'prisva_backup' : stripped;
  }
}
