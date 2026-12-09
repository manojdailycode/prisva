import 'dart:io';

/// Classification of an IP literal or hostname for SSRF / LAN boundary enforcement.
enum IpNetworkClass {
  /// Globally routable public address / domain.
  publicNetwork,

  /// Private LAN range (RFC1918, IPv6 ULA, `.local`) allowed only on explicit opt-in.
  privateLan,

  /// Loopback, link-local, cloud metadata, CGNAT, multicast, or unspecified — always blocked.
  alwaysBlocked,
}

/// Result of resolving and verifying a host's DNS A/AAAA records.
enum DnsVerifyResult { allowed, blockedRestrictedIp, lookupFailed }

typedef HostLookupCallback = Future<List<InternetAddress>> Function(
  String host,
);

/// Strict IPv4 & IPv6 special-use CIDR classifier and DNS SSRF verifier.
class IpCidrGuard {
  IpCidrGuard._();

  static final RegExp _decimalOrHexIntRegex = RegExp(
    r'^(?:0x[0-9a-f]+|\d+)$',
    caseSensitive: false,
  );

  /// Classifies a host string (domain, IPv4, obfuscated IPv4, or IPv6 literal).
  static IpNetworkClass classifyHost(String rawHost) {
    var host = rawHost.trim().toLowerCase();
    if (host.isEmpty) return IpNetworkClass.alwaysBlocked;

    // Strip IPv6 brackets if present and reject any zone identifier (`%eth0`).
    if (host.startsWith('[') && host.endsWith(']')) {
      host = host.substring(1, host.length - 1);
    }
    if (host.contains('%')) return IpNetworkClass.alwaysBlocked;

    if (host == 'localhost' ||
        host.endsWith('.localhost') ||
        host == 'metadata' ||
        host == 'metadata.google.internal' ||
        host.endsWith('.internal')) {
      return IpNetworkClass.alwaysBlocked;
    }
    if (host.endsWith('.local')) {
      return IpNetworkClass.privateLan;
    }

    // Try standard IPv4 / IPv6 parsing via dart:io InternetAddress.
    final parsed = InternetAddress.tryParse(host);
    if (parsed != null) {
      return classifyAddress(parsed);
    }

    // Try obfuscated IPv4 forms (decimal int, hex 0x7f000001, octal octets 0177.0.0.1).
    final obfuscatedBytes = _tryParseObfuscatedIpv4(host);
    if (obfuscatedBytes != null) {
      return classifyIpv4Bytes(obfuscatedBytes);
    }

    return IpNetworkClass.publicNetwork;
  }

  /// Classifies a resolved [InternetAddress] (IPv4 or IPv6).
  static IpNetworkClass classifyAddress(InternetAddress address) {
    final bytes = address.rawAddress;
    if (bytes.length == 4) {
      return classifyIpv4Bytes(bytes);
    }
    if (bytes.length == 16) {
      return _classifyIpv6Bytes(bytes);
    }
    return IpNetworkClass.alwaysBlocked;
  }

  /// Resolves [host] via DNS (unless it is already an IP literal) and verifies
  /// every resolved IP satisfies the public or opt-in LAN policy.
  static Future<bool> verifyHostAddresses(
    String host, {
    bool allowLocalNetwork = false,
    HostLookupCallback? lookup,
  }) async {
    final result = await verifyHostAddressesDetailed(
      host,
      allowLocalNetwork: allowLocalNetwork,
      lookup: lookup,
    );
    return result == DnsVerifyResult.allowed;
  }

