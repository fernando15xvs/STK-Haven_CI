import 'package:core/features/cardio/domain/cardio_record.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/settings_state.dart';

enum WorkoutSetType {
  mobility,
  warmup,
  approach,
  working,
  stretching,
}

enum WorkoutSide { left, right }

/// Shared legacy records are not evidence of independent sides.
enum RecordedSeriesModality { bilateral, unilateralBySide, unilateralShared }

/// Orthogonal to the stored historical outcome marker.
enum SeriesResolution { pending, completed, partial, skipped, failed }

extension WorkoutSideX on WorkoutSide {
  String get label => switch (this) {
        WorkoutSide.left => 'Izquierda',
        WorkoutSide.right => 'Derecha',
      };

  String get shortLabel => switch (this) {
        WorkoutSide.left => 'I',
        WorkoutSide.right => 'D',
      };
}

extension WorkoutSetTypeX on WorkoutSetType {
  String get label => switch (this) {
        WorkoutSetType.mobility => 'Movilidad',
        WorkoutSetType.warmup => 'Calentamiento',
        WorkoutSetType.approach => 'Aproximación',
        WorkoutSetType.working => 'Efectiva',
        WorkoutSetType.stretching => 'Estiramiento',
      };

  String get shortLabel => switch (this) {
        WorkoutSetType.mobility => 'M',
        WorkoutSetType.warmup => 'C',
        WorkoutSetType.approach => 'A',
        WorkoutSetType.working => 'E',
        WorkoutSetType.stretching => 'S',
      };
}

class WorkoutSet {
  /// Stable identity of a recorded slot; empty only for pre-migration data.
  final String setId;
  final SeriesRecordingMode? recordingMode;
  final bool leftOmitted;
  final bool rightOmitted;
  final double weight;
  final int reps;
  final bool completed;
  /// Explicit recorded action: 'skipped' or 'failed'. Null means no evidence
  /// (legacy/incomplete sets stay pending); never infer from reps or RIR.
  final String? recordedOutcome;
  final int? rir;
  final WorkoutSetType setType;
  final int restSeconds; // fuente de verdad para el timer de descanso
  final bool leftCompleted;
  final bool rightCompleted;

  /// Datos específicos por lado para ejercicios unilaterales.
  ///
  /// Son opcionales para preservar compatibilidad con sesiones históricas.
  /// Cuando un lado no tiene datos detallados, los consumidores usan
  /// [weight], [reps] y [rir] como fallback del registro antiguo/compartido.
  final double? leftWeight;
  final int? leftReps;
  final int? leftRir;
  final double? rightWeight;
  final int? rightReps;
  final int? rightRir;

  /// Descanso entre un lado y el otro. Es independiente de [restSeconds], que
  /// continúa representando el descanso posterior a completar toda la serie.
  final int sideRestSeconds;
  /// Non-mass machine label, never converted into kg or used in mass metrics.
  final String? resistanceLabel,leftResistanceLabel,rightResistanceLabel;
  bool get hasResistanceLabel=>resistanceLabel!=null||leftResistanceLabel!=null||rightResistanceLabel!=null;

  const WorkoutSet({
    this.setId = '',
    this.recordingMode,
    this.leftOmitted = false,
    this.rightOmitted = false,
    required this.weight,
    required this.reps,
    required this.completed,
    this.recordedOutcome,
    this.rir,
    WorkoutSetType setType = WorkoutSetType.working,
    bool warmup = false,
    this.restSeconds = 90,
    this.leftCompleted = false,
    this.rightCompleted = false,
    this.leftWeight,
    this.leftReps,
    this.leftRir,
    this.rightWeight,
    this.rightReps,
    this.rightRir,
    this.sideRestSeconds = 60,
    this.resistanceLabel,this.leftResistanceLabel,this.rightResistanceLabel,
  }) : setType = warmup ? WorkoutSetType.warmup : setType;

  /// Compatibilidad con los cálculos existentes: calentamiento y aproximación
  /// no cuentan como series efectivas.
  bool get warmup => setType != WorkoutSetType.working;

