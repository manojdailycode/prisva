import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/liquid_dock.dart';

void main() {
  testWidgets('collapsed dock restores by tap or upward drag', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var restored = false;

    Future<void> pumpDock({required bool minimized}) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Scaffold(
              body: const SizedBox.expand(),
              bottomNavigationBar: LiquidDock(
                items: kDefaultDockItems,
                currentIndex: 0,
                minimized: minimized,
                onRestore: () => restored = true,
                onMinimize: () {},
                onSelected: (_) {},
                onSearch: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpDock(minimized: true);
    await tester.tap(find.text('Home').last);
    await tester.pump();
    expect(restored, isTrue);

    restored = false;
    await pumpDock(minimized: true);
    await tester.drag(find.text('Home').last, const Offset(0, -48));
    await tester.pump();
    expect(restored, isTrue);
  });

  testWidgets('downward drag on expanded dock minimizes it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var minimized = false;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          theme: PrisvaTokens.resolve(
            brightness: Brightness.dark,
            mood: PrisvaMood.platinum,
          ).toThemeData(),
          home: Scaffold(
            body: const SizedBox.expand(),
            bottomNavigationBar: LiquidDock(
              items: kDefaultDockItems,
              currentIndex: 0,
              minimized: false,
              onRestore: () {},
              onMinimize: () => minimized = true,
              onSelected: (_) {},
              onSearch: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.text('Home').first, const Offset(0, 48));
    await tester.pump();
    expect(minimized, isTrue);
  });
}
