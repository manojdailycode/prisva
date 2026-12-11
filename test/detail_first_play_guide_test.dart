import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/detail/detail_action_sheets.dart';

void main() {
  testWidgets(
    'first-play guide exposes source, local-file and trailer actions',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var addSourceTapped = false;
      var localFileTapped = false;
      var trailerTapped = false;
      const item = MediaItem(
        id: 'test-title',
        title: 'Test title',
        type: MediaType.movie,
        year: 2025,
        rating: 7.5,
        genres: ['Drama'],
        qualityBadge: 'HD',
        accentColors: MediaItem.defaultArtworkColors,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showFirstPlayGuideSheet(
                    context,
                    item: item,
                    hasActiveSource: false,
                    onAddSource: () => addSourceTapped = true,
                    onPlayLocalFile: () => localFileTapped = true,
                    onWatchTrailer: () => trailerTapped = true,
                  ),
                  child: const Text('Show guide'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show guide'));
      await tester.pumpAndSettle();
      expect(find.text('Ready when you are'), findsOneWidget);
      expect(find.text('Add a source'), findsOneWidget);
      expect(find.text('Play local file'), findsOneWidget);
      expect(find.text('Watch trailer'), findsOneWidget);

      await tester.tap(find.text('Play local file'));
      await tester.pumpAndSettle();
      expect(localFileTapped, isTrue);
      expect(addSourceTapped, isFalse);
      expect(trailerTapped, isFalse);
    },
  );
}
