import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';

/// Dynamic runtime feature flags & user behavioral toggles.
@immutable
class FeatureFlags {
  const FeatureFlags({
    this.incognitoMode = false,
    this.autoDeleteWatched = true,
    this.autoSkipFiller = false,
    this.enableDownloadsEngine = false,
    this.enableCloudSyncAuth = false,
    this.enableJsSandbox = false,
  });

  final bool incognitoMode;
  final bool autoDeleteWatched;
  final bool autoSkipFiller;
  final bool enableDownloadsEngine;
  final bool enableCloudSyncAuth;
  final bool enableJsSandbox;

  FeatureFlags copyWith({
    bool? incognitoMode,
    bool? autoDeleteWatched,
    bool? autoSkipFiller,
    bool? enableDownloadsEngine,
    bool? enableCloudSyncAuth,
    bool? enableJsSandbox,
  }) {
    return FeatureFlags(
      incognitoMode: incognitoMode ?? this.incognitoMode,
      autoDeleteWatched: autoDeleteWatched ?? this.autoDeleteWatched,
      autoSkipFiller: autoSkipFiller ?? this.autoSkipFiller,
      enableDownloadsEngine:
          enableDownloadsEngine ?? this.enableDownloadsEngine,
      enableCloudSyncAuth: enableCloudSyncAuth ?? this.enableCloudSyncAuth,
      enableJsSandbox: enableJsSandbox ?? this.enableJsSandbox,
    );
  }
}

class FeatureFlagsController extends Notifier<FeatureFlags> {
  static const _incognitoKey = 'prisva_flag_incognito';
  static const _autoDeleteKey = 'prisva_flag_auto_delete_watched';
  static const _autoSkipFillerKey = 'prisva_flag_auto_skip_filler';

  @override
  FeatureFlags build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return FeatureFlags(
      incognitoMode: prefs.getBool(_incognitoKey) ?? false,
      autoDeleteWatched: prefs.getBool(_autoDeleteKey) ?? true,
      autoSkipFiller: prefs.getBool(_autoSkipFillerKey) ?? false,
    );
  }

  Future<void> toggleIncognito(bool value) async {
    state = state.copyWith(incognitoMode: value);
    PrisvaLogger.log('Flags', 'Incognito -> $value');
    await ref.read(sharedPreferencesProvider).setBool(_incognitoKey, value);
  }

  Future<void> toggleAutoDeleteWatched(bool value) async {
    state = state.copyWith(autoDeleteWatched: value);
    await ref.read(sharedPreferencesProvider).setBool(_autoDeleteKey, value);
  }

  Future<void> toggleAutoSkipFiller(bool value) async {
    state = state.copyWith(autoSkipFiller: value);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(_autoSkipFillerKey, value);
  }
}

final featureFlagsProvider =
    NotifierProvider<FeatureFlagsController, FeatureFlags>(
      FeatureFlagsController.new,
    );
