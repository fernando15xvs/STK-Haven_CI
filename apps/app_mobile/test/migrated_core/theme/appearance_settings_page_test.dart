import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:gym_tracker/features/profile/presentation/pages/appearance_settings_page.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => const SettingsState();
  @override
  Future<void> setAppearance(AppearanceSettings appearance) async {
    state = state.copyWith(appearance: appearance);
  }
}

class _App extends ConsumerWidget {
  const _App();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appearance = ref.watch(settingsProvider).appearance;
    return MaterialApp(
      theme: AppearanceTheme.build(appearance, Brightness.light),
      darkTheme: AppearanceTheme.build(appearance, Brightness.dark),
      themeMode: AppearanceTheme.mode(appearance.mode),
      themeAnimationDuration: Duration.zero,
      home: const AppearanceSettingsPage(),
    );
  }
}

void main() {
  testWidgets(
    'compact phone allows changing mode and all eight accents without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = ProviderContainer(
        overrides: [settingsProvider.overrideWith(_Settings.new)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const _App()),
      );
      await tester.ensureVisible(find.text('Claro'));
      await tester.tap(find.text('Claro'));
      await tester.pumpAndSettle();
      expect(
        container.read(settingsProvider).appearance.mode,
        AppThemeMode.light,
      );
      await tester.ensureVisible(find.text('Pizarra'));
      await tester.tap(find.text('Pizarra'));
      await tester.pumpAndSettle();
      expect(
        container.read(settingsProvider).appearance.accent,
        AppAccent.slate,
      );
      // ListView may dispose the offscreen mode section after scrolling.
      // Verify every accent option, not the number of offscreen widgets.
      for (final label in [
        'Zafiro',
        'Amatista',
        'Esmeralda',
        'Océano',
        'Rosa',
        'Ámbar',
        'Coral',
        'Pizarra',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      // scrollUntilVisible can stop as soon as a lazy child is built,
      // even if its tap target is still below the viewport. Always reveal
      // the exact control and settle before tapping it.
      Future<void> reveal(Finder target, double delta) async {
        await tester.scrollUntilVisible(
          target, delta, scrollable: find.byType(Scrollable),
        );
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        expect(target.hitTestable(), findsOneWidget);
      }

      expect(find.text('VISTA PREVIA'), findsNothing);
      final relief = find.widgetWithText(SwitchListTile, 'Relieve sutil en tarjetas');
      final oled = find.widgetWithText(SwitchListTile, 'Negro puro OLED');
      final borders=find.byKey(const ValueKey('appearance_card_borders'));
      await reveal(borders,200);
      await tester.tap(borders.hitTestable());
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).appearance.showCardBorders,isFalse);
      expect(container.read(settingsProvider).appearance.cardStyle,AppCardStyle.elevated);
      await reveal(relief, 200);
      expect(oled, findsNothing);

      await reveal(find.text('Oscuro'), -250);
      await tester.tap(find.text('Oscuro').hitTestable());
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).appearance.mode, AppThemeMode.dark);
      await reveal(oled, 200);
      await tester.tap(oled.hitTestable());
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).appearance.oledBlack, true);

      await reveal(find.text('Claro'), -250);
      await tester.tap(find.text('Claro').hitTestable());
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).appearance.mode, AppThemeMode.light);
      await reveal(relief, 200);
      expect(oled, findsNothing);
      expect(container.read(settingsProvider).appearance.oledBlack, true);

      // Returning to dark must restore the previous preference, not reset it.
      await reveal(find.text('Oscuro'), -250);
      await tester.tap(find.text('Oscuro').hitTestable());
      await tester.pumpAndSettle();
      await reveal(oled, 200);
      expect(tester.widget<SwitchListTile>(oled).value, isTrue);
      await tester.tap(oled.hitTestable());
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).appearance.oledBlack, isFalse);
      expect(container.read(settingsProvider).appearance.showCardBorders,isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
