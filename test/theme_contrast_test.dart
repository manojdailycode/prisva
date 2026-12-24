import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:prisva_app/core/theme/prisva_tokens.dart';
import 'package:prisva_app/domain/entities/media_item.dart';

double _contrastRatio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final bright = math.max(l1, l2);
  final dark = math.min(l1, l2);
  return (bright + 0.05) / (dark + 0.05);
}

void main() {
  group('Dynamic Theme & Color Mood Contrast Audit', () {
    for (final brightness in Brightness.values) {
      for (final mood in PrisvaMood.values) {
        test('${brightness.name} / ${mood.name} passes WCAG AA/AAA', () {
          final tokens = PrisvaTokens.resolve(
            brightness: brightness,
            mood: mood,
          );

          expect(
            _contrastRatio(tokens.textPrimary, tokens.canvas),
            greaterThanOrEqualTo(7.0),
            reason: 'Primary text on canvas must hit >= 7.0:1',
          );
          expect(
            _contrastRatio(tokens.textSecondary, tokens.surface),
            greaterThanOrEqualTo(4.5),
            reason: 'Secondary metadata on surface must hit >= 4.5:1',
          );
          expect(
            _contrastRatio(tokens.onAccent, tokens.accentPrimary),
            greaterThanOrEqualTo(4.5),
            reason: 'CTA button foreground on accent must hit >= 4.5:1',
          );
          expect(
            tokens.surfaceElevated != tokens.canvas || !tokens.isDark,
            isTrue,
            reason: 'Dark mode elevated sheets must step up from canvas',
          );
        });
      }

      for (final style in PrisvaDesignStyle.values) {
        test(
          '${brightness.name} / ${style.name} custom color studio hits >= 4.5:1',
          () {
            for (final seed in const [
              Color(0xFFFF6B00),
              Color(0xFFFFFF00),
              Color(0xFF00E5FF),
              Color(0xFFA855F7),
            ]) {
              final tokens = PrisvaTokens.resolve(
                brightness: brightness,
                mood: PrisvaMood.platinum,
                designStyle: style,
                oledTrueBlack: style == PrisvaDesignStyle.oledCinema,
                customAccentColor: seed,
              );
              expect(
                _contrastRatio(tokens.textPrimary, tokens.canvas),
                greaterThanOrEqualTo(7.0),
              );
              expect(
                _contrastRatio(tokens.onAccent, tokens.accentPrimary),
                greaterThanOrEqualTo(4.5),
              );
            }
          },
        );
      }

      for (final style in PrisvaDesignStyle.values) {
        test(
          '${brightness.name} / ${style.name} custom color studio hits >= 4.5:1',
          () {
            for (final seed in const [
              Color(0xFFFF6B00),
              Color(0xFFFFFF00),
              Color(0xFF00E5FF),
              Color(0xFFA855F7),
            ]) {
              final tokens = PrisvaTokens.resolve(
                brightness: brightness,
                mood: PrisvaMood.platinum,
                designStyle: style,
                oledTrueBlack: style == PrisvaDesignStyle.oledCinema,
                customAccentColor: seed,
              );
              expect(
                _contrastRatio(tokens.textPrimary, tokens.canvas),
                greaterThanOrEqualTo(7.0),
              );
              expect(
                _contrastRatio(tokens.onAccent, tokens.accentPrimary),
                greaterThanOrEqualTo(4.5),
              );
            }
          },
        );
      }
    }
  });

  group('MediaItem Release-Date Guard', () {
    final today = DateTime(2026, 12, 5);

    test('released movie passes isReleased and is not upcoming', () {
      final item = MediaItem(
        id: '1',
        title: 'Released',
        type: MediaType.movie,
        year: 2024,
        rating: 8.5,
        genres: const ['Sci-Fi'],
        qualityBadge: '4K',
        releaseDate: DateTime(2024, 3, 1),
        accentColors: const [Color(0xFF111111), Color(0xFF222222)],
      );
      expect(item.isReleased(today), isTrue);
      expect(item.isUpcoming(today), isFalse);
    });

    test('future movie fails isReleased and reports exact remaining days', () {
      final item = MediaItem(
        id: '2',
        title: 'Upcoming',
        type: MediaType.movie,
        year: 2026,
        rating: 0,
        genres: const ['Sci-Fi'],
        qualityBadge: 'IMAX',
        releaseDate: DateTime(2026, 12, 18),
        accentColors: const [Color(0xFF111111), Color(0xFF222222)],
      );
      expect(item.isReleased(today), isFalse);
      expect(item.isUpcoming(today), isTrue);
      expect(item.daysUntilRelease(today), 13);
      expect(item.formattedReleaseBadge(), 'DEC 18');
    });

    test('Custom Canvas and Surface colors apply regardless of Dark/Light brightness and preserve WCAG contrast', () {
      final customInDark = PrisvaTokens.resolve(
        brightness: Brightness.dark,
        mood: PrisvaMood.platinum,
        customCanvasColor: const Color(0xFFEFF3F8),
        customSurfaceColor: const Color(0xFFFFFFFF),
      );
      expect(customInDark.canvas, const Color(0xFFEFF3F8));
      expect(customInDark.surface, const Color(0xFFFFFFFF));
      expect(
        _contrastRatio(customInDark.textPrimary, customInDark.canvas),
        greaterThanOrEqualTo(7.0),
      );
      expect(
        _contrastRatio(customInDark.textSecondary, customInDark.surface),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('Custom Canvas and Surface colors apply regardless of Dark/Light brightness and preserve WCAG contrast', () {
      final customInDark = PrisvaTokens.resolve(
        brightness: Brightness.dark,
        mood: PrisvaMood.platinum,
        customCanvasColor: const Color(0xFFEFF3F8),
        customSurfaceColor: const Color(0xFFFFFFFF),
      );
      expect(customInDark.canvas, const Color(0xFFEFF3F8));
      expect(customInDark.surface, const Color(0xFFFFFFFF));
      expect(
        _contrastRatio(customInDark.textPrimary, customInDark.canvas),
        greaterThanOrEqualTo(7.0),
      );
      expect(
        _contrastRatio(customInDark.textSecondary, customInDark.surface),
        greaterThanOrEqualTo(4.5),
      );
    });
  });
}