  /// Detailed DNS/IP verification distinguishing restricted IP matches from
  /// transient/offline DNS lookup failures.
  static Future<DnsVerifyResult> verifyHostAddressesDetailed(
    String host, {
    bool allowLocalNetwork = false,
    HostLookupCallback? lookup,
  }) async {
    final cleanHost = _stripBrackets(host.trim().toLowerCase());
    if (cleanHost.isEmpty) return DnsVerifyResult.blockedRestrictedIp;

    final staticClass = classifyHost(cleanHost);
    if (staticClass == IpNetworkClass.alwaysBlocked) {
      return DnsVerifyResult.blockedRestrictedIp;
    }
    if (staticClass == IpNetworkClass.privateLan && !allowLocalNetwork) {
      return DnsVerifyResult.blockedRestrictedIp;
    }

    // Skip DNS lookup if host is already a literal IP.
    if (InternetAddress.tryParse(cleanHost) != null ||
        _tryParseObfuscatedIpv4(cleanHost) != null) {
      return DnsVerifyResult.allowed;
    }

    try {
      final resolver = lookup ?? InternetAddress.lookup;
      final addresses = await resolver(cleanHost);
      if (addresses.isEmpty) return DnsVerifyResult.lookupFailed;
      for (final addr in addresses) {
        final cls = classifyAddress(addr);
        if (cls == IpNetworkClass.alwaysBlocked) {
          return DnsVerifyResult.blockedRestrictedIp;
        }
        if (cls == IpNetworkClass.privateLan && !allowLocalNetwork) {
          return DnsVerifyResult.blockedRestrictedIp;
        }
      }
      return DnsVerifyResult.allowed;
    } catch (_) {
      return DnsVerifyResult.lookupFailed;
    }
  }

  static IpNetworkClass classifyIpv4Bytes(List<int> b) {
    if (b.length != 4) return IpNetworkClass.alwaysBlocked;
    final b0 = b[0];
    final b1 = b[1];
    final b2 = b[2];

    if (b0 == 0) return IpNetworkClass.alwaysBlocked; // 0.0.0.0/8
    if (b0 == 127) return IpNetworkClass.alwaysBlocked; // 127.0.0.0/8
    if (b0 == 169 && b1 == 254) {
      return IpNetworkClass.alwaysBlocked; // 169.254.0.0/16
    }
    if (b0 == 100 && (b1 & 0xC0) == 64) {
      return IpNetworkClass.alwaysBlocked; // 100.64.0.0/10 CGNAT
    }
    if (b0 == 192 && b1 == 0 && b2 == 0) {
      return IpNetworkClass.alwaysBlocked; // 192.0.0.0/24
    }
    if (b0 == 192 && b1 == 0 && b2 == 2) {
      return IpNetworkClass.alwaysBlocked; // 192.0.2.0/24 TEST-NET-1
    }
    if (b0 == 198 && (b1 == 18 || b1 == 19)) {
      return IpNetworkClass.alwaysBlocked; // 198.18.0.0/15
    }
    if (b0 == 198 && b1 == 51 && b2 == 100) {
      return IpNetworkClass.alwaysBlocked; // 198.51.100.0/24
    }
    if (b0 == 203 && b1 == 0 && b2 == 113) {
      return IpNetworkClass.alwaysBlocked; // 203.0.113.0/24
    }
    if (b0 >= 224) {
      return IpNetworkClass.alwaysBlocked; // Multicast & reserved 224.0.0.0+
    }

    // RFC1918 private LAN ranges.
    if (b0 == 10) return IpNetworkClass.privateLan;
    if (b0 == 172 && b1 >= 16 && b1 <= 31) return IpNetworkClass.privateLan;
    if (b0 == 192 && b1 == 168) return IpNetworkClass.privateLan;

    return IpNetworkClass.publicNetwork;
  }

