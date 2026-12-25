import 'package:core/domain/models/settings_state.dart';

/// Per-series execution mode, independent of movement and equipment.
enum SeriesRecordingMode {
  bilateral,
  unilateral;

  static SeriesRecordingMode? parse(Object? value) {
    for (final mode in values) {
      if (mode.name == value) return mode;
    }
    return null;
  }
}

enum RoutineExercisePhase {
  mobility,
  main,
  stretching,
}

extension RoutineExercisePhaseX on RoutineExercisePhase {
  String get label => switch (this) {
        RoutineExercisePhase.mobility => 'Movilidad · inicio',
        RoutineExercisePhase.main => 'Entrenamiento principal',
        RoutineExercisePhase.stretching => 'Estiramiento · final',
      };

  String get shortLabel => switch (this) {
        RoutineExercisePhase.mobility => 'Movilidad',
        RoutineExercisePhase.main => 'Principal',
        RoutineExercisePhase.stretching => 'Estiramiento',
      };

  int get sortOrder => switch (this) {
        RoutineExercisePhase.mobility => 0,
        RoutineExercisePhase.main => 1,
        RoutineExercisePhase.stretching => 2,
      };
}

enum UnilateralTarget {
  arm,
  leg,
  glute,
  back,
  chest,
  other,
}

extension UnilateralTargetX on UnilateralTarget {
  String get label => switch (this) {
        UnilateralTarget.arm => 'Brazo',
        UnilateralTarget.leg => 'Pierna',
        UnilateralTarget.glute => 'Glúteo',
        UnilateralTarget.back => 'Dorsal / espalda',
        UnilateralTarget.chest => 'Pecho',
        UnilateralTarget.other => 'Otro',
      };
}

class RoutineExercise {
  final String exerciseId;
  final int order;
  final int targetSets;
  final int targetRepsMin;
  final int targetRepsMax;
  final int restSeconds;
  final int warmupSets;
  final int approachSets;

  /// Descansos específicos de preparación. Cuando son null, las rutinas
  /// antiguas conservan el descanso efectivo como fallback.
  final int? warmupRestSeconds;
  final int? approachRestSeconds;

  final RoutineExercisePhase phase;
  final bool unilateral;
  /// Optional overrides keyed by set type and zero-based ordinal.
  final Map<String, SeriesRecordingMode> seriesModes;
  final UnilateralTarget unilateralTarget;

  /// Permite que un ejercicio tenga trabajo efectivo unilateral y, a la vez,
  /// calentamiento/aproximación bilateral.
  final bool preparationUnilateral;

  /// Override por ejercicio. null conserva el valor predeterminado del perfil.
  final int? unilateralSideRestSeconds;
  final PreferredWorkoutSide? preferredUnilateralStartSide;
  /// Null means a legacy exercise that inherits its saved profile preference.
  final bool? sameWeightForBothSides;

  /// Stable identifier shared by the two exercises that form a superset.
  /// `null` means the exercise runs independently.
  final String? supersetGroupId;

  /// Null inherits a legacy personal note; an empty string explicitly clears it.
  final String? technicalNotes;

  const RoutineExercise({
    required this.exerciseId,
    required this.order,
    required this.targetSets,
    required this.targetRepsMin,
    required this.targetRepsMax,
    required this.restSeconds,
    this.warmupSets = 0,
    this.approachSets = 0,
    this.warmupRestSeconds,
    this.approachRestSeconds,
    this.phase = RoutineExercisePhase.main,
    this.unilateral = false,
    this.seriesModes = const {},
    this.unilateralTarget = UnilateralTarget.other,
    this.preparationUnilateral = true,
    this.unilateralSideRestSeconds,
    this.preferredUnilateralStartSide,
    this.sameWeightForBothSides,
    this.supersetGroupId,
    this.technicalNotes,
  });

  SeriesRecordingMode modeForSeries(String type, int ordinal) =>
      seriesModes['$type:$ordinal'] ??
      (unilateral && ((type != 'warmup' && type != 'approach') ||
          preparationUnilateral)
          ? SeriesRecordingMode.unilateral
          : SeriesRecordingMode.bilateral);

  String get mainSeriesType => switch (phase) {
        RoutineExercisePhase.main => 'working',
        RoutineExercisePhase.mobility => 'mobility',
        RoutineExercisePhase.stretching => 'stretching',
      };

  /// Stable per-type slots: reducing or changing a phase never reassigns
  /// an override to a different type or ordinal.
  Map<String, int> get plannedSeriesCounts => {
        if (phase == RoutineExercisePhase.main) ...{
          'warmup': warmupSets,
          'approach': approachSets,
        },
        mainSeriesType: targetSets,
      };

