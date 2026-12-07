import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/bootstrap/prewarm_service.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/main.dart';

void main() {
  testWidgets(
    'First launch shows Welcome once; subsequent launches skip straight to Home',
    (tester) async {
      // 1. Cold boot #1 (fresh install) -> WelcomeScreen
      SharedPreferences.setMockInitialValues({});
      var prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('boot_1'),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            useDemoCatalogSeedProvider.overrideWithValue(true),
          ],
          child: const PrisvaApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();

      expect(find.text('Welcome to Prisva'), findsOneWidget);

      // Complete onboarding
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Up Next'), findsOneWidget);
      expect(find.text('Dune: Part Two'), findsWidgets);
      expect(prefs.getBool(kHasSeenOnboardingKey), isTrue);

      // 2. Cold boot #2 (reopen app) -> goes straight to Home, never Welcome
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('boot_2'),
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            useDemoCatalogSeedProvider.overrideWithValue(true),
          ],
          child: const PrisvaApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();

      expect(find.text('Welcome to Prisva'), findsNothing);
      expect(find.text('Up Next'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    },
  );
}