  bool get hasLeftSideData =>
      leftWeight != null || leftReps != null || leftRir != null || leftResistanceLabel != null;
  bool get hasRightSideData =>
      rightWeight != null || rightReps != null || rightRir != null || rightResistanceLabel != null;
  bool get hasDetailedSideData => hasLeftSideData || hasRightSideData;

  double weightForSide(WorkoutSide side) => switch (side) {
        WorkoutSide.left => hasLeftSideData ? (leftWeight ?? weight) : weight,
        WorkoutSide.right =>
          hasRightSideData ? (rightWeight ?? weight) : weight,
      };

  int repsForSide(WorkoutSide side) => switch (side) {
        WorkoutSide.left => hasLeftSideData ? (leftReps ?? reps) : reps,
        WorkoutSide.right => hasRightSideData ? (rightReps ?? reps) : reps,
      };

  int? rirForSide(WorkoutSide side) => switch (side) {
        WorkoutSide.left => hasLeftSideData ? leftRir : rir,
        WorkoutSide.right => hasRightSideData ? rightRir : rir,
      };

  bool completedForSide(WorkoutSide side) => switch (side) {
        WorkoutSide.left => leftCompleted,
        WorkoutSide.right => rightCompleted,
      };

  bool omittedForSide(WorkoutSide side) =>
      side == WorkoutSide.left ? leftOmitted : rightOmitted;

  /// Historical mass evidence. These accessors never fall back across the
  /// shared and side-specific storage formats or turn an absent value into 0.
  ({double weight,int reps})? get recordedSharedPair =>
      completed && weight.isFinite && weight >= 0 && reps > 0
          ? (weight:weight,reps:reps) : null;

  ({double weight,int reps})? recordedPairForSide(WorkoutSide side) {
    final load = side == WorkoutSide.left ? leftWeight : rightWeight;
    final count = side == WorkoutSide.left ? leftReps : rightReps;
    if (!completedForSide(side) || omittedForSide(side) || load == null ||
        count == null || !load.isFinite || load < 0 || count <= 0) return null;
    return (weight:load,reps:count);
  }

  bool hasNonMassRecordFor(RecordedSeriesModality mode) =>
      mode == RecordedSeriesModality.unilateralBySide ? hasResistanceLabel : resistanceLabel != null;

  /// Keep the existing per-series normalization only when both sides have
  /// real observations. Incomplete/ambiguous evidence is missing, not zero.
  double? recordedMassVolumeFor(RecordedSeriesModality mode) {
    if (!completed || hasNonMassRecordFor(mode)) return null;
    final double value;
    if (mode == RecordedSeriesModality.unilateralBySide) {
      final left = recordedPairForSide(WorkoutSide.left);
      final right = recordedPairForSide(WorkoutSide.right);
      if (left == null || right == null) return null;
      value = (left.weight * left.reps + right.weight * right.reps) / 2;
    } else {
      final pair = recordedSharedPair;
      if (pair == null) return null;
      value = pair.weight * pair.reps;
    }
    return value.isFinite && value >= 0 ? value : null;
  }

  bool get hasRecordedWork => completed || leftCompleted || rightCompleted;
  bool get hasRecordedSideEvidence =>
      leftCompleted || rightCompleted || leftOmitted || rightOmitted ||
      (recordingMode == null && hasRecordedWork && hasDetailedSideData);
  bool get hasEvidence => hasRecordedWork || recordedOutcome != null ||
      leftOmitted || rightOmitted;
  SeriesResolution get resolution {
    if (completed) return SeriesResolution.completed;
    if (leftCompleted || rightCompleted) return SeriesResolution.partial;
    if (recordedOutcome == 'skipped' || (leftOmitted && rightOmitted)) {
      return SeriesResolution.skipped;
    }
    if (recordedOutcome == 'failed') return SeriesResolution.failed;
    return SeriesResolution.pending;
  }

  bool get resolved => completed || resolution == SeriesResolution.skipped ||
      resolution == SeriesResolution.failed ||
      ((leftCompleted || leftOmitted) && (rightCompleted || rightOmitted));

