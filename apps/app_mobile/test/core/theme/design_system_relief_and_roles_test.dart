import 'package:core/domain/models/appearance_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:gym_tracker/core/theme/app_font_family.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';

void main() {
  test('relief follows the switch independently of style, accent and mode', () {
    for (final style in AppUiStyle.values) {
      for (final accent in AppAccent.values) {
        for (final brightness in Brightness.values) {
          for (final oled in [false, true]) {
            for (final cardStyle in AppCardStyle.values) {
              final settings = AppearanceSettings(uiStyle: style, accent: accent,
                oledBlack: oled, cardStyle: cardStyle);
              final colors = AppColors.from(settings, brightness);
              final theme = AppearanceTheme.build(settings, brightness);
              final elevated = cardStyle == AppCardStyle.elevated;
              expect(colors.elevatedCards, elevated);
              expect(colors.shadows.isNotEmpty, elevated);
              expect(theme.cardTheme.elevation, elevated ? 2 : 0);
            }
          }
        }
      }
    }
  });

  test('explicit and Material typography use one role scale and selected family', () {
    for (final font in AppFontFamily.values) {
      final text = AppearanceTheme.build(AppearanceSettings(fontFamily: font),
          Brightness.light).textTheme;
      for (final pair in [
        (text.displayLarge, AppTypography.displayLarge),
        (text.titleMedium, AppTypography.headlineSmall),
        (text.bodyLarge, AppTypography.bodyLarge),
        (text.bodyMedium, AppTypography.bodyMedium),
        (text.bodySmall, AppTypography.bodySmall),
        (text.labelMedium, AppTypography.labelMedium),
      ]) {
        expect(pair.$1!.fontSize, pair.$2.fontSize);
        expect(pair.$1!.fontWeight, pair.$2.fontWeight);
        expect(pair.$1!.fontFamily, appFontFamilyName(font));
        expect(pair.$1!.height, pair.$2.height);
        expect(pair.$1!.fontVariations, pair.$2.fontVariations);
      }
    }
  });

  for (final style in AppUiStyle.values) {
    testWidgets('relief does not change card geometry in ${style.name}', (tester) async {
      Future<void> pump(AppCardStyle finish) async {
        await tester.pumpWidget(MaterialApp(
          theme: AppearanceTheme.build(AppearanceSettings(uiStyle: style,
            cardStyle: finish), Brightness.light),
          themeAnimationDuration: Duration.zero,
          home: const Scaffold(body: Center(child: PremiumCard(
            key: ValueKey('sample'), child: Text('Agua'),
          ))),
        ));
        await tester.pumpAndSettle();
      }
      await pump(AppCardStyle.flat);
      final card = find.byKey(const ValueKey('sample'));
      final size = tester.getSize(card);
      final surface = find.descendant(of: card, matching: find.byType(AnimatedContainer));
      expect((tester.widget<AnimatedContainer>(surface).decoration as BoxDecoration).boxShadow, isEmpty);
      await pump(AppCardStyle.elevated);
      expect(tester.getSize(card), size);
      expect((tester.widget<AnimatedContainer>(surface).decoration as BoxDecoration).boxShadow, isNotEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
