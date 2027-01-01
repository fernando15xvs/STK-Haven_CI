import 'dart:convert';

/// Recorded cardio observations, independent of strength series and targets.
/// Units describe the actual console reading, not a recommended setting.
enum CardioMachineType {
  treadmill,
  stationaryBike,
  recumbentBike,
  elliptical,
  rowingMachine,
  stairClimber,
  airBike,
  skiErg,
  armErgometer,
  outdoor,
  other;

  /// Typical console fields, not instructions or assumed machine capabilities.
  /// Other models can expose different readings; absence always remains valid.
  Set<CardioMetric> get commonMetrics => switch (this) {
        CardioMachineType.treadmill => {
            CardioMetric.distance, CardioMetric.speed, CardioMetric.incline,
            CardioMetric.pace,
          },
        CardioMachineType.stationaryBike ||
        CardioMachineType.recumbentBike ||
        CardioMachineType.airBike => {
            CardioMetric.distance, CardioMetric.speed, CardioMetric.resistance,
            CardioMetric.power, CardioMetric.cadence,
          },
        CardioMachineType.elliptical => {
            CardioMetric.distance, CardioMetric.resistance, CardioMetric.incline,
            CardioMetric.cadence, CardioMetric.power,
          },
        CardioMachineType.rowingMachine || CardioMachineType.skiErg => {
            CardioMetric.distance, CardioMetric.pace, CardioMetric.resistance,
            CardioMetric.cadence, CardioMetric.power,
          },
        CardioMachineType.stairClimber => {
            CardioMetric.steps, CardioMetric.floors, CardioMetric.resistance,
            CardioMetric.cadence,
          },
        CardioMachineType.armErgometer => {
            CardioMetric.cadence, CardioMetric.resistance, CardioMetric.power,
            CardioMetric.distance,
          },
        CardioMachineType.outdoor => {
            CardioMetric.distance, CardioMetric.speed, CardioMetric.pace,
            CardioMetric.steps,
          },
        CardioMachineType.other => CardioMetric.values.toSet(),
      };
}

enum CardioUnit {
  meters,
  kilometers,
  miles,
  kilometersPerHour,
  milesPerHour,
  metersPerSecond,
  percentGrade,
  degrees,
  level,
  watts,
  revolutionsPerMinute,
  strokesPerMinute,
  stepsPerMinute,
  steps,
  floors,
  secondsPerKilometer,
  secondsPerMile,
  secondsPer500Meters,
}

enum CardioMetric {
  distance,
  speed,
  incline,
  resistance,
  power,
  cadence,
  steps,
  floors,
  pace;

  Set<CardioUnit> get allowedUnits => switch (this) {
        CardioMetric.distance => {
            CardioUnit.meters,
            CardioUnit.kilometers,
            CardioUnit.miles,
          },
        CardioMetric.speed => {
            CardioUnit.kilometersPerHour,
            CardioUnit.milesPerHour,
            CardioUnit.metersPerSecond,
          },
        CardioMetric.incline => {CardioUnit.percentGrade, CardioUnit.degrees},
        CardioMetric.resistance => {CardioUnit.level},
        CardioMetric.power => {CardioUnit.watts},
        CardioMetric.cadence => {
            CardioUnit.revolutionsPerMinute,
            CardioUnit.strokesPerMinute,
            CardioUnit.stepsPerMinute,
          },
        CardioMetric.steps => {CardioUnit.steps},
        CardioMetric.floors => {CardioUnit.floors},
        CardioMetric.pace => {
            CardioUnit.secondsPerKilometer,
            CardioUnit.secondsPerMile,
            CardioUnit.secondsPer500Meters,
          },
      };
}

/// One explicitly observed value. Absence is represented by no entry, not 0.
final class CardioReading {
  final CardioUnit unit;
  final double value;

  CardioReading({required this.unit, required this.value}) {
    if (!value.isFinite ||
        (value < 0 &&
            unit != CardioUnit.percentGrade &&
            unit != CardioUnit.degrees)) {
      throw ArgumentError.value(value, 'value', 'Invalid console reading');
    }
    if ({
          CardioUnit.secondsPerKilometer,
          CardioUnit.secondsPerMile,
          CardioUnit.secondsPer500Meters,
        }.contains(unit) &&
        value <= 0) {
      throw ArgumentError.value(value, 'value', 'Invalid pace reading');
    }
  }

