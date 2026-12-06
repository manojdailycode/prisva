import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/permissions/permission_prompt_sheet.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';

/// Feature-scoped runtime permissions requested strictly just-in-time.
enum PrisvaPermissionScope {
  mediaStorage(
    id: 'media_storage',
    title: 'Device Videos & Files',
    subtitle: 'Import .mkv, .mp4, and external .srt / .ass subtitles',
  ),
  notifications(
    id: 'notifications',
    title: 'Release & Download Alerts',
    subtitle: 'Notify you on release day and when offline downloads finish',
  );

  const PrisvaPermissionScope({
    required this.id,
    required this.title,
    required this.subtitle,
  });

  final String id;
  final String title;
  final String subtitle;
}

enum PrisvaPermissionAccess {
  granted,
  denied,
  permanentlyDenied,
  restricted,
}

/// Abstract gateway around OS permission calls so tests can swap cleanly.
abstract class PermissionGateway {
  Future<PrisvaPermissionAccess> check(PrisvaPermissionScope scope);
  Future<PrisvaPermissionAccess> request(PrisvaPermissionScope scope);
  Future<bool> openSettings();
}

/// Production gateway backed by `permission_handler`.
///
/// Desktop, web, and headless widget test environments lacking native plugin
/// channels safely resolve as [PrisvaPermissionAccess.granted] without blocking.
class DevicePermissionGateway implements PermissionGateway {
  const DevicePermissionGateway();

  bool get _isMobilePlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  Future<PrisvaPermissionAccess> check(PrisvaPermissionScope scope) async {
    if (!_isMobilePlatform) return PrisvaPermissionAccess.granted;
    try {
      switch (scope) {
        case PrisvaPermissionScope.mediaStorage:
          final videoStatus = await Permission.videos.status;
          if (videoStatus.isGranted || videoStatus.isLimited) {
            return PrisvaPermissionAccess.granted;
          }
          if (Platform.isAndroid) {
            final storageStatus = await Permission.storage.status;
            if (storageStatus.isGranted) {
              return PrisvaPermissionAccess.granted;
            }
          }
          return _mapStatus(videoStatus);
        case PrisvaPermissionScope.notifications:
          final status = await Permission.notification.status;
          return _mapStatus(status);
      }
    } on MissingPluginException {
      return PrisvaPermissionAccess.granted;
    } on UnimplementedError {
      return PrisvaPermissionAccess.granted;
    } catch (e) {
      PrisvaLogger.error('Permissions', 'Check failed for ${scope.id}', e);
      return PrisvaPermissionAccess.granted;
    }
  }

  @override
  Future<PrisvaPermissionAccess> request(PrisvaPermissionScope scope) async {
    if (!_isMobilePlatform) return PrisvaPermissionAccess.granted;
    try {
      switch (scope) {
        case PrisvaPermissionScope.mediaStorage:
          final videoStatus = await Permission.videos.request();
          if (videoStatus.isGranted || videoStatus.isLimited) {
            return PrisvaPermissionAccess.granted;
          }
          if (Platform.isAndroid) {
            final storageStatus = await Permission.storage.request();
            if (storageStatus.isGranted) {
              return PrisvaPermissionAccess.granted;
            }
          }
          return _mapStatus(videoStatus);
        case PrisvaPermissionScope.notifications:
          final status = await Permission.notification.request();
          return _mapStatus(status);
      }
    } on MissingPluginException {
      return PrisvaPermissionAccess.granted;
    } on UnimplementedError {
      return PrisvaPermissionAccess.granted;
    } catch (e) {
      PrisvaLogger.error('Permissions', 'Request failed for ${scope.id}', e);
      return PrisvaPermissionAccess.granted;
    }
  }

  @override
  Future<bool> openSettings() async {
    if (!_isMobilePlatform) return false;
    try {
      return await openAppSettings();
    } catch (_) {
      return false;
    }
  }

  PrisvaPermissionAccess _mapStatus(PermissionStatus status) {
    if (status.isGranted || status.isLimited || status.isProvisional) {
      return PrisvaPermissionAccess.granted;
    }
    if (status.isPermanentlyDenied) {
      return PrisvaPermissionAccess.permanentlyDenied;
    }
    if (status.isRestricted) {
      return PrisvaPermissionAccess.restricted;
    }
    return PrisvaPermissionAccess.denied;
  }
}

final permissionGatewayProvider = Provider<PermissionGateway>((ref) {
  return const DevicePermissionGateway();
});

