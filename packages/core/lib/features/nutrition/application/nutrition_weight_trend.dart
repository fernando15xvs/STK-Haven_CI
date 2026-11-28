import 'package:core/domain/models/body_measurement.dart';
import 'package:core/features/progress/domain/body_measurement_history.dart';

/// Neutral, read-only comparison of two actual dated weight records.
/// Medidas is the only source of truth; no predicted or invented points.
class NutritionWeightTrend {
  const NutritionWeightTrend({
    required this.previousWeightKg,
    required this.latestWeightKg,
    required this.previousDate,
    required this.latestDate,
    required this.previousRecordId,
    required this.latestRecordId,
  });

  final double previousWeightKg;
  final double latestWeightKg;
  final DateTime previousDate;
  final DateTime latestDate;
  final String previousRecordId;
  final String latestRecordId;

  double get differenceKg => latestWeightKg-previousWeightKg;

  /// Same-day edits are not treated as a longitudinal trend; use the most
  /// recent valid entry from each distinct calendar day.
  static bool eligibleWeight(double value) => value.isFinite && value>=35 && value<=300;

  static NutritionWeightTrend? fromRecords(Iterable<BodyMeasurement> records,
      {DateTime? asOf}) {
    final values=BodyMeasurementHistory(records,asOf:asOf)
      .dailyObservations((row)=>row.weightKg,valid:eligibleWeight);
    if(values.length<2)return null;
    final newest=values.last,previous=values[values.length-2];
    return NutritionWeightTrend(
      previousWeightKg:previous.value,
      latestWeightKg:newest.value,
      previousDate:previous.date,
      latestDate:newest.date,
      previousRecordId:previous.recordId,
      latestRecordId:newest.recordId,
    );
  }
}
