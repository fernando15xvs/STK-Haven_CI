import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/components/app_weekday_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/routines/presentation/widgets/routine_weekday_selector.dart';

void main() {
  testWidgets('read-only calendar stays in one row and separates habitual from actual', (tester) async {
    for (final width in [320.0, 390.0, 430.0]) {
      for (final scale in [1.0, 1.6, 2.0]) {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
          child: SizedBox(width: width - 32, child: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: AppWeekStrip(days: [
              for (var i = 0; i < 7; i++) AppWeekStripDay(
                weekday: i+1, date: DateTime(2026,11,30+i),
                habitual: i != 2 && i != 6,
                status: i < 3 ? AppWeekDayStatus.completed :
                  i == 3 ? AppWeekDayStatus.adjustedRest : AppWeekDayStatus.planned,
              ),
            ]),
          )),
        ))));
        await tester.pumpAndSettle();
        final first = find.byKey(const ValueKey('app_week_strip_day_1'));
        final last = find.byKey(const ValueKey('app_week_strip_day_7'));
        expect(tester.getTopLeft(first).dy, closeTo(tester.getTopLeft(last).dy, 1));
        expect(find.byWidgetPredicate((w) => w is Semantics &&
          w.properties.label == 'Miércoles · 2/12 · No habitual · Completada'), findsOneWidget);
        expect(tester.widget<Icon>(find.byKey(const ValueKey('app_week_status_4'))).icon,
          Icons.bedtime_outlined);
        if (scale == 1) expect(find.byKey(const ValueKey('app_week_strip_scroll')), findsNothing);
        expect(tester.takeException(), isNull, reason: '$width / $scale');
      }
    }
  });

  testWidgets('weekday selector fits 320/390/430 dp at 100/160/200% text', (tester) async {
    for (final width in <double>[320, 390, 430]) {
      for (final scale in <double>[1, 1.6, 2]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: width - 32,
                  child: MediaQuery(
                    data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                    child: RoutineWeekdaySelector(
                      selectedDays: const {1, 3, 5},
                      onDayTapped: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(find.byType(RoutineWeekdaySelector), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$width dp / $scale text');
      }
    }
  });

  testWidgets('weekday selected state and tap remain accessible', (tester) async {
    final tapped = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SizedBox(
        width: 288,
        child: RoutineWeekdaySelector(
          selectedDays: const {1, 3},
          onDayTapped: tapped.add,
        ),
      )),
    ));
    final monday = tester.widget<Semantics>(
      find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Lunes').first,
    );
    expect(monday.properties.selected, isTrue);
    await tester.tap(find.text('L'));
    expect(tapped, [1]);
  });
}
