import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prisva_app/core/security/secure_vault_service.dart';
import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/core/theme/theme_controller.dart';
import 'package:prisva_app/domain/entities/media_details.dart';
import 'package:prisva_app/domain/entities/media_item.dart';
import 'package:prisva_app/features/library/library_controller.dart';
import 'package:prisva_app/features/player/adaptive_player_screen.dart';
import 'package:prisva_app/features/player/player_device_controller.dart';
import 'package:prisva_app/features/player/video_player_engine.dart';

class _FakePlayerDeviceController implements PlayerDeviceController {
  double brightness = 0.5;
  double volume = 0.5;
  bool resetCalled = false;
  bool releasedFd = false;
  final List<double> brightnessCalls = [];
  final List<double> volumeCalls = [];
  Uri? lastResolvedInput;

  @override
  Future<double> getBrightness() async => brightness;

  @override
  Future<void> setAppBrightness(double value) async {
    brightness = value;
    brightnessCalls.add(value);
  }

  @override
  Future<void> resetAppBrightness() async {
    resetCalled = true;
  }

  @override
  Future<double> getVolume() async => volume;

  @override
  Future<void> setVolume(double value) async {
    volume = value;
    volumeCalls.add(value);
  }

  @override
  StreamSubscription<double>? listenVolume(ValueChanged<double> onChanged) =>
      null;

  @override
  Future<Uri> resolveLocalMediaUri(Uri uri) async {
    lastResolvedInput = uri;
    if (uri.scheme == 'content') {
      return Uri.parse('fd://42');
    }
    return uri;
  }

  @override
  Future<void> releaseLocalMediaUri() async {
    releasedFd = true;
  }
}

void main() {
  testWidgets(
    'Real brightness/volume/seek gestures, custom MKV tracks, boost, sleep timer & FD resolution work',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();
      final device = _FakePlayerDeviceController();
      late FakeVideoPlayerEngine engine;

      const localItem = MediaItem(
        id: 'local-mkv-1',
        title: 'Custom Local MKV',
        type: MediaType.local,
        year: 2025,
        rating: 0,
        genres: ['Local Video'],
        qualityBadge: 'MKV · 4K',
        accentColors: MediaItem.defaultArtworkColors,
      );

      tester.view.physicalSize = const Size(900, 420);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            secureVaultProvider.overrideWithValue(vault),
            playerDeviceControllerProvider.overrideWithValue(device),
            videoPlayerEngineFactoryProvider.overrideWithValue(() {
              engine = FakeVideoPlayerEngine(
                audioTracks: const [
                  PlayerAudioTrackInfo(
                    id: 'a1',
                    label: 'Custom FLAC 5.1',
                    language: 'ja',
                  ),
                ],
                subtitleTracks: const [
                  PlayerSubtitleTrackInfo(
                    id: 's1',
                    label: 'Fansub Styled (.ASS)',
                    language: 'en',
                  ),
                ],
                chapters: const [
                  PlayerChapter(title: 'Cold Open', timestamp: Duration.zero),
                ],
              );
              return engine;
            }),
          ],
          child: MaterialApp(
            theme: PrisvaTokens.resolve(
              brightness: Brightness.dark,
              mood: PrisvaMood.platinum,
            ).toThemeData(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AdaptivePlayerScreen(
                            request: PlayerLaunchRequest(
                              mode: PlayerMode.local,
                              item: localItem,
                              title: localItem.title,
                              bundle: const MediaDetailBundle(item: localItem),
                              localFileUri: Uri.parse(
                                'content://media/external/video/media/999',
                              ),
                              initialPosition: const Duration(minutes: 10),
                            ),
                          ),
                        ),
                      );
                    },
                    child: const Text('Open Local'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Local'));
      await tester.pumpAndSettle();

      // 1. Verify content:// resolved to fd://42 and preferences + initialPosition applied
      expect(
        device.lastResolvedInput?.toString(),
        'content://media/external/video/media/999',
      );
      expect(engine.lastOpenedUri?.toString(), 'fd://42');
      expect(engine.lastAppliedPreferences, isNotNull);
      expect(engine.currentState.position, const Duration(minutes: 10));

      // 2. Left vertical drag -> calls real brightness controller
      await tester.dragFrom(const Offset(120, 220), const Offset(0, -66));
      await tester.pump();
      expect(device.brightnessCalls, isNotEmpty);
      expect(device.brightnessCalls.last, greaterThan(0.5));

      // 3. Right vertical drag -> calls real volume controller
      await tester.dragFrom(const Offset(780, 220), const Offset(0, -66));
      await tester.pump();
      expect(device.volumeCalls, isNotEmpty);
      expect(device.volumeCalls.last, greaterThan(0.5));

      // 4. Horizontal drag on empty video canvas -> seeks timeline
      final beforeSeek = engine.currentState.position;
      await tester.dragFrom(const Offset(300, 140), const Offset(180, 0));
      await tester.pump();
      expect(engine.currentState.position, greaterThan(beforeSeek));

      // 5. Open Local Boost & Tracks panel (`PS8`) -> verify REAL tracks & 200% boost
      await tester.tap(find.text('Audio & Subs (+ .SRT)'));
      await tester.pumpAndSettle();
      expect(find.text('Custom FLAC 5.1'), findsOneWidget);
      await engine.setVolumeBoost(180);
      await tester.pump();
      expect(find.text('Boost 180%'), findsOneWidget);

      await tester.tap(find.text('Subs & Sync'));
      await tester.pumpAndSettle();
      expect(find.text('Fansub Styled (.ASS)'), findsOneWidget);

      // Close panel and open Speed / Sleep panel (`PS1`)
      await tester.tap(find.bySemanticsLabel('Close panel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speed 1.0x'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('15m'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15m'));
      await tester.pump();

      // Advance 15 minutes -> sleep timer pauses engine
      await tester.pump(const Duration(minutes: 15));
      expect(engine.currentState.isPlaying, isFalse);

      // Exit player -> brightness reset & fd released
      await tester.tap(find.bySemanticsLabel('Close panel'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Exit player'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(device.resetCalled, isTrue);
      expect(device.releasedFd, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  test(
    'WatchHistoryEntry persists numeric positionMs and durationMs for resume',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final vault = InMemorySecureVault();

      final container1 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureVaultProvider.overrideWithValue(vault),
        ],
      );
      const item = MediaItem(
        id: 'local-resume-1',
        title: 'Resume Movie',
        type: MediaType.local,
        year: 2025,
        rating: 0,
        genres: ['Movie'],
        qualityBadge: 'MKV',
        accentColors: MediaItem.defaultArtworkColors,
      );

      container1
          .read(libraryControllerProvider.notifier)
          .recordPlayback(
            item: item,
            episodeLabel: 'Movie',
            position: const Duration(minutes: 12, seconds: 34),
            duration: const Duration(minutes: 90),
          );
      container1.dispose();

      final container2 = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          secureVaultProvider.overrideWithValue(vault),
        ],
      );
      addTearDown(container2.dispose);

      final resumed = container2
          .read(libraryControllerProvider.notifier)
          .resumePositionFor('local-resume-1');
      expect(resumed, const Duration(minutes: 12, seconds: 34));
    },
  );
}
