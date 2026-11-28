import 'package:core/domain/models/body_measurement.dart';
import 'package:core/features/progress/domain/body_measurement_history.dart';
import 'package:core/features/progress/domain/measurement_progress.dart';
import 'package:core/features/nutrition/application/latest_body_measurements.dart';
import 'package:test/test.dart';

void main(){
  final earlier=DateTime(2026,10,1),latest=DateTime(2026,11,1);
  test('one chronology and deterministic provenance across partial records',(){
    final rows=[
      BodyMeasurement(id:'a',date:earlier,weightKg:76,heightCm:178,waistCm:80,hipsCm:100),
      BodyMeasurement(id:'b',date:latest,weightKg:75,bodyFatPercentage:18),
      BodyMeasurement(id:'c',date:latest,weightKg:74),
      BodyMeasurement(id:'d',date:latest.add(const Duration(days:1)),waistCm:77,bodyFatPercentage:101),
    ];
    final index=BodyMeasurementHistory(rows);
    final value=index.latest((r)=>r.weightKg)!;
    expect(value.latest.recordId,'c');
    expect(value.previous!.recordId,'a');
    expect(value.difference,-2);
    expect(index.latest(BodyMeasurementHistory.waistHipRatio)!.latest.value,0.8);
    expect(MeasurementProgress(rows,MeasurementMetric.weight).points.last.value,74);
    final nutrition=LatestBodyMeasurements.fromRecords(rows.reversed);
    expect(nutrition.weightKg!.recordId,'c');
    expect(nutrition.heightCm!.recordId,'a');
    expect(nutrition.bodyFatPercentage!.recordId,'b');
    expect(MeasurementProgress(rows,MeasurementMetric.bodyFat).points.single.value,18);
    expect(rows.first.id,'a');
  });
  test('eligibility remains domain-specific, cutoff does not modify history',(){
    final rows=[
      BodyMeasurement(id:'eligible',date:earlier,weightKg:70,heightCm:175),
      BodyMeasurement(id:'outside-nutrition',date:latest,weightKg:32),
    ];
    expect(BodyMeasurementHistory(rows).latest((r)=>r.weightKg)!.latest.value,32);
    expect(LatestBodyMeasurements.fromRecords(rows).weightKg!.value,70);
    expect(BodyMeasurementHistory(rows,asOf:earlier).latest((r)=>r.weightKg)!.latest.value,70);
  });
}