  bool get hasRecordedReps => (completed && performanceReps > 0) ||
      (leftCompleted && (leftReps ?? reps) > 0) ||
      (rightCompleted && (rightReps ?? reps) > 0);

  /// Valor conservador usado por la progresión mientras Progreso 2.0 expone
  /// ambos lados por separado. Para unilateral detallado representa el lado
  /// limitante; para registros normales/antiguos conserva los campos clásicos.
  double get performanceWeight {
    if(hasResistanceLabel)return 0;
    if (!hasDetailedSideData) return weight;
    final values = <double>[
      if (leftCompleted) weightForSide(WorkoutSide.left),
      if (rightCompleted) weightForSide(WorkoutSide.right),
    ].where((value) => value > 0).toList(growable: false);
    if (values.isEmpty) return weight;
    return values.reduce((a, b) => a < b ? a : b);
  }

  int get performanceReps {
    if (!hasDetailedSideData) return reps;
    final values = <int>[
      if (leftCompleted) repsForSide(WorkoutSide.left),
      if (rightCompleted) repsForSide(WorkoutSide.right),
    ].where((value) => value > 0).toList(growable: false);
    if (values.isEmpty) return reps;
    return values.reduce((a, b) => a < b ? a : b);
  }

  int? get performanceRir {
    if (!hasDetailedSideData) return rir;

    // When RIR is enabled, both completed sides must carry their own evidence.
    // Missing RIR on one side must never be hidden by the other side's value.
    if (leftCompleted && rirForSide(WorkoutSide.left) == null) return null;
    if (rightCompleted && rirForSide(WorkoutSide.right) == null) return null;

    final values = <int>[
      if (leftCompleted && rirForSide(WorkoutSide.left) != null)
        rirForSide(WorkoutSide.left)!,
      if (rightCompleted && rirForSide(WorkoutSide.right) != null)
        rirForSide(WorkoutSide.right)!,
    ];
    if (values.isEmpty) return null;
    return values.reduce((a, b) => a < b ? a : b);
  }

  /// Raw sum of the work recorded on both sides. This is preserved for future
  /// per-side analytics/export, but it is not used as the legacy-comparable
  /// dashboard volume because old unilateral sessions stored only one shared
  /// value per set.
  double get combinedSideVolume {
    if(hasResistanceLabel)return 0;
    if (!hasDetailedSideData) return weight * reps;
    var total = 0.0;
    if (leftCompleted) {
      total += weightForSide(WorkoutSide.left) * repsForSide(WorkoutSide.left);
    }
    if (rightCompleted) {
      total += weightForSide(WorkoutSide.right) * repsForSide(WorkoutSide.right);
    }
    return total;
  }

  /// Normalized per-set volume used by existing historical charts and PRs.
  /// Detailed unilateral work is averaged across completed sides so enabling
  /// Unilateral Pro does not create an artificial ~2x jump versus legacy data.
  double get performedVolume {
    if(hasResistanceLabel)return 0;
    if (!hasDetailedSideData) return weight * reps;
    var sideCount = 0;
    if (leftCompleted) sideCount++;
    if (rightCompleted) sideCount++;
    if (sideCount == 0) return 0;
    return combinedSideVolume / sideCount;
  }

  double get maxPerformedWeight {
    if(hasResistanceLabel)return 0;
    if (!hasDetailedSideData) return weight;
    final left = leftCompleted ? weightForSide(WorkoutSide.left) : 0.0;
    final right = rightCompleted ? weightForSide(WorkoutSide.right) : 0.0;
    return left > right ? left : right;
  }

