import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:screen_brightness/screen_brightness.dart';

/// Abstracts OS-level app brightness, hardware media volume, and Android
/// `content://` -> `fd://` descriptor resolution so player widgets remain
/// 100% testable in headless Flutter tests.
abstract class PlayerDeviceController {
  Future<double> getBrightness();
  Future<void> setAppBrightness(double value);
  Future<void> resetAppBrightness();

  Future<double> getVolume();
  Future<void> setVolume(double value);
  StreamSubscription<double>? listenVolume(ValueChanged<double> onChanged);

  Future<Uri> resolveLocalMediaUri(Uri uri);
  Future<void> releaseLocalMediaUri();
}

class NativePlayerDeviceController implements PlayerDeviceController {
  static const MethodChannel _fdChannel = MethodChannel(
    'com.prisva.prisva/media_fd',
  );

  int? _activeContentFd;

  @override
  Future<double> getBrightness() async {
    try {
      return (await ScreenBrightness.instance.application).clamp(0.0, 1.0);
    } catch (_) {
      try {
        return (await ScreenBrightness.instance.system).clamp(0.0, 1.0);
      } catch (_) {
        return 0.65;
      }
    }
  }

  @override
  Future<void> setAppBrightness(double value) async {
    try {
      await ScreenBrightness.instance.setApplicationScreenBrightness(
        value.clamp(0.02, 1.0),
      );
    } catch (_) {}
  }

  @override
  Future<void> resetAppBrightness() async {
    try {
      await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } catch (_) {}
  }

  @override
  Future<double> getVolume() async {
    try {
      await FlutterVolumeController.updateShowSystemUI(false);
      final v = await FlutterVolumeController.getVolume();
      return (v ?? 0.6).clamp(0.0, 1.0);
    } catch (_) {
      return 0.6;
    }
  }

  @override
  Future<void> setVolume(double value) async {
    try {
      await FlutterVolumeController.updateShowSystemUI(false);
      await FlutterVolumeController.setVolume(value.clamp(0.0, 1.0));
    } catch (_) {}
  }

  @override
  StreamSubscription<double>? listenVolume(ValueChanged<double> onChanged) {
    try {
      return FlutterVolumeController.addListener(
        (v) => onChanged(v.clamp(0.0, 1.0)),
        emitOnStart: false,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Uri> resolveLocalMediaUri(Uri uri) async {
    if (uri.scheme.toLowerCase() != 'content' ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return uri;
    }
    try {
      await releaseLocalMediaUri();
      final fd = await _fdChannel.invokeMethod<int>('openContentFd', {
        'uri': uri.toString(),
      });
      if (fd != null && fd >= 0) {
        _activeContentFd = fd;
        return Uri.parse('fd://$fd');
      }
    } catch (_) {}
    return uri;
  }

  @override
  Future<void> releaseLocalMediaUri() async {
    final fd = _activeContentFd;
    _activeContentFd = null;
    if (fd == null) return;
    try {
      await _fdChannel.invokeMethod<void>('closeFd', {'fd': fd});
    } catch (_) {}
  }
}

final playerDeviceControllerProvider = Provider<PlayerDeviceController>((ref) {
  return NativePlayerDeviceController();
});
