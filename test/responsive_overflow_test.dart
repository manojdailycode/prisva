import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/core/widgets/liquid_dock.dart';
import 'package:prisva_app/core/widgets/prisva_state_views.dart';
import 'package:prisva_app/data/metadata/live_catalog_repository.dart';
import 'package:prisva_app/features/detail/anime_character_seiyuu_screens.dart';
import 'package:prisva_app/features/detail/media_detail_screen.dart';
import 'package:prisva_app/features/detail/person_detail_screen.dart';
import 'package:prisva_app/features/home/browse_catalog_screen.dart';
import 'package:prisva_app/features/library/library_screen.dart';
import 'package:prisva_app/features/notifications/notifications_screen.dart';
import 'package:prisva_app/features/offline/offline_screen.dart';
import 'package:prisva_app/features/onboarding/welcome_screen.dart';
import 'package:prisva_app/features/search/universal_search_screen.dart';
import 'package:prisva_app/features/sources_settings/auth_sync_screens.dart';
import 'package:prisva_app/features/sources_settings/settings_subscreens.dart';
import 'package:prisva_app/features/sources_settings/sources_settings_screen.dart';

void main() {
  const viewports = <Size>[
    Size(320, 640), // Small legacy Android
    Size(360, 800), // Compact Android
    Size(412, 915), // Pixel / Galaxy standard
  ];

  for (final size in viewports) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'Zero overflow across all Prisva screens at ${size.width.toInt()}x${size.height.toInt()} (${brightness.name}, 1.3x text)',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          final prefs = await SharedPreferences.getInstance();
          final vault = InMemorySecureVault();

          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final theme = PrisvaTokens.resolve(
            brightness: brightness,
            mood: PrisvaMood.bronze,
          ).toThemeData();

          var screenSeq = 0;
          Future<void> pumpWithScale(Widget child) async {
            final idx = screenSeq++;
            final recorded = <String>[];
            final prevOnError = FlutterError.onError;
            FlutterError.onError = (details) {
              recorded.add(details.toString());
              prevOnError?.call(details);
            };
            try {
              await tester.pumpWidget(
                ProviderScope(
                  key: ValueKey<String>('resp_scope_$idx'),
                  overrides: [
                    sharedPreferencesProvider.overrideWithValue(prefs),
                    secureVaultProvider.overrideWithValue(vault),
                    useDemoCatalogSeedProvider.overrideWithValue(true),
                  ],
                  child: MaterialApp(
                    key: ValueKey<String>('resp_app_$idx'),
                    theme: theme,
                    builder: (context, inner) => MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: const TextScaler.linear(1.3)),
                      child: inner!,
                    ),
                    home: child,
                  ),
                ),
              );
              await tester.pumpAndSettle();
            } finally {
              FlutterError.onError = prevOnError;
            }
            final err = tester.takeException();
            expect(
              err,
              isNull,
              reason: recorded.isNotEmpty
                  ? recorded.join('\n')
                  : err?.toString(),
            );
          }

          await pumpWithScale(const WelcomeScreen());
          await pumpWithScale(
            Scaffold(
              body: const SizedBox.expand(),
              bottomNavigationBar: LiquidDock(
                items: kDefaultDockItems,
                currentIndex: 0,
                minimized: false,
                onRestore: () {},
                onMinimize: () {},
                onSelected: (_) {},
                onSearch: () {},
              ),
            ),
          );
          await pumpWithScale(
            Scaffold(
              body: const SizedBox.expand(),
              bottomNavigationBar: LiquidDock(
                items: kDefaultDockItems,
                currentIndex: 1,
                minimized: true,
                onRestore: () {},
                onMinimize: () {},
                onSelected: (_) {},
                onSearch: () {},
              ),
            ),
          );
          await pumpWithScale(const LibraryScreen());
          await pumpWithScale(const OfflineScreen());
          await pumpWithScale(const SourcesSettingsScreen());
          await pumpWithScale(const NotificationsScreen());
          await pumpWithScale(const UniversalSearchScreen());
          await pumpWithScale(const MediaDetailScreen(mediaId: 'dune-2'));
          await pumpWithScale(const MediaDetailScreen(mediaId: 'frieren'));
          await pumpWithScale(
            const PersonDetailScreen(personId: 'p-villeneuve'),
          );
          await pumpWithScale(
            const AnimeCharacterDetailScreen(characterId: 'char-frieren'),
          );
          await pumpWithScale(
            const VoiceActorDetailScreen(voiceActorId: 'va-tanezaki'),
          );
          await pumpWithScale(const SignInScreen());
          await pumpWithScale(const MetadataKeysScreen());
          await pumpWithScale(const ContentPreferencesScreen());
          await pumpWithScale(
            Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: PrisvaStatusView(
                    icon: Icons.wifi_off_rounded,
                    showBrandEmblem: true,
                    title: 'Check Your Internet Connection',
                    message: 'Check Wi-Fi or mobile data and try again, or open Offline.',
                    primaryLabel: 'Check & Retry',
                    onPrimaryTap: () {},
                    secondaryLabel: 'Open Offline',
                    onSecondaryTap: () {},
                  ),
                ),
              ),
            ),
          );
          await pumpWithScale(const BrowseCatalogScreen(category: 'movies'));
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          PaintingBinding.instance.imageCache.clear();
          PaintingBinding.instance.imageCache.clearLiveImages();
        },
      );
    }
  }
}