  WorkoutSet copyWith({
    String? setId,
    SeriesRecordingMode? recordingMode,
    bool? leftOmitted,
    bool? rightOmitted,
    double? weight,
    int? reps,
    bool? completed,
    String? recordedOutcome,
    bool clearRecordedOutcome = false,
    int? rir,
    WorkoutSetType? setType,
    int? restSeconds,
    bool? leftCompleted,
    bool? rightCompleted,
    double? leftWeight,
    int? leftReps,
    int? leftRir,
    double? rightWeight,
    int? rightReps,
    int? rightRir,
    int? sideRestSeconds,
    String? resistanceLabel,String? leftResistanceLabel,String? rightResistanceLabel,
    bool clearRir = false,
    bool clearLeftRir = false,
    bool clearRightRir = false,
    bool clearLeftPerformance = false,
    bool clearRightPerformance = false,
  }) {
    return WorkoutSet(
      setId: setId ?? this.setId,
      recordingMode: recordingMode ?? this.recordingMode,
      leftOmitted: (leftCompleted ?? this.leftCompleted)
          ? false : (leftOmitted ?? this.leftOmitted),
      rightOmitted: (rightCompleted ?? this.rightCompleted)
          ? false : (rightOmitted ?? this.rightOmitted),
      weight: weight ?? this.weight,
      reps: reps ?? this.reps,
      completed: completed ?? this.completed,
      recordedOutcome: completed == true || clearRecordedOutcome
          ? null
          : (recordedOutcome ?? this.recordedOutcome),
      rir: clearRir ? null : (rir ?? this.rir),
      setType: setType ?? this.setType,
      restSeconds: restSeconds ?? this.restSeconds,
      leftCompleted: leftCompleted ?? this.leftCompleted,
      rightCompleted: rightCompleted ?? this.rightCompleted,
      leftWeight:
          clearLeftPerformance ? null : (leftWeight ?? this.leftWeight),
      leftReps: clearLeftPerformance ? null : (leftReps ?? this.leftReps),
      leftRir: clearLeftPerformance || clearLeftRir
          ? null
          : (leftRir ?? this.leftRir),
      rightWeight:
          clearRightPerformance ? null : (rightWeight ?? this.rightWeight),
      rightReps:
          clearRightPerformance ? null : (rightReps ?? this.rightReps),
      rightRir: clearRightPerformance || clearRightRir
          ? null
          : (rightRir ?? this.rightRir),
      sideRestSeconds: sideRestSeconds ?? this.sideRestSeconds,
      resistanceLabel:resistanceLabel??this.resistanceLabel,
      leftResistanceLabel:clearLeftPerformance?null:leftResistanceLabel??this.leftResistanceLabel,
      rightResistanceLabel:clearRightPerformance?null:rightResistanceLabel??this.rightResistanceLabel,
    );
  }
}

class WorkoutExercise {
  /// Unique occurrence within a workout, independent of the catalog ID.
  final String instanceId;
  final String exerciseId;
  final String? plannedExerciseId;
  final String exerciseNameSnapshot;
  final String muscleGroupSnapshot;
  /// Null denotes a legacy record without captured secondary classification.
  final List<String>? secondaryMusclesSnapshot;
  final List<WorkoutSet> sets;
  final String notes;
  final bool unilateral;
  final UnilateralTarget unilateralTarget;
  final bool preparationUnilateral;
  final PreferredWorkoutSide preferredUnilateralStartSide;
  final bool? sameWeightForBothSides;

  /// Identificador compartido por exactamente dos ejercicios cuando forman
  /// una superserie durante la sesión. `null` significa ejercicio individual.
  final String? supersetGroupId;

  const WorkoutExercise({
    this.instanceId = '',
    required this.exerciseId,
    this.plannedExerciseId,
    required this.exerciseNameSnapshot,
    required this.muscleGroupSnapshot,
    this.secondaryMusclesSnapshot,
    required this.sets,
    this.notes = '',
    this.unilateral = false,
    this.unilateralTarget = UnilateralTarget.other,
    this.preparationUnilateral = true,
    this.preferredUnilateralStartSide = PreferredWorkoutSide.automatic,
    this.sameWeightForBothSides,
    this.supersetGroupId,
  });

  bool get completed => sets.isNotEmpty && sets.every((set) => set.completed);
  bool get isInSuperset => supersetGroupId != null;

  bool get resolved => sets.isNotEmpty && sets.every((set) => set.resolved);
  bool get hasUnilateralSeries => sets.any(usesUnilateralTracking);

