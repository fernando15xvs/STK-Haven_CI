import 'package:flutter/material.dart';
import 'package:core/domain/models/appearance_settings.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/components/action_navigation_group.dart';

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    for (final scale in [1.0, 1.6, 2.0]) {
      for (final mode in ['light','dark','oled']) {
        testWidgets('compact trailing values align at $width / $scale / $mode', (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          for (final accent in AppAccent.values) {
            final brightness = mode == 'light' ? Brightness.light : Brightness.dark;
            final appearance = AppearanceSettings(accent: accent, oledBlack: mode == 'oled');
            await tester.pumpWidget(MaterialApp(
              theme: AppearanceTheme.build(appearance, brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
              home: Scaffold(body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: ActionNavigationGroup(children: [
                  ActionNavigationTile(key: const ValueKey('appearance'),
                    icon: Icons.palette_outlined, title: 'Aspecto',
                    value: 'Automático', compact: true, onTap: () {}),
                  ActionNavigationTile(key: const ValueKey('units'),
                    icon: Icons.fitness_center_outlined, title: 'Entrenamiento y unidades',
                    value: 'kg', compact: true, onTap: () {}),
                  ActionNavigationTile(key: const ValueKey('notifications'),
                    icon: Icons.notifications_none, title: 'Notificaciones',
                    compact: true, onTap: () {}),
                  const ActionNavigationTile(key: ValueKey('disabled'),
                    icon: Icons.lock_outline, title: 'No disponible', value: 'kg',
                    compact: true, onTap: null),
                ]),
              )),
            ));
            await tester.pumpAndSettle();
            Finder tile(String id) => find.byKey(ValueKey(id));
            Finder within(String id, Finder target) => find.descendant(of: tile(id), matching: target);
            Finder arrow(String id) => within(id, find.byIcon(Icons.chevron_right));
            final right = tester.getRect(arrow('notifications')).right;
            final colors = AppColors.of(tester.element(tile('appearance')));
            final ui = AppUiTokens.of(tester.element(tile('appearance')));
            for (final id in ['appearance','units','notifications','disabled']) {
              expect(tester.getRect(arrow(id)).right, closeTo(right, 0.1));
              expect(tester.getRect(tile(id)).right - right, closeTo(ui.cardPadding, 0.1));
              expect(tester.getSize(tile(id)).height, greaterThanOrEqualTo(48));
            }
            for (final (id, value, icon) in [
              ('appearance','Automático',Icons.palette_outlined),
              ('units','kg',Icons.fitness_center_outlined),
            ]) {
              final v = within(id, find.text(value));
              expect(tester.getRect(arrow(id)).left - tester.getRect(v).right, closeTo(AppSpacing.xs, 0.1));
              expect(tester.widget<Text>(v).style!.color, colors.primary);
              expect(tester.widget<Icon>(within(id, find.byIcon(icon))).color, colors.primary);
              expect(AppColors.contrast(colors.primary, colors.surface), greaterThanOrEqualTo(4.5));
            }
            expect(tester.widget<Text>(within('disabled',find.text('kg'))).style!.color, colors.textDisabled);
            expect(tester.widget<Icon>(arrow('notifications')).color, colors.textSecondary);
            for (final d in tester.widgetList<Divider>(find.byType(Divider))) {
              expect(d.indent, ui.cardPadding + 22 + AppSpacing.sm);
              expect(d.endIndent, ui.cardPadding);
            }
            expect(tester.takeException(), isNull, reason: '$accent / $mode / $width / $scale');
          }
        });
      }
    }
  }

  for (final brightness in Brightness.values) {
    testWidgets('grouped action wraps at 320dp and 200% text in $brightness',
        (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(2),
          ),
          child: child!,
        ),
        home: Scaffold(body: SafeArea(child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ActionNavigationGroup(children: [
            ActionNavigationTile(
              key: const ValueKey('enabled_action'),
              icon: Icons.calendar_month_outlined,
              title: 'Tengo menos días disponibles',
              subtitle: 'Ajustar solamente esta semana',
              onTap: () => taps++,
            ),
            const ActionNavigationTile(
              key: ValueKey('disabled_action'),
              icon: Icons.pause_circle_outline,
              title: 'Pausar programa',
              onTap: null,
            ),
          ]),
        ))),
      ));
      final enabled = find.byKey(const ValueKey('enabled_action'));
      final disabled = find.byKey(const ValueKey('disabled_action'));
      expect(tester.getSize(enabled).height, greaterThanOrEqualTo(48));
      expect(find.descendant(of: enabled, matching: find.byIcon(Icons.chevron_right)),
          findsOneWidget);
      await tester.tap(enabled);
      await tester.pumpAndSettle();
      expect(taps, 1);
      await tester.tap(disabled);
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
