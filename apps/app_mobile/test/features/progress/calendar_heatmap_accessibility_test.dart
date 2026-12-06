import 'package:gym_tracker/core/theme/app_palette.dart';
import 'package:core/domain/models/appearance_settings.dart';
import 'package:core/features/progress/application/calendar_heatmap_calculator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/calendar_heatmap_card.dart';

void main() {
  final monday = DateTime(2026, 11, 2);
  final snapshot = CalendarHeatmapSnapshot(
    startDate: monday,
    endDate: DateTime(2026, 11, 8),
    days: List.generate(
      7,
      (index) => CalendarHeatmapDay(
        date: DateTime(2026, 11, 2 + index),
        workoutCount: index == 1 ? 2 : 0,
        isInPeriod: true,
      ),
    ),
    activeDays: 1,
    totalWorkouts: 2,
  );

  for (final brightness in [Brightness.light, Brightness.dark]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets(
        'calendar 320px ${brightness.name} / text ${scale.toStringAsFixed(1)} '
        'reads weekdays and original day counts',
        (tester) async {
          tester.view.physicalSize = const Size(320, 720);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final semantics = tester.ensureSemantics();
          try {
            final colors = AppColors.from(
              AppearanceSettings(
                accent: AppAccent.violet,
                oledBlack: brightness == Brightness.dark,
              ),
              brightness,
            );
            await tester.pumpWidget(MaterialApp(
              theme: ThemeData(
                brightness: brightness,
                fontFamily: 'Outfit',
                extensions: [colors],
              ),
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: CalendarHeatmapCard(
                      snapshot: snapshot,
                      periodLabel: '7D',
                    ),
                  ),
                ),
              ),
            ));
            await tester.pumpAndSettle();

            for (final spoken in [
              'Lunes', 'Martes', 'Miércoles', 'Jueves',
              'Viernes', 'Sábado', 'Domingo',
            ]) {
              expect(find.bySemanticsLabel(spoken), findsOneWidget);
            }
            expect(
              find.bySemanticsLabel('3 nov 2026 · 2 sesiones'),
              findsOneWidget,
            );
            expect(
              find.bySemanticsLabel('2 nov 2026 · sin sesión'),
              findsOneWidget,
            );
            expect(find.text('Días con sesión'), findsOneWidget);
            expect(find.descendant(of:find.byKey(const ValueKey('calendar_active_days')),
              matching:find.text('1')), findsOneWidget);
            expect(find.descendant(of:find.byKey(const ValueKey('calendar_total_sessions')),
              matching:find.text('2')), findsOneWidget);
            expect(find.byType(SingleChildScrollView),findsOneWidget);
            final firstGlyph = tester.widget<Text>(find.text('L'));
            expect(firstGlyph.style?.fontFamily, isNull, reason: 'Widget text inherits font from Material theme');
            expect(firstGlyph.style?.color, colors.textSecondary);
            expect(tester.takeException(), isNull);
          } finally {
            semantics.dispose();
          }
        },
      );
    }
  }

  testWidgets('equal activity totals show one numeric tile; zero has empty state',(tester)async{
    for(final count in [0,1,16]) {
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:AppActivityTotals(days:count,sessions:count))));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calendar_total_sessions')),findsNothing);
      if(count==0) {
        expect(find.byKey(const ValueKey('calendar_no_activity')),findsOneWidget);
        expect(find.byKey(const ValueKey('calendar_active_days')),findsNothing);
      } else {
        expect(find.text('$count'),findsOneWidget);
        expect(find.text('Una sesión por día activo'),findsOneWidget);
      }
      expect(tester.takeException(),isNull);
    }
  });

  testWidgets('current month omits unobserved weeks while retaining weekday positions',(tester)async{
    final snapshot=CalendarHeatmapSnapshot.fromSessions(const [],startDate:DateTime(2026,12,1),endDate:DateTime(2026,12,6));
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:ActivityMonthGrid(months:activityMonths(snapshot)))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('activity_week_2026_12_0')),findsOneWidget);
    expect(find.byKey(const ValueKey('activity_week_2026_12_1')),findsNothing);
    expect(tester.takeException(),isNull);
  });

  testWidgets('long rolling calendar uses actual intersecting months, no horizontal scroll',(tester)async{
    final data=CalendarHeatmapSnapshot.fromSessions(const [],
      startDate:DateTime(2026,9,2),endDate:DateTime(2026,11,30));
    final picked=<DateTime>[];
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(
      child:CalendarHeatmapCard(snapshot:data,periodLabel:'3M',onOpenMonth:picked.add),
    ))));
    await tester.pumpAndSettle();
    expect(find.byType(ActivityMonthGrid),findsOneWidget);
    expect(find.text('sept 2026'),findsOneWidget);
    expect(find.text('nov 2026'),findsOneWidget);
    expect(find.byType(SingleChildScrollView),findsOneWidget);
    await tester.tap(find.text('sept 2026'));
    expect(picked,[DateTime(2026,9)]);
    expect(tester.takeException(),isNull);
  });
}
