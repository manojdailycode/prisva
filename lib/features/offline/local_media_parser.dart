/// Parsed Infuse-style clean title, year, category, and codec metadata
/// extracted from noisy local video filenames (`.mkv`, `.mp4`, `.mov`, etc.).
class ParsedLocalMediaMetadata {
  const ParsedLocalMediaMetadata({
    required this.cleanTitle,
    required this.codecBadge,
    required this.category,
    this.year,
  });

  final String cleanTitle;
  final String codecBadge;
  final String category;
  final int? year;
}

class LocalMediaParser {
  static final RegExp _extRegex = RegExp(
    r'\.(mkv|mp4|mov|avi|webm|m4v|ts)$',
    caseSensitive: false,
  );
  static final RegExp _urlPrefixRegex = RegExp(
    r'^(?:www\.[a-z0-9.-]+\.[a-z]{2,}|[a-z0-9.-]+\.(?:show|org|net|com|in|to|pw|cc|io|me|tv))\s*[-_–—|]+\s*',
    caseSensitive: false,
  );
  static final RegExp _leadingBracketGroupRegex = RegExp(
    r'^(?:\[[^\]]+\]\s*)+',
  );
  static final RegExp _yearRegex = RegExp(
    r'(?:\(|\[|\b)(19\d{2}|20[0-3]\d)(?:\)|\]|\b)',
  );
  static final RegExp _animePattern = RegExp(
    r'(\[subsplease\]|\[erai-raws\]|\[horriblesubs\]|\[judas\]|\[ember\]|\bep(?:isode)?\s*\d{1,3}\b|\s-\s\d{2,3}\b|\bdual[\s._-]?audio\b)',
    caseSensitive: false,
  );
  static final RegExp _seriesPattern = RegExp(
    r'\bS\d{1,2}E\d{1,3}\b',
    caseSensitive: false,
  );

  static ParsedLocalMediaMetadata parse(String rawFileName) {
    final containerMatch = _extRegex.firstMatch(rawFileName);
    final container = (containerMatch?.group(1) ?? 'VIDEO').toUpperCase();
    final lower = rawFileName.toLowerCase();

    final isAnime = _animePattern.hasMatch(rawFileName);
    final category = isAnime
        ? 'Anime'
        : (_seriesPattern.hasMatch(rawFileName) ? 'Series' : 'Movie');

    final tokens = <String>[container];
    if (lower.contains('2160p') || lower.contains('4k')) {
      tokens.add('4K');
    } else if (lower.contains('1080p')) {
      tokens.add('1080p');
    } else if (lower.contains('720p')) {
      tokens.add('720p');
    }
    if (lower.contains('hevc') ||
        lower.contains('x265') ||
        lower.contains('h265')) {
      tokens.add('HEVC');
    } else if (lower.contains('av1')) {
      tokens.add('AV1');
    } else if (lower.contains('x264') || lower.contains('h264')) {
      tokens.add('H.264');
    }
    if (lower.contains('atmos')) {
      tokens.add('Atmos');
    } else if (lower.contains('dd+5.1') ||
        lower.contains('ddp5.1') ||
        lower.contains('eac3')) {
      tokens.add('DD+5.1');
    } else if (lower.contains('flac')) {
      tokens.add('FLAC');
    }
    final codecBadge = tokens.take(3).join(' · ');

    var working = rawFileName.replaceAll(_extRegex, '').trim();
    working = working.replaceAll(_leadingBracketGroupRegex, '').trim();
    // Strip website prefixes repeatedly (e.g. `www.5movierulz.show - Title`)
    for (var i = 0; i < 2; i++) {
      working = working.replaceAll(_urlPrefixRegex, '').trim();
    }

    int? year;
    final yearMatch = _yearRegex.firstMatch(working);
    if (yearMatch != null) {
      year = int.tryParse(yearMatch.group(1) ?? '');
      // Cut off release junk starting at `(2024)...` when there is a meaningful prefix before the year.
      if (yearMatch.start >= 2) {
        working = working.substring(0, yearMatch.start).trim();
      }
    }

    // Remove remaining bracket/paren groups & quality/audio tags.
    working = working.replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*\)'), ' ');
    working = working.replaceAll(RegExp(r'[._]+'), ' ');
    working = working.replaceAll(
      RegExp(
        r'\b(bluray|bdrip|brrip|web-?dl|webrip|hdrip|hdtv|dvdrip|remux|10bit|8bit|2160p|1080p|720p|480p|4k|x264|x265|h264|h265|hevc|av1|aac|ac3|eac3|ddp?5\.?1|atmos|truehd|dts|telugu|tamil|hindi|malayalam|kannada|kor|eng|dual\s+audio|multi)\b.*',
        caseSensitive: false,
      ),
      '',
    );
    working = working
        .replaceAll(RegExp(r'\s*[-–—|]+\s*$'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();

    if (working.isEmpty) {
      working = rawFileName.replaceAll(_extRegex, '').trim();
    }

    return ParsedLocalMediaMetadata(
      cleanTitle: working,
      codecBadge: codecBadge,
      category: category,
      year: year,
    );
  }
}
