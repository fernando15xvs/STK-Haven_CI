import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/domain/models/settings_state.dart';

/// Persiste el borrador del entrenamiento activo mientras está en progreso.
/// Usa startedAt para recalcular la duración sin escribir cada segundo.
///
/// Todas las escrituras se serializan para preservar el orden. Así, un
/// saveDraft iniciado antes de clearDraft nunca puede terminar después y
/// recrear accidentalmente un entrenamiento que ya fue finalizado/cancelado.
class ActiveWorkoutRepository {
  final Box _box;

  ActiveWorkoutRepository(this._box);

  static const String _key = 'draft';
  Future<void> _operationQueue = Future<void>.value();

  Future<void> saveDraft(WorkoutSession session, {bool preserveLastActivity = false}) {
    return _enqueue(() {
      final activity = preserveLastActivity
          ? (lastActivityAt ?? session.startedAt)
          : DateTime.now();
      final payload = _encode(session)
        ..['lastActivityAt'] = activity.toIso8601String();
      return _box.put(_key, payload);
    });
  }

  /// An older active draft has no lastActivityAt: use its start date.
  DateTime? get lastActivityAt {
    final raw = _box.get(_key);
    if (raw is! Map) return null;
    final stored = raw['lastActivityAt'];
    if (stored is String) return DateTime.tryParse(stored);
    final started = raw['startedAt'];
    return started is String ? DateTime.tryParse(started) : null;
  }

  Future<void> clearDraft() {
    return _enqueue(() => _box.delete(_key));
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final current = _operationQueue.then((_) => operation());
    _operationQueue = current.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return current;
  }

  WorkoutSession? getDraft() {
    final raw = _box.get(_key);
    if (raw == null) return null;
    return _decode(raw as Map);
  }

  bool get hasDraft => _box.containsKey(_key);

  Map<String, dynamic> _encode(WorkoutSession session) => {
        'id': session.id,
        'routineId': session.routineId,
        'routineNameSnapshot': session.routineNameSnapshot,
        if(session.gymNameSnapshot!=null)'gymNameSnapshot':session.gymNameSnapshot,
        'startedAt': session.startedAt.toIso8601String(),
        'currentRestEndsAt': session.currentRestEndsAt?.toIso8601String(),
        'exercises': session.exercises
            .map(
              (exercise) => {
                'instanceId': exercise.instanceId,
                'exerciseId': exercise.exerciseId,
                if(exercise.plannedExerciseId!=null)'plannedExerciseId':exercise.plannedExerciseId,
                'exerciseNameSnapshot': exercise.exerciseNameSnapshot,
                'muscleGroupSnapshot': exercise.muscleGroupSnapshot,
                'secondaryMusclesSnapshot':exercise.secondaryMusclesSnapshot,
                'notes': exercise.notes,
                'unilateral': exercise.unilateral,
                'unilateralTarget': exercise.unilateralTarget.name,
                'preparationUnilateral': exercise.preparationUnilateral,
                'sameWeightForBothSides':exercise.sameWeightForBothSides,
                'preferredUnilateralStartSide':
                    exercise.preferredUnilateralStartSide.name,
                'supersetGroupId': exercise.supersetGroupId,
                'sets': exercise.sets
                    .map(
                      (set) => {
                        'weight': set.weight,
                        'reps': set.reps,
                        'completed': set.completed,
                        'recordedOutcome': set.completed ? null : set.recordedOutcome,
                        'rir': set.rir,
                        'warmup': set.warmup,
                        'setType': set.setType.name,
                        'restSeconds': set.restSeconds,
                        'leftCompleted': set.leftCompleted,
                        'rightCompleted': set.rightCompleted,
                        'leftWeight': set.leftWeight,
                        'leftReps': set.leftReps,
                        'leftRir': set.leftRir,
                        'rightWeight': set.rightWeight,
                        'rightReps': set.rightReps,
                        'rightRir': set.rightRir,
                        'sideRestSeconds': set.sideRestSeconds,
                        if(set.resistanceLabel!=null)'resistanceLabel':set.resistanceLabel,
                        if(set.leftResistanceLabel!=null)'leftResistanceLabel':set.leftResistanceLabel,
                        if(set.rightResistanceLabel!=null)'rightResistanceLabel':set.rightResistanceLabel,
                      },
                    )
                    .toList(),
              },
            )
            .toList(),
      };

