import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/firebase/prisva_firebase_service.dart';
import 'package:prisva_app/core/logging/prisva_logger.dart';
import 'package:prisva_app/core/network/doh_resolver.dart';
import 'package:prisva_app/core/router/app_router.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await PrisvaFirebaseService.initialize();
  if (HttpOverrides.current == null) {
    HttpOverrides.global = PrisvaHttpOverrides();
  }
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  try {
    MediaKit.ensureInitialized();
  } catch (e) {
    PrisvaLogger.error('Main', 'MediaKit init skipped cleanly', e);
  }

  final prefs = await SharedPreferences.getInstance();
  PrisvaLogger.log('Main', 'SharedPreferences ready; booting PrisvaApp');

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const PrisvaApp(),
    ),
  );
}

class PrisvaApp extends ConsumerWidget {
  const PrisvaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeState = ref.watch(themeControllerProvider);
    final router = ref.watch(appRouterProvider);

    final lightTheme = PrisvaTokens.resolve(
      brightness: Brightness.light,
      mood: themeState.mood,
    ).toThemeData();

    final darkTheme = PrisvaTokens.resolve(
      brightness: Brightness.dark,
      mood: themeState.mood,
    ).toThemeData();

    return MaterialApp.router(
      title: 'Prisva',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: themeState.themeMode,
      themeAnimationDuration: const Duration(milliseconds: 280),
      themeAnimationCurve: Curves.easeOutCubic,
      routerConfig: router,
    );
  }
}
