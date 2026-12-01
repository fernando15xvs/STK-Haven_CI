import 'package:core/domain/models/body_measurement.dart';
import 'body_measurement_history.dart';

enum MeasurementMetric {
  weight('Peso', 'kg'),
  height('Altura','cm'),
  bodyFat('Grasa corporal', '%'),
  shoulders('Contorno de hombros', 'cm'),
  chest('Tórax', 'cm'),
  neck('Cuello', 'cm'),
  leftForearm('Antebrazo izquierdo', 'cm'),
  rightForearm('Antebrazo derecho', 'cm'),
  leftCalf('Pantorrilla izquierda', 'cm'),
  rightCalf('Pantorrilla derecha', 'cm'),
  waist('Cintura', 'cm'),
  hips('Cadera', 'cm'),
  leftArm('Brazo izquierdo', 'cm'),
  rightArm('Brazo derecho', 'cm'),
  leftLeg('Muslo izquierdo', 'cm'),
  rightLeg('Muslo derecho', 'cm'),
  calves('Pantorrillas (registro antiguo)', 'cm');

  final String label;
  final String unit;
  const MeasurementMetric(this.label, this.unit);
  double? value(BodyMeasurement m) => switch (this) {
    weight => m.weightKg,
    height => m.heightCm,
    bodyFat => m.bodyFatPercentage,
    shoulders => m.shouldersCm,
    chest => m.chestCm,
    neck => m.neckCm,
    leftForearm => m.leftForearmCm,
    rightForearm => m.rightForearmCm,
    leftCalf => m.leftCalfCm,
    rightCalf => m.rightCalfCm,
    waist => m.waistCm,
    hips => m.hipsCm,
    leftArm => m.leftArmCm,
    rightArm => m.rightArmCm,
    leftLeg => m.leftLegCm,
    rightLeg => m.rightLegCm,
    calves => m.calvesCm,
  };
}

class MeasurementPoint {
  final DateTime date;
  final double value;
  const MeasurementPoint(this.date, this.value);
}

class MeasurementProgress {
  final List<MeasurementPoint> points;
  MeasurementProgress(
    Iterable<BodyMeasurement> measurements,
    MeasurementMetric metric, {
    DateTime? asOf,
    DateTime? from,
  }) : points = List.unmodifiable(
        BodyMeasurementHistory(measurements,asOf:asOf).observations(metric.value,
          valid: metric == MeasurementMetric.bodyFat ? BodyMeasurementHistory.bodyFat : null)
        .where((value)=>from==null||!value.date.isBefore(from))
        .map((value) => MeasurementPoint(value.date,value.value)),
      );
  bool get canCompare =>
      points.length >= 2 && points.last.date.isAfter(points.first.date);
  double? get change =>
      canCompare ? points.last.value - points.first.value : null;
  double? get changePercent =>
      canCompare ? change! / points.first.value * 100 : null;
}

/// Calendar months (not 30-day blocks); clamp to the destination month's end.
DateTime nextMeasurementDate(
  DateTime latest,
  int months, {
  int hour = 9,
  int minute = 0,
}) {
  if (months < 1 || months > 3) throw ArgumentError.value(months, 'months');
  final lastDay = DateTime(latest.year, latest.month + months + 1, 0).day;
  return DateTime(
    latest.year,
    latest.month + months,
    latest.day > lastDay ? lastDay : latest.day,
    hour,
    minute,
  );
}