  WorkoutSession _decode(Map raw) {
    final exercises = (raw['exercises'] as List).map((exercise) {
      final sets = (exercise['sets'] as List)
          .map((set) {
            final legacyWarmup = set['warmup'] as bool? ?? false;
            return WorkoutSet(
              weight: (set['weight'] as num).toDouble(),
              reps: set['reps'] as int,
              completed: set['completed'] as bool,
              recordedOutcome: set['completed'] == true
                  ? null : set['recordedOutcome'] as String?,
              rir: set['rir'] as int?,
              setType: WorkoutSetType.values.firstWhere(
                (type) => type.name == set['setType'],
                orElse: () => legacyWarmup
                    ? WorkoutSetType.warmup
                    : WorkoutSetType.working,
              ),
              restSeconds: set['restSeconds'] as int? ?? 0,
              leftCompleted: set['leftCompleted'] as bool? ?? false,
              rightCompleted: set['rightCompleted'] as bool? ?? false,
              leftWeight: (set['leftWeight'] as num?)?.toDouble(),
              leftReps: set['leftReps'] as int?,
              leftRir: set['leftRir'] as int?,
              rightWeight: (set['rightWeight'] as num?)?.toDouble(),
              rightReps: set['rightReps'] as int?,
              rightRir: set['rightRir'] as int?,
              sideRestSeconds: set['sideRestSeconds'] as int? ?? 60,
              resistanceLabel:set['resistanceLabel'] as String?,
              leftResistanceLabel:set['leftResistanceLabel'] as String?,
              rightResistanceLabel:set['rightResistanceLabel'] as String?,
            );
          })
          .toList();

      return WorkoutExercise(
        instanceId: (exercise['instanceId'] as String?)?.isNotEmpty == true
            ? exercise['instanceId'] as String
            : const Uuid().v4(),
        exerciseId: exercise['exerciseId'] as String,
        plannedExerciseId:exercise['plannedExerciseId'] as String?,
        exerciseNameSnapshot:
            exercise['exerciseNameSnapshot'] as String? ?? '',
        muscleGroupSnapshot:
            exercise['muscleGroupSnapshot'] as String? ?? '',
        secondaryMusclesSnapshot:(exercise['secondaryMusclesSnapshot'] as List?)?.whereType<String>().toList(),
        notes: exercise['notes'] as String? ?? '',
        unilateral: exercise['unilateral'] as bool? ?? false,
        unilateralTarget: UnilateralTarget.values.firstWhere(
          (target) => target.name == exercise['unilateralTarget'],
          orElse: () => UnilateralTarget.other,
        ),
        preparationUnilateral:
            exercise['preparationUnilateral'] as bool? ?? true,
        sameWeightForBothSides:exercise['sameWeightForBothSides'] as bool?,
        preferredUnilateralStartSide:
            PreferredWorkoutSide.values.firstWhere(
          (side) => side.name == exercise['preferredUnilateralStartSide'],
          orElse: () => PreferredWorkoutSide.automatic,
        ),
        supersetGroupId: exercise['supersetGroupId'] as String?,
        sets: sets,
      );
    }).toList();

    return WorkoutSession(
      id: raw['id'] as String,
      routineId: raw['routineId'] as String?,
      routineNameSnapshot: raw['routineNameSnapshot'] as String? ?? '',
      gymNameSnapshot:raw['gymNameSnapshot'] as String?,
      startedAt: DateTime.parse(raw['startedAt'] as String),
      finishedAt: DateTime.now(),
      exercises: exercises,
      durationSeconds: 0,
      currentRestEndsAt: raw['currentRestEndsAt'] != null
          ? DateTime.parse(raw['currentRestEndsAt'] as String)
          : null,
    );
  }
}