  factory CardioReading.fromJson(Map<String, Object?> json) => CardioReading(
        unit: CardioUnit.values.byName(json['unit'] as String),
        value: (json['value'] as num).toDouble(),
      );

  Map<String, Object?> toJson() => {'unit': unit.name, 'value': value};
}

Map<CardioMetric, CardioReading> _validatedReadings(
  Map<CardioMetric, CardioReading> readings,
) {
  for (final entry in readings.entries) {
    if (!entry.key.allowedUnits.contains(entry.value.unit)) {
      throw ArgumentError.value(entry.value.unit, entry.key.name,
          'Unit does not belong to metric');
    }
  }
  return Map.unmodifiable(readings);
}

Map<CardioMetric, CardioReading> _readingsFromJson(Object? value) {
  final map = (value as Map).cast<String, Object?>();
  return {
    for (final entry in map.entries)
      CardioMetric.values.byName(entry.key):
          CardioReading.fromJson((entry.value as Map).cast<String, Object?>()),
  };
}

Map<String, Object?> _readingsToJson(
  Map<CardioMetric, CardioReading> readings,
) =>
    {for (final entry in readings.entries) entry.key.name: entry.value.toJson()};

/// Historical machine identity. A changed gym profile cannot rewrite this
/// snapshot. No conversion or inference between unrelated machines.
final class CardioMachineSnapshot {
  final CardioMachineType type;
  final String? gymId;
  final String? machineId;
  final String? displayName;
  final String? gymNameSnapshot;

  CardioMachineSnapshot({
    required this.type,
    this.gymId,
    this.machineId,
    this.displayName,
    this.gymNameSnapshot,
  }) {
    for (final value in [gymId, machineId, displayName, gymNameSnapshot]) {
      if (value != null && value.trim().isEmpty) {
        throw ArgumentError('Blank machine identity');
      }
    }
  }

  factory CardioMachineSnapshot.fromJson(Map<String, Object?> json) =>
      CardioMachineSnapshot(
        type: CardioMachineType.values.byName(json['type'] as String),
        gymId: json['gymId'] as String?,
        machineId: json['machineId'] as String?,
        displayName: json['displayName'] as String?,
        gymNameSnapshot: json['gymNameSnapshot'] as String?,
      );

  Map<String, Object?> toJson() => {
        'type': type.name,
        'gymId': gymId,
        'machineId': machineId,
        'displayName': displayName,
        if (gymNameSnapshot != null) 'gymNameSnapshot': gymNameSnapshot,
      };
}

/// An already-recorded part of cardio, not a timer instruction. Duration is
/// observed elapsed activity; readings must be explicitly supplied. Distance,
/// steps and floors refer to that segment only, not cumulative console totals.
final class CardioSegmentRecord {
  final String id;
  final int durationSeconds;
  final Map<CardioMetric, CardioReading> readings;

  CardioSegmentRecord({
    required this.id,
    required this.durationSeconds,
    Map<CardioMetric, CardioReading> readings = const {},
  }) : readings = _validatedReadings(readings) {
    if (id.trim().isEmpty || durationSeconds <= 0) {
      throw ArgumentError('Invalid recorded segment');
    }
  }

  factory CardioSegmentRecord.fromJson(Map<String, Object?> json) =>
      CardioSegmentRecord(
        id: json['id'] as String,
        durationSeconds: json['durationSeconds'] as int,
        readings: _readingsFromJson(json['readings']),
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'durationSeconds': durationSeconds,
        'readings': _readingsToJson(readings),
      };
}

/// A console summary, a chronological list of non-overlapping recorded
/// segments, or both. Explicit summary readings take precedence, while
/// absent summary readings are never fabricated from average speed or pace.
/// The codec below preserves this value in drafts, history and backups.
final class CardioRecord {
  static const schemaVersion = 1;

  final String id;
  final CardioMachineSnapshot machine;
  final int? summaryDurationSeconds;
  final Map<CardioMetric, CardioReading> summaryReadings;
  final List<CardioSegmentRecord> segments;

