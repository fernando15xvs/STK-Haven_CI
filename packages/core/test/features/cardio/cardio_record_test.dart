import 'dart:convert';

import 'package:core/features/cardio/domain/cardio_record.dart';
import 'package:test/test.dart';

void main() {
  final machine = CardioMachineSnapshot(
    type: CardioMachineType.treadmill,
    gymId: 'gym-a',
    machineId: 'machine-b',
    displayName: 'Console B',
  );

  CardioSegmentRecord segment(String id, {CardioReading? distance}) =>
      CardioSegmentRecord(
        id: id,
        durationSeconds: 120,
        readings: {
          if (distance != null) CardioMetric.distance: distance,
        },
      );

  CardioReading reading(CardioUnit unit, double value) =>
      CardioReading(unit: unit, value: value);

  test('console summary round-trips without fabricating distance', () {
    final original = CardioRecord(
      id: 'cardio-1',
      machine: machine,
      summaryDurationSeconds: 300,
      summaryReadings: {
        CardioMetric.speed: reading(CardioUnit.kilometersPerHour, 4),
        CardioMetric.incline: reading(CardioUnit.percentGrade, -1),
      },
    );
    final json = jsonDecode(jsonEncode(original.toJson()))
        as Map<String, dynamic>;
    final restored = CardioRecord.fromJson(json);
    expect(restored.toJson(), original.toJson());
    expect(restored.recordedDurationSeconds, 300);
    expect(restored.recordedDistanceMeters, isNull);
    expect(restored.machine.machineId, 'machine-b');
  });

  test('segment distances can use different explicit distance units', () {
    final record = CardioRecord(
      id: 'cardio-2',
      machine: machine,
      segments: [
        segment('s1', distance: reading(CardioUnit.meters, 250)),
        segment('s2', distance: reading(CardioUnit.kilometers, 0.5)),
        segment('s3', distance: reading(CardioUnit.miles, 0.25)),
      ],
    );
    expect(record.recordedDurationSeconds, 360);
    expect(record.recordedDistanceMeters, closeTo(1152.336, 0.00001));
  });

  test('summary and segments are never double-counted', () {
    final record = CardioRecord(
      id: 'cardio-3',
      machine: machine,
      summaryDurationSeconds: 240,
      summaryReadings: {
        CardioMetric.distance: reading(CardioUnit.meters, 700),
      },
      segments: [
        segment('s1', distance: reading(CardioUnit.meters, 250)),
        segment('s2', distance: reading(CardioUnit.meters, 300)),
      ],
    );
    expect(record.segmentDurationSeconds, 240);
    expect(record.recordedDurationSeconds, 240);
    expect(record.recordedDistanceMeters, 700);
    expect(CardioRecord.fromJson(record.toJson()).toJson(), record.toJson());
  });

  test('incomplete elapsed or metric coverage is not a distance total', () {
    final partial = CardioRecord(
      id: 'cardio-4',
      machine: machine,
      summaryDurationSeconds: 300,
      segments: [
        segment('s1', distance: reading(CardioUnit.meters, 300)),
      ],
    );
    expect(partial.recordedDistanceMeters, isNull);
    final missing = CardioRecord(
      id: 'cardio-5',
      machine: machine,
      segments: [
        segment('s1', distance: reading(CardioUnit.meters, 300)),
        segment('s2'),
      ],
    );
    expect(missing.recordedDistanceMeters, isNull);
  });

  test('explicit zero distance differs from absent distance', () {
    final record = CardioRecord(
      id: 'cardio-6',
      machine: machine,
      segments: [segment('s1', distance: reading(CardioUnit.meters, 0))],
    );
    expect(record.recordedDistanceMeters, 0);
  });

  test('rejects invalid readings and cross-metric units', () {
    for (final value in [double.nan, double.infinity, -1.0]) {
      expect(() => reading(CardioUnit.meters, value), throwsArgumentError);
    }
    expect(
      () => reading(CardioUnit.secondsPerKilometer, 0),
      throwsArgumentError,
    );
    expect(
      () => CardioSegmentRecord(
        id: 's1',
        durationSeconds: 120,
        readings: {CardioMetric.distance: reading(CardioUnit.level, 2)},
      ),
      throwsArgumentError,
    );
  });

  test('rejects missing duration, duplicate segment IDs and inconsistent duration', () {
    expect(
      () => CardioRecord(id: 'empty', machine: machine),
      throwsArgumentError,
    );
    expect(
      () => CardioRecord(
        id: 'duplicate',
        machine: machine,
        segments: [segment('s1'), segment('s1')],
      ),
      throwsArgumentError,
    );
    expect(
      () => CardioRecord(
        id: 'inconsistent',
        machine: machine,
        summaryDurationSeconds: 60,
        segments: [segment('s1')],
      ),
      throwsArgumentError,
    );
  });

  test('records own immutable copies of inputs', () {
    final readings = {CardioMetric.distance: reading(CardioUnit.meters, 300)};
    final segments = [
      CardioSegmentRecord(id: 's1', durationSeconds: 120, readings: readings),
    ];
    final record = CardioRecord(
      id: 'immutable',
      machine: machine,
      segments: segments,
    );
    readings.clear();
    segments.clear();
    expect(record.recordedDistanceMeters, 300);
    expect(() => record.segments.clear(), throwsUnsupportedError);
    expect(
      () => record.segments.single.readings.clear(),
      throwsUnsupportedError,
    );
  });

  test('unsupported schema does not silently lose historical data', () {
    expect(
      () => CardioRecord.fromJson({'version': 99}),
      throwsFormatException,
    );
  });
}
