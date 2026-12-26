import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:core/domain/models/body_measurement.dart';
import 'package:core/features/progress/domain/measurement_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/body_measurement_silhouette.dart';
import 'package:gym_tracker/core/theme/components/metric_tile.dart';

// A ListView builds its children and their LayoutBuilders lazily. A chart
// outside the viewport is not missing from the page; exercise real scrolling
// before verifying its painted area and selected record.
Future<void> reveal(WidgetTester tester, Finder target) async {
  final scrollable = find.descendant(
    of: find.byType(MeasurementMuscleDetailPage),
    matching: find.byType(Scrollable),
  );
  expect(scrollable, findsOneWidget);
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, 120, scrollable: scrollable);
    await tester.pumpAndSettle();
  }
  expect(target, findsOneWidget);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
}

void main() {
  test('measurement points are chronological, latest always last', () {
    final now = DateTime(2026, 11, 14);
    final history = MeasurementProgress([
      BodyMeasurement(id: 'latest', date: now, chestCm: 118),
      BodyMeasurement(id: 'old', date: now.subtract(const Duration(days: 14)), chestCm: 110),
    ], MeasurementMetric.chest);
    expect(history.points.map((p) => p.value).toList(), [110, 118]);
  });

  testWidgets('detail separates prior value and delta without positive health judgement',
      (tester) async {
    final now = DateTime(2026, 11, 14);
    await tester.pumpWidget(MaterialApp(
      home: MeasurementMuscleDetailPage(
        metric: MeasurementMetric.chest,
        measurements: [
          BodyMeasurement(id: 'old', date: now.subtract(const Duration(days: 14)), chestCm: 110),
          BodyMeasurement(id: 'new', date: now, chestCm: 118),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Medida anterior'), findsOneWidget);
    expect(find.byType(AppMetricGroup), findsOneWidget);
    expect(find.text('110,0 cm'), findsWidgets);
    expect(find.text('+8,0 cm'), findsWidgets);
    final period = find.byKey(const Key('measurement_detail_period'));
    await reveal(tester, period);
    expect(tester.widget<AppSelectMenu<int?>>(period).value, isNull);
    final chart = find.byKey(const Key('measurement_detail_chart'));
    await reveal(tester, chart);
    final selected = find.byKey(const Key('measurement_chart_selected_record'));
    await reveal(tester, selected);
    expect(tester.widget<Text>(selected).data, '118,0 cm · 14/11/2026');
    final recent=find.text('Registros recientes');
    await reveal(tester, recent);
    expect(find.text('118,0 cm'),findsWidgets);
    expect(find.text('110,0 cm'),findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing metric has no invented value or chart', (tester) async {
    await tester.pumpWidget(MaterialApp(home: MeasurementMuscleDetailPage(
      metric: MeasurementMetric.chest,
      measurements: [BodyMeasurement(id:'partial',date:DateTime(2026,11,14),heightCm:178)],
    )));
    await tester.pumpAndSettle();
    expect(find.text('Sin registro'),findsOneWidget);
    await reveal(tester,find.text('Sin registros en este período.'));
    expect(find.byKey(const Key('measurement_detail_chart')),findsNothing);
    expect(tester.takeException(),isNull);
  });

  testWidgets('unchanged waist is neutral and chronological chart still visible',
      (tester) async {
    final now = DateTime(2026, 11, 14);
    await tester.pumpWidget(MaterialApp(
      home: MeasurementMuscleDetailPage(
        metric: MeasurementMetric.waist,
        measurements: [
          BodyMeasurement(id: 'old', date: now.subtract(const Duration(days: 14)), waistCm: 82),
          BodyMeasurement(id: 'new', date: now, waistCm: 82),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Sin cambio'), findsWidgets);
    await reveal(tester, find.byKey(const Key('measurement_detail_chart')));
    final selected = find.byKey(const Key('measurement_chart_selected_record'));
    await reveal(tester, selected);
    expect(tester.widget<Text>(selected).data, '82,0 cm · 14/11/2026');
    expect(tester.takeException(), isNull);
  });
}
