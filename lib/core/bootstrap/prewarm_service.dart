import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

const String kHasSeenOnboardingKey = 'prisva_has_seen_onboarding';

class PrewarmResult {
  const PrewarmResult({
    required this.hasSeenOnboarding,
    required this.catalog,
    required this.continueWatching,
    required this.notifications,
  });

  final bool hasSeenOnboarding;
  final List<MediaItem> catalog;
  final List<ContinueWatchingItem> continueWatching;
  final List<PrisvaNotificationItem> notifications;
}

/// Executes startup initialization concurrently with the splash animation.
class PrewarmService {
  PrewarmService(this._ref);

  final Ref _ref;

  Future<PrewarmResult> warmUp({
    Duration minSplashDuration = const Duration(milliseconds: 520),
  }) async {
    final stopwatch = Stopwatch()..start();
    PrisvaLogger.log('Bootstrap', 'Parallel cold-boot pre-warm started');

    final prefs = _ref.read(sharedPreferencesProvider);

    // Run lightweight startup pre-warm concurrently with 1.5s guard (zero demo data).
    final results =
        await Future.wait<dynamic>([
          Future<bool>.value(prefs.getBool(kHasSeenOnboardingKey) ?? false),
          Future<void>.delayed(minSplashDuration),
        ]).timeout(
          const Duration(milliseconds: 1500),
          onTimeout: () => [
            prefs.getBool(kHasSeenOnboardingKey) ?? false,
            null,
          ],
        );

    stopwatch.stop();
    PrisvaLogger.log(
      'Bootstrap',
      'Pre-warm complete in ${stopwatch.elapsedMilliseconds}ms',
    );

    return PrewarmResult(
      hasSeenOnboarding: results[0] as bool,
      catalog: const [],
      continueWatching: const [],
      notifications: const [],
    );
  }
}

final prewarmServiceProvider = Provider<PrewarmService>(PrewarmService.new);
final prewarmStateProvider = FutureProvider<PrewarmResult>((ref) {
  return ref.read(prewarmServiceProvider).warmUp();
});

final hasSeenOnboardingProvider = StateProvider<bool>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return prefs.getBool(kHasSeenOnboardingKey) ?? false;
});
