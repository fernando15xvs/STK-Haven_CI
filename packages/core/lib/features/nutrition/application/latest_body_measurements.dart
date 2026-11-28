import 'package:core/domain/models/body_measurement.dart';
import 'package:core/features/progress/domain/body_measurement_history.dart';
import 'nutrition_weight_trend.dart';

/// Provenance for a value already entered in Medidas.
class LatestBodyValue {
  const LatestBodyValue({
    required this.value,
    required this.recordId,
    required this.recordedAt,
  });
  final double value;
  final String recordId;
  final DateTime recordedAt;
}

/// Never use the most recent record for BOTH fields: a record can contain
/// only a waist circumference, or a height taken months before the weight.
class LatestBodyMeasurements {
  const LatestBodyMeasurements({this.weightKg, this.heightCm,
    this.bodyFatPercentage});
  final LatestBodyValue? weightKg;
  final LatestBodyValue? heightCm;
  /// Independent from weight/height and never used to invent energy needs.
  final LatestBodyValue? bodyFatPercentage;

  bool get canEstimateEnergy => weightKg != null && heightCm != null;

  /// Detects edits to an existing record ID without recalculating stored plans.
  String get fingerprint =>
      '${weightKg?.recordId}:${weightKg?.value}:'
      '${weightKg?.recordedAt.microsecondsSinceEpoch}/'
      '${heightCm?.recordId}:${heightCm?.value}:'
      '${heightCm?.recordedAt.microsecondsSinceEpoch}';

  factory LatestBodyMeasurements.fromRecords(
    Iterable<BodyMeasurement> records, {DateTime? asOf}
  ) {
    final history = BodyMeasurementHistory(records,asOf:asOf);
    LatestBodyValue? read(BodyValueSelector selector,BodyValueValidator valid) {
      final value=history.latest(selector,valid:valid)?.latest;
      return value==null?null:LatestBodyValue(value:value.value,
        recordId:value.recordId,recordedAt:value.date);
    }
    // Nutrition keeps its own safety/eligibility limits. The history index
    // is shared with Progreso but descriptive records need not be eligible.
    final weight=read((m)=>m.weightKg,NutritionWeightTrend.eligibleWeight);
    final height=read((m)=>m.heightCm,(v)=>v>=120&&v<=230);
    final bodyFat=read((m)=>m.bodyFatPercentage,BodyMeasurementHistory.bodyFat);
    return LatestBodyMeasurements(
      weightKg: weight, heightCm: height, bodyFatPercentage: bodyFat);
  }
}