  CardioRecord({
    required this.id,
    required this.machine,
    this.summaryDurationSeconds,
    Map<CardioMetric, CardioReading> summaryReadings = const {},
    List<CardioSegmentRecord> segments = const [],
  })  : summaryReadings = _validatedReadings(summaryReadings),
        segments = List.unmodifiable(segments) {
    if (id.trim().isEmpty ||
        (summaryDurationSeconds != null && summaryDurationSeconds! <= 0) ||
        (summaryDurationSeconds == null &&
            (this.segments.isEmpty || this.summaryReadings.isNotEmpty)) ||
        this.segments.map((segment) => segment.id).toSet().length !=
            this.segments.length ||
        (summaryDurationSeconds != null &&
            this.segmentDurationSeconds > summaryDurationSeconds!)) {
      throw ArgumentError('Invalid cardio record or inconsistent duration');
    }
  }

  /// Sum of explicitly logged segments, which may cover only part of a session.
  int get segmentDurationSeconds =>
      segments.fold(0, (sum, segment) => sum + segment.durationSeconds);

  /// Never add the console summary to segment durations.
  int get recordedDurationSeconds =>
      summaryDurationSeconds ?? segmentDurationSeconds;

  /// Aggregate only additive distance and only with full metric coverage.
  /// Use the console total when present; do not assume unlogged segments zero.
  double? get recordedDistanceMeters {
    final explicit = summaryReadings[CardioMetric.distance];
    if (explicit != null) return _meters(explicit);
    if (segments.isEmpty ||
        (summaryDurationSeconds != null &&
            segmentDurationSeconds != summaryDurationSeconds)) {
      return null;
    }
    var total = 0.0;
    for (final segment in segments) {
      final reading = segment.readings[CardioMetric.distance];
      if (reading == null) return null;
      final distance = _meters(reading);
      if (distance == null) return null;
      total += distance;
    }
    return total.isFinite ? total : null;
  }

  static double? _meters(CardioReading reading) {
    final distance = switch (reading.unit) {
      CardioUnit.meters => reading.value,
      CardioUnit.kilometers => reading.value * 1000,
      CardioUnit.miles => reading.value * 1609.344,
      _ => throw StateError('Not a distance unit'),
    };
    return distance.isFinite ? distance : null;
  }

  factory CardioRecord.fromJson(Map<String, Object?> json) {
    if (json['version'] != schemaVersion) {
      throw FormatException('Unsupported cardio record version');
    }
    return CardioRecord(
      id: json['id'] as String,
      machine: CardioMachineSnapshot.fromJson(
        (json['machine'] as Map).cast<String, Object?>(),
      ),
      summaryDurationSeconds: json['summaryDurationSeconds'] as int?,
      summaryReadings: _readingsFromJson(json['summaryReadings']),
      segments: (json['segments'] as List)
          .map((item) => CardioSegmentRecord.fromJson(
                (item as Map).cast<String, Object?>(),
              ))
          .toList(),
    );
  }

  Map<String, Object?> toJson() => {
        'version': schemaVersion,
        'id': id,
        'machine': machine.toJson(),
        'summaryDurationSeconds': summaryDurationSeconds,
        'summaryReadings': _readingsToJson(summaryReadings),
        'segments': segments.map((segment) => segment.toJson()).toList(),
      };
}

/// One codec for draft, Hive history and portable backup. Missing fields in
/// older records decode to an empty list; malformed/newer data is rejected.
final class CardioRecordCodec {
  const CardioRecordCodec._();

  static List<Map<String, Object?>> encode(List<CardioRecord> records) {
    if (records.map((record) => record.id).toSet().length != records.length) {
      throw ArgumentError('Duplicate cardio record identity');
    }
    return records.map((record) => record.toJson()).toList(growable: false);
  }

  static List<CardioRecord> decode(Object? raw) {
    if (raw == null) return const [];
    if (raw is! List) throw const FormatException('Invalid cardio records');
    final records = raw.map((item) {
      if (item is! Map) throw const FormatException('Invalid cardio record');
      return CardioRecord.fromJson(item.cast<String, Object?>());
    }).toList(growable: false);
    encode(records); // Validate identity uniqueness.
    return List.unmodifiable(records);
  }

  static String? encodeStorage(List<CardioRecord> records) =>
      records.isEmpty ? null : jsonEncode(encode(records));

  static List<CardioRecord> decodeStorage(String? raw) =>
      raw == null ? const [] : decode(jsonDecode(raw));
}