final prisvaPermissionServiceProvider = Provider<PrisvaPermissionService>((
  ref,
) {
  return PrisvaPermissionService(
    gateway: ref.watch(permissionGatewayProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
});

/// Live status map used in Settings -> Permissions.
final permissionsStatusProvider =
    FutureProvider.autoDispose<Map<PrisvaPermissionScope, PrisvaPermissionAccess>>(
      (ref) async {
        final service = ref.watch(prisvaPermissionServiceProvider);
        final media = await service.checkStatus(
          PrisvaPermissionScope.mediaStorage,
        );
        final notif = await service.checkStatus(
          PrisvaPermissionScope.notifications,
        );
        return {
          PrisvaPermissionScope.mediaStorage: media,
          PrisvaPermissionScope.notifications: notif,
        };
      },
    );

/// Coordinates just-in-time first-time pre-permission rationale sheets and
/// OS permission prompts strictly when a user initiates a requiring action.
class PrisvaPermissionService {
  const PrisvaPermissionService({
    required PermissionGateway gateway,
    required SharedPreferences prefs,
  }) : _gateway = gateway,
       _prefs = prefs;

  final PermissionGateway _gateway;
  final SharedPreferences _prefs;

  static String _askedKey(PrisvaPermissionScope scope) =>
      'prisva_perm_asked_${scope.id}';
  static String _declinedKey(PrisvaPermissionScope scope) =>
      'prisva_perm_declined_${scope.id}';

  bool hasAskedBefore(PrisvaPermissionScope scope) =>
      _prefs.getBool(_askedKey(scope)) ?? false;

  bool hasDeclinedOptional(PrisvaPermissionScope scope) =>
      _prefs.getBool(_declinedKey(scope)) ?? false;

  Future<PrisvaPermissionAccess> checkStatus(PrisvaPermissionScope scope) =>
      _gateway.check(scope);

  Future<bool> openSystemSettings() => _gateway.openSettings();

  /// Requests [scope] ONLY when needed by [context].
  ///
  /// - Returns `true` immediately if already granted.
  /// - On the first request (or while denied), presents an iPhone-style Liquid
  ///   Glass rationale sheet before triggering the OS permission prompt.
  /// - If [optionalFeature] is `true` (e.g., Release Alerts) and the user has
  ///   previously chosen "Not Now", avoids nagging on every tap unless
  ///   [forcePrompt] is set (e.g., from Settings -> Permissions).
  /// - If permanently denied, offers a one-tap jump to System Settings.
  Future<bool> ensurePermission(
    BuildContext context,
    PrisvaPermissionScope scope, {
    bool optionalFeature = false,
    bool forcePrompt = false,
  }) async {
    final current = await _gateway.check(scope);
    if (current == PrisvaPermissionAccess.granted) {
      return true;
    }
    if (!context.mounted) return false;

    if (current == PrisvaPermissionAccess.permanentlyDenied ||
        current == PrisvaPermissionAccess.restricted) {
      if (optionalFeature && !forcePrompt && hasDeclinedOptional(scope)) {
        return false;
      }
      await showPermissionSettingsSheet(
        context,
        scope: scope,
        onOpenSettings: _gateway.openSettings,
      );
      return false;
    }

    if (optionalFeature && !forcePrompt && hasDeclinedOptional(scope)) {
      return false;
    }

    // Show clean pre-permission explanation on first ask (or when retrying).
    final shouldProceed = await showPermissionRationaleSheet(
      context,
      scope: scope,
      isFirstTime: !hasAskedBefore(scope),
    );
    if (!shouldProceed) {
      if (optionalFeature) {
        await _prefs.setBool(_declinedKey(scope), true);
      }
      PrisvaLogger.log('Permissions', 'User deferred ${scope.id} prompt');
      return false;
    }

    await _prefs.setBool(_askedKey(scope), true);
    await _prefs.remove(_declinedKey(scope));

    final requested = await _gateway.request(scope);
    PrisvaLogger.log(
      'Permissions',
      'Requested ${scope.id} -> ${requested.name}',
    );

    if (requested == PrisvaPermissionAccess.granted) {
      return true;
    }

    if ((requested == PrisvaPermissionAccess.permanentlyDenied ||
            requested == PrisvaPermissionAccess.restricted) &&
        context.mounted) {
      await showPermissionSettingsSheet(
        context,
        scope: scope,
        onOpenSettings: _gateway.openSettings,
      );
    }
    return false;
  }
}
