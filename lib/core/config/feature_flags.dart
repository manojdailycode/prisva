import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/domain/entities/media_details.dart';

/// Dynamic runtime feature flags & user behavioral toggles.
@immutable
class FeatureFlags {
  const FeatureFlags({
    this.incognitoMode = false,
    this.autoDeleteWatched = true,
    this.autoSkipFiller = false,
    this.wifiOnlyDownloads = false,
    this.sourcePriorityMode = SourcePriorityMode.autoBestQuality,
    this.enableDownloadsEngine = true,
    this.enableCloudSyncAuth = false,
    this.enableJsSandbox = false,
  });

  final bool incognitoMode;
  final bool autoDeleteWatched;
  final bool autoSkipFiller;
  final bool wifiOnlyDownloads;
  final SourcePriorityMode sourcePriorityMode;
  final bool enableDownloadsEngine;
  final bool enableCloudSyncAuth;
  final bool enableJsSandbox;

  FeatureFlags copyWith({
    bool? incognitoMode,
    bool? autoDeleteWatched,
    bool? autoSkipFiller,
    bool? wifiOnlyDownloads,
    SourcePriorityMode? sourcePriorityMode,
    bool? enableDownloadsEngine,
    bool? enableCloudSyncAuth,
    bool? enableJsSandbox,
  }) {
    return FeatureFlags(
      incognitoMode: incognitoMode ?? this.incognitoMode,
      autoDeleteWatched: autoDeleteWatched ?? this.autoDeleteWatched,
      autoSkipFiller: autoSkipFiller ?? this.autoSkipFiller,
      wifiOnlyDownloads: wifiOnlyDownloads ?? this.wifiOnlyDownloads,
      sourcePriorityMode: sourcePriorityMode ?? this.sourcePriorityMode,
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
  static const _wifiOnlyDownloadsKey = 'prisva_flag_wifi_only_downloads';
  static const _priorityModeKey = 'prisva_flag_source_priority_mode';

  @override
  FeatureFlags build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final rawPriority = prefs.getString(_priorityModeKey);
    final priorityMode = SourcePriorityMode.values.firstWhere(
      (m) => m.name == rawPriority,
      orElse: () => SourcePriorityMode.autoBestQuality,
    );
    return FeatureFlags(
      incognitoMode: prefs.getBool(_incognitoKey) ?? false,
      autoDeleteWatched: prefs.getBool(_autoDeleteKey) ?? true,
      autoSkipFiller: prefs.getBool(_autoSkipFillerKey) ?? false,
      wifiOnlyDownloads: prefs.getBool(_wifiOnlyDownloadsKey) ?? false,
      sourcePriorityMode: priorityMode,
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

  Future<void> toggleWifiOnlyDownloads(bool value) async {
    state = state.copyWith(wifiOnlyDownloads: value);
    await ref
        .read(sharedPreferencesProvider)
        .setBool(_wifiOnlyDownloadsKey, value);
  }

  Future<void> setSourcePriorityMode(SourcePriorityMode mode) async {
    state = state.copyWith(sourcePriorityMode: mode);
    PrisvaLogger.log('Flags', 'SourcePriority -> ${mode.name}');
    await ref
        .read(sharedPreferencesProvider)
        .setString(_priorityModeKey, mode.name);
  }
}

final featureFlagsProvider =
    NotifierProvider<FeatureFlagsController, FeatureFlags>(
      FeatureFlagsController.new,
    );
