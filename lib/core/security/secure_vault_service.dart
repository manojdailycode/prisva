import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:prisva_app/core/security/prisva_security_guard.dart';

/// Encrypted on-device vault contract (Android Keystore backed in prod).
abstract class SecureVault {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class KeystoreSecureVault implements SecureVault {
  KeystoreSecureVault()
    : _storage = const FlutterSecureStorage(aOptions: AndroidOptions());

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      try {
        await _storage.delete(key: key);
      } catch (_) {}
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Test-safe in-memory vault for headless `flutter test`.
class InMemorySecureVault implements SecureVault {
  final Map<String, String> _store = <String, String>{};

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> write(String key, String value) async => _store[key] = value;

  @override
  Future<void> delete(String key) async => _store.remove(key);
}

@immutable
class MetadataCredentialsState {
  const MetadataCredentialsState({
    this.tmdbApiKey = '',
    this.tmdbProxyUrl = '',
    this.metadataLanguage = 'en-US',
    this.includeAdult = false,
    this.isVerifying = false,
    this.lastVerificationOk,
    this.statusMessage,
  });

  final String tmdbApiKey;
  final String tmdbProxyUrl;
  final String metadataLanguage;
  final bool includeAdult;
  final bool isVerifying;
  final bool? lastVerificationOk;
  final String? statusMessage;

  bool get hasTmdbKey => PrisvaSecurityGuard.isValidTmdbCredential(tmdbApiKey);
  bool get hasValidProxy =>
      tmdbProxyUrl.trim().isNotEmpty &&
      PrisvaSecurityGuard.validateExternalUrl(tmdbProxyUrl) != null;

  String get maskedKeyPreview {
    if (tmdbApiKey.length <= 8) return hasTmdbKey ? '••••••••' : 'Not set';
    return '${tmdbApiKey.substring(0, 4)}••••••••${tmdbApiKey.substring(tmdbApiKey.length - 4)}';
  }

  MetadataCredentialsState copyWith({
    String? tmdbApiKey,
    String? tmdbProxyUrl,
    String? metadataLanguage,
    bool? includeAdult,
    bool? isVerifying,
    bool? lastVerificationOk,
    String? statusMessage,
    bool clearStatus = false,
  }) {
    return MetadataCredentialsState(
      tmdbApiKey: tmdbApiKey ?? this.tmdbApiKey,
      tmdbProxyUrl: tmdbProxyUrl ?? this.tmdbProxyUrl,
      metadataLanguage: metadataLanguage ?? this.metadataLanguage,
      includeAdult: includeAdult ?? this.includeAdult,
      isVerifying: isVerifying ?? this.isVerifying,
      lastVerificationOk: lastVerificationOk ?? this.lastVerificationOk,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
    );
  }
}

final secureVaultProvider = Provider<SecureVault>((ref) {
  return KeystoreSecureVault();
});