  Map<String, SeriesRecordingMode> get validSeriesModes => Map.unmodifiable({
        for (final entry in plannedSeriesCounts.entries)
          for (var ordinal = 0; ordinal < entry.value; ordinal++)
            if (seriesModes.containsKey('${entry.key}:$ordinal'))
              '${entry.key}:$ordinal': seriesModes['${entry.key}:$ordinal']!,
      });

  bool hasSeriesMode(SeriesRecordingMode mode) {
    for (final entry in plannedSeriesCounts.entries) {
      for (var ordinal = 0; ordinal < entry.value; ordinal++) {
        if (modeForSeries(entry.key, ordinal) == mode) return true;
      }
    }
    return false;
  }

  int get totalPlannedSets => targetSets + warmupSets + approachSets;
  bool get isInSuperset => supersetGroupId != null;

  RoutineExercise copyWith({
    String? exerciseId,
    int? order,
    int? targetSets,
    int? targetRepsMin,
    int? targetRepsMax,
    int? restSeconds,
    int? warmupSets,
    int? approachSets,
    int? warmupRestSeconds,
    int? approachRestSeconds,
    RoutineExercisePhase? phase,
    bool? unilateral,
    Map<String, SeriesRecordingMode>? seriesModes,
    UnilateralTarget? unilateralTarget,
    bool? preparationUnilateral,
    int? unilateralSideRestSeconds,
    PreferredWorkoutSide? preferredUnilateralStartSide,
    bool? sameWeightForBothSides,
    String? supersetGroupId,
    bool clearSupersetGroupId = false,
    String? technicalNotes,
  }) {
    return RoutineExercise(
      exerciseId: exerciseId ?? this.exerciseId,
      order: order ?? this.order,
      targetSets: targetSets ?? this.targetSets,
      targetRepsMin: targetRepsMin ?? this.targetRepsMin,
      targetRepsMax: targetRepsMax ?? this.targetRepsMax,
      restSeconds: restSeconds ?? this.restSeconds,
      warmupSets: warmupSets ?? this.warmupSets,
      approachSets: approachSets ?? this.approachSets,
      warmupRestSeconds: warmupRestSeconds ?? this.warmupRestSeconds,
      approachRestSeconds: approachRestSeconds ?? this.approachRestSeconds,
      phase: phase ?? this.phase,
      unilateral: unilateral ?? this.unilateral,
      seriesModes: seriesModes ?? this.seriesModes,
      unilateralTarget: unilateralTarget ?? this.unilateralTarget,
      preparationUnilateral:
          preparationUnilateral ?? this.preparationUnilateral,
      unilateralSideRestSeconds:
          unilateralSideRestSeconds ?? this.unilateralSideRestSeconds,
      preferredUnilateralStartSide:
          preferredUnilateralStartSide ?? this.preferredUnilateralStartSide,
      sameWeightForBothSides:sameWeightForBothSides??this.sameWeightForBothSides,
      technicalNotes: technicalNotes ?? this.technicalNotes,
      supersetGroupId:
          clearSupersetGroupId ? null : (supersetGroupId ?? this.supersetGroupId),
    );
  }
}

class Routine {
  final String id;
  final String name;
  final List<int> scheduledDays; // 1=Mon, 2=Tue, ... 7=Sun
  final List<RoutineExercise> exercises;
  final DateTime createdAt;
  final String notes;

  /// In-memory signal used when updating an existing routine. It lets the
  /// repository distinguish "this editor never touched notes" from an
  /// intentional clear (`notes: ''`). It is not persisted.
  final bool notesWereProvided;

  Routine({
    required this.id,
    required this.name,
    required this.scheduledDays,
    required this.exercises,
    required this.createdAt,
    String? notes,
  })  : notes = notes ?? '',
        notesWereProvided = notes != null;

  /// Transient launch descriptor, never written to the routine catalog.
  factory Routine.freeSession(DateTime createdAt)=>Routine(id:'',name:'Entrenamiento libre',
    scheduledDays:const [],exercises:const [],createdAt:createdAt);
  bool get isFreeSession=>id.isEmpty;

  bool get hasNotes => notes.trim().isNotEmpty;

  Routine copyWith({
    String? id,
    String? name,
    List<int>? scheduledDays,
    List<RoutineExercise>? exercises,
    DateTime? createdAt,
    String? notes,
  }) {
    return Routine(
      id: id ?? this.id,
      name: name ?? this.name,
      scheduledDays: scheduledDays ?? this.scheduledDays,
      exercises: exercises ?? this.exercises,
      createdAt: createdAt ?? this.createdAt,
      notes: notes ?? this.notes,
    );
  }
}

