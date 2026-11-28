import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/nutrition/application/latest_body_measurements.dart';
import 'package:core/domain/models/body_measurement.dart';
import 'package:core/features/nutrition/application/nutrition_weight_trend.dart';
import 'package:test/test.dart';

void main() {
  BodyMeasurement entry(String id, int day, {double? kg, double? waist}) =>
      BodyMeasurement(
        id:id,date:DateTime(2026,11,day,10),
        weightKg:kg,waistCm:waist,
      );

  test('cutoff, same-day edits, stable ties and partial records share provenance',(){
    final now=DateTime(2026,11,28,12);
    final records=[
      BodyMeasurement(id:'older',date:DateTime(2026,11,26,9),weightKg:85,heightCm:175),
      BodyMeasurement(id:'a',date:DateTime(2026,11,28,8),weightKg:83),
      BodyMeasurement(id:'z',date:DateTime(2026,11,28,8),weightKg:85),
      BodyMeasurement(id:'waist',date:DateTime(2026,11,28,10),waistCm:75),
      BodyMeasurement(id:'future',date:DateTime(2026,11,28,18),weightKg:80,heightCm:180),
    ];
    final body=LatestBodyMeasurements.fromRecords(records.reversed,asOf:now);
    final trend=NutritionWeightTrend.fromRecords(records.reversed,asOf:now)!;
    expect(body.weightKg!.recordId,'z');
    expect(body.heightCm!.recordId,'older');
    expect(trend.latestRecordId,body.weightKg!.recordId);
    expect(trend.previousRecordId,'older');
    expect(FitnessFormatter.formatWeightChange(trend.differenceKg,WeightUnit.kg),'Sin cambio');
    expect(FitnessFormatter.formatWeightChange(-.001,WeightUnit.lb),'Sin cambio');
    expect(FitnessFormatter.formatMeasuredWeight(85,WeightUnit.lb),'187,4 lb');
    expect(FitnessFormatter.formatWeightChange(1,WeightUnit.lb),'+2,2 lb');
    expect(FitnessFormatter.formatWeightChange(-1,WeightUnit.kg),'-1,0 kg');
  });
  test('two actual dated weights are compared, never a waist-only entry', () {
    final trend=NutritionWeightTrend.fromRecords([
      entry('waist',15,waist:77),
      entry('old',10,kg:72),
      entry('new',14,kg:70.8),
    ]);
    expect(trend,isNotNull);
    expect(trend!.previousRecordId,'old');
    expect(trend.latestRecordId,'new');
    expect(trend.differenceKg,closeTo(-1.2,0.00001));
    expect(trend.latestDate.day,14);
  });

  test('same-day edits do not create a fake trend', () {
    final trend=NutritionWeightTrend.fromRecords([
      BodyMeasurement(id:'morning',date:DateTime(2026,11,14,7),weightKg:74),
      BodyMeasurement(id:'evening',date:DateTime(2026,11,14,19),weightKg:75),
    ]);
    expect(trend,isNull);
  });

  test('invalid, absent or only one measurement has no trend', () {
    final actual=entry('actual',12,kg:68);
    expect(NutritionWeightTrend.fromRecords([actual]),isNull);
    expect(NutritionWeightTrend.fromRecords([
      actual,entry('invalid',13,kg:double.nan),
      entry('infinite',14,kg:double.infinity),
      entry('only-waist',15,waist:75),
    ]),isNull);
  });

  test('latest valid record per calendar day is used', () {
    final trend=NutritionWeightTrend.fromRecords([
      entry('old',8,kg:80),
      BodyMeasurement(id:'first-today',date:DateTime(2026,11,12,6),weightKg:79),
      BodyMeasurement(id:'last-today',date:DateTime(2026,11,12,18),weightKg:78),
    ]);
    expect(trend?.latestRecordId,'last-today');
    expect(trend?.previousRecordId,'old');
    expect(trend?.differenceKg,-2);
  });
}