  static IpNetworkClass _classifyIpv6Bytes(List<int> b) {
    if (b.length != 16) return IpNetworkClass.alwaysBlocked;

    final first15Zero = b.sublist(0, 15).every((v) => v == 0);
    if (first15Zero && (b[15] == 0 || b[15] == 1)) {
      return IpNetworkClass.alwaysBlocked; // :: and ::1
    }

    // ::ffff:0:0/96 IPv4-mapped IPv6 addresses.
    final isV4Mapped =
        b.sublist(0, 10).every((v) => v == 0) && b[10] == 0xFF && b[11] == 0xFF;
    if (isV4Mapped) {
      return classifyIpv4Bytes(b.sublist(12, 16));
    }

    // Deprecated ::/96 IPv4-compatible addresses.
    if (b.sublist(0, 12).every((v) => v == 0)) {
      return classifyIpv4Bytes(b.sublist(12, 16));
    }

    // 64:ff9b::/96 or 64:ff9b:1::/48 NAT64 embedded IPv4.
    if (b[0] == 0x00 && b[1] == 0x64 && b[2] == 0xFF && b[3] == 0x9B) {
      return classifyIpv4Bytes(b.sublist(12, 16));
    }

    // Discard prefix 100::/64.
    if (b[0] == 0x01 && b[1] == 0x00 && b.sublist(2, 8).every((v) => v == 0)) {
      return IpNetworkClass.alwaysBlocked;
    }

    // Documentation 2001:db8::/32.
    if (b[0] == 0x20 && b[1] == 0x01 && b[2] == 0x0D && b[3] == 0xB8) {
      return IpNetworkClass.alwaysBlocked;
    }

    // Link-local fe80::/10.
    if (b[0] == 0xFE && (b[1] & 0xC0) == 0x80) {
      return IpNetworkClass.alwaysBlocked;
    }

    // Multicast ff00::/8.
    if (b[0] == 0xFF) {
      return IpNetworkClass.alwaysBlocked;
    }

    // Unique Local Addresses fc00::/7 (includes fd00::/8) & deprecated site-local fec0::/10.
    if ((b[0] & 0xFE) == 0xFC || (b[0] == 0xFE && (b[1] & 0xC0) == 0xC0)) {
      return IpNetworkClass.privateLan;
    }

    return IpNetworkClass.publicNetwork;
  }

  static List<int>? _tryParseObfuscatedIpv4(String host) {
    if (_decimalOrHexIntRegex.hasMatch(host)) {
      final intVal = host.startsWith('0x')
          ? int.tryParse(host.substring(2), radix: 16)
          : int.tryParse(host, radix: 10);
      if (intVal != null && intVal >= 0 && intVal <= 0xFFFFFFFF) {
        return [
          (intVal >> 24) & 0xFF,
          (intVal >> 16) & 0xFF,
          (intVal >> 8) & 0xFF,
          intVal & 0xFF,
        ];
      }
      return null;
    }

    final parts = host.split('.');
    if (parts.length < 2 || parts.length > 4) return null;
    final parsedParts = <int>[];
    for (final p in parts) {
      if (p.isEmpty) return null;
      final int? v;
      if (p.startsWith('0x')) {
        v = int.tryParse(p.substring(2), radix: 16);
      } else if (p.startsWith('0') && p.length > 1) {
        v = int.tryParse(p.substring(1), radix: 8);
      } else {
        v = int.tryParse(p, radix: 10);
      }
      if (v == null || v < 0) return null;
      parsedParts.add(v);
    }

    // Classic inet_aton shorthand (`127.1`, `192.168.1`, `0177.0.0.1`).
    if (parsedParts.length == 4 && parsedParts.every((p) => p <= 255)) {
      return parsedParts;
    }
    if (parsedParts.length == 2 &&
        parsedParts[0] <= 255 &&
        parsedParts[1] <= 0xFFFFFF) {
      return [
        parsedParts[0],
        (parsedParts[1] >> 16) & 0xFF,
        (parsedParts[1] >> 8) & 0xFF,
        parsedParts[1] & 0xFF,
      ];
    }
    if (parsedParts.length == 3 &&
        parsedParts[0] <= 255 &&
        parsedParts[1] <= 255 &&
        parsedParts[2] <= 0xFFFF) {
      return [
        parsedParts[0],
        parsedParts[1],
        (parsedParts[2] >> 8) & 0xFF,
        parsedParts[2] & 0xFF,
      ];
    }
    return null;
  }

  static String _stripBrackets(String host) {
    if (host.startsWith('[') && host.endsWith(']')) {
      return host.substring(1, host.length - 1);
    }
    return host;
  }
}