  RecordedSeriesModality modalityFor(WorkoutSet set) {
    // Explicit side records take precedence over a legacy exercise-wide flag.
    if (set.hasRecordedSideEvidence) {
      return RecordedSeriesModality.unilateralBySide;
    }
    if (usesUnilateralTracking(set)) {
      return set.completed && !set.hasDetailedSideData
          ? RecordedSeriesModality.unilateralShared
          : RecordedSeriesModality.unilateralBySide;
    }
    return RecordedSeriesModality.bilateral;
  }

  /// Historical reference only for the same exercise identity and set-type
  /// ordinal. Adding preparation slots must not shift effective history.
  WorkoutSet? previousSeriesReference(WorkoutExercise previous, int index) {
    if (exerciseId != previous.exerciseId || index < 0 || index >= sets.length) return null;
    final set = sets[index];
    final ordinal = sets.take(index).where((item) => item.setType == set.setType).length;
    final candidates = previous.sets.where((item) => item.setType == set.setType);
    if (ordinal >= candidates.length) return null;
    final candidate = candidates.elementAt(ordinal);
    if (usesUnilateralTracking(set) != previous.usesUnilateralTracking(candidate)) return null;
    return candidate;
  }

  bool usesUnilateralTracking(WorkoutSet set) {
    if (set.hasRecordedSideEvidence) return true;
    if (set.recordingMode != null) {
      return set.recordingMode == SeriesRecordingMode.unilateral;
    }
    if (!unilateral) return false;
    if (set.setType == WorkoutSetType.warmup ||
        set.setType == WorkoutSetType.approach) {
      return preparationUnilateral;
    }
    return true;
  }

  WorkoutExercise copyWith({
    String? instanceId,
    String? exerciseId,
    String? plannedExerciseId,
    String? exerciseNameSnapshot,
    String? muscleGroupSnapshot,
    List<String>? secondaryMusclesSnapshot,
    List<WorkoutSet>? sets,
    String? notes,
    bool? unilateral,
    UnilateralTarget? unilateralTarget,
    bool? preparationUnilateral,
    PreferredWorkoutSide? preferredUnilateralStartSide,
    bool? sameWeightForBothSides,
    String? supersetGroupId,
    bool clearSupersetGroup = false,
  }) {
    return WorkoutExercise(
      instanceId: instanceId ?? this.instanceId,
      exerciseId: exerciseId ?? this.exerciseId,
      plannedExerciseId:plannedExerciseId??this.plannedExerciseId,
      exerciseNameSnapshot:
          exerciseNameSnapshot ?? this.exerciseNameSnapshot,
      muscleGroupSnapshot: muscleGroupSnapshot ?? this.muscleGroupSnapshot,
      secondaryMusclesSnapshot:secondaryMusclesSnapshot??this.secondaryMusclesSnapshot,
      sets: sets ?? this.sets,
      notes: notes ?? this.notes,
      unilateral: unilateral ?? this.unilateral,
      unilateralTarget: unilateralTarget ?? this.unilateralTarget,
      preparationUnilateral:
          preparationUnilateral ?? this.preparationUnilateral,
      preferredUnilateralStartSide:
          preferredUnilateralStartSide ?? this.preferredUnilateralStartSide,
      sameWeightForBothSides:sameWeightForBothSides??this.sameWeightForBothSides,
      supersetGroupId:
          clearSupersetGroup ? null : (supersetGroupId ?? this.supersetGroupId),
    );
  }
}

class WorkoutSession {
  final String id;
  final String? routineId;
  final String routineNameSnapshot;
  final String? gymNameSnapshot;
  final DateTime startedAt;
  final DateTime finishedAt;
  final List<WorkoutExercise> exercises;
  final int durationSeconds;
  final String notes;
  final DateTime? currentRestEndsAt;
  /// Observations only; never counted as strength sets or rest time.
  final List<CardioRecord> cardioRecords;

  bool get isCardioOnly =>
      routineId == null && exercises.isEmpty && cardioRecords.isNotEmpty;

  const WorkoutSession({
    required this.id,
    this.routineId,
    required this.routineNameSnapshot,
    this.gymNameSnapshot,
    required this.startedAt,
    required this.finishedAt,
    required this.exercises,
    required this.durationSeconds,
    this.notes = '',
    this.currentRestEndsAt,
    this.cardioRecords = const [],
  });
}

