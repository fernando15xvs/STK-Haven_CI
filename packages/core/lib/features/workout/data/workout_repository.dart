import 'package:hive/hive.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/database/hive/models/hive_workout_session.dart';

class WorkoutRepository {
  final Box<HiveWorkoutSession> _box;

  WorkoutRepository(this._box);

  Future<void> saveWorkoutSession(WorkoutSession session) async {
    await _box.put(session.id, _toHive(session));
  }

  /// Only change the note on the latest stored session.
  Future<bool> updateSessionNote(String id, String note) async {
    final stored = _box.get(id);
    if (stored == null) return false;
    await _box.put(id, HiveWorkoutSession(
      id: stored.id, routineId: stored.routineId,
      startedAt: stored.startedAt, finishedAt: stored.finishedAt,
      exercises: stored.exercises, durationSeconds: stored.durationSeconds,
      notes: note.trim(), routineNameSnapshot: stored.routineNameSnapshot,
      currentRestEndsAt: stored.currentRestEndsAt,
    ));
    return true;
  }

  List<WorkoutSession> getAllSessions() {
    return _box.values.map(_fromHive).toList();
  }

  /// Remove a previously saved *partial* snapshot when its active draft is
  /// discarded. Never delete a completed historical workout with the same id.
  Future<bool> deleteIncompleteWorkoutSession(String id) async {
    final stored = _box.get(id);
    if (stored == null) return false;
    final workingSets = stored.exercises
        .expand((exercise) => exercise.sets)
        .where((set) =>
            set.setType == 'working' ||
            (set.setType.isEmpty && !set.warmup))
        .toList(growable: false);
    if (workingSets.isEmpty ||
        workingSets.every((set) => set.completed)) {
      return false;
    }
    await _box.delete(id);
    return true;
  }


  HiveWorkoutSession _toHive(WorkoutSession model) {
    return HiveWorkoutSession(
      id: model.id,
      routineId: model.routineId,
      routineNameSnapshot: model.routineNameSnapshot,
      startedAt: model.startedAt,
      finishedAt: model.finishedAt,
      durationSeconds: model.durationSeconds,
      notes: model.notes,
      currentRestEndsAt: model.currentRestEndsAt,
      exercises: model.exercises
          .map(
            (e) => HiveWorkoutExercise(
              exerciseId: e.exerciseId,
              exerciseNameSnapshot: e.exerciseNameSnapshot,
              muscleGroupSnapshot: e.muscleGroupSnapshot,
              secondaryMusclesSnapshot:e.secondaryMusclesSnapshot,
              notes: e.notes,
              unilateral: e.unilateral,
              unilateralTarget: e.unilateralTarget.name,
              preparationUnilateral: e.preparationUnilateral,
                sameWeightForBothSides:e.sameWeightForBothSides,
              preferredUnilateralStartSide:
                  e.preferredUnilateralStartSide.name,
              supersetGroupId: e.supersetGroupId,
              sets: e.sets
                  .map(
                    (s) => HiveWorkoutSet(
                      weight: s.weight,
                      reps: s.reps,
                      completed: s.completed,
                      recordedOutcome: s.completed ? null : s.recordedOutcome,
                      rir: s.rir,
                      warmup: s.warmup,
                      restSeconds: s.restSeconds,
                      setType: s.setType.name,
                      leftCompleted: s.leftCompleted,
                      rightCompleted: s.rightCompleted,
                      leftWeight: s.leftWeight,
                      leftReps: s.leftReps,
                      leftRir: s.leftRir,
                      rightWeight: s.rightWeight,
                      rightReps: s.rightReps,
                      rightRir: s.rightRir,
                      sideRestSeconds: s.sideRestSeconds,
                    ),
                  )
                  .toList(),
            ),
          )
          .toList(),
    );
  }

  WorkoutSession _fromHive(HiveWorkoutSession h) {
    return WorkoutSession(
      id: h.id,
      routineId: h.routineId,
      routineNameSnapshot: h.routineNameSnapshot,
      startedAt: h.startedAt,
      finishedAt: h.finishedAt,
      durationSeconds: h.durationSeconds,
      notes: h.notes,
      currentRestEndsAt: h.currentRestEndsAt,
      exercises: h.exercises
          .map(
            (e) => WorkoutExercise(
              exerciseId: e.exerciseId,
              exerciseNameSnapshot: e.exerciseNameSnapshot,
              muscleGroupSnapshot: e.muscleGroupSnapshot,
              secondaryMusclesSnapshot:e.secondaryMusclesSnapshot,
              notes: e.notes,
              unilateral: e.unilateral,
              unilateralTarget: UnilateralTarget.values.firstWhere(
                (target) => target.name == e.unilateralTarget,
                orElse: () => UnilateralTarget.other,
              ),
              preparationUnilateral: e.preparationUnilateral,
                sameWeightForBothSides:e.sameWeightForBothSides,
              preferredUnilateralStartSide:
                  PreferredWorkoutSide.values.firstWhere(
                (side) => side.name == e.preferredUnilateralStartSide,
                orElse: () => PreferredWorkoutSide.automatic,
              ),
              supersetGroupId: e.supersetGroupId,
              sets: e.sets
                  .map(
                    (s) => WorkoutSet(
                      weight: s.weight,
                      reps: s.reps,
                      completed: s.completed,
                      recordedOutcome: s.completed ? null : s.recordedOutcome,
                      rir: s.rir,
                      setType: WorkoutSetType.values.firstWhere(
                        (type) => type.name == s.setType,
                        orElse: () => s.warmup
                            ? WorkoutSetType.warmup
                            : WorkoutSetType.working,
                      ),
                      restSeconds: s.restSeconds,
                      leftCompleted: s.leftCompleted,
                      rightCompleted: s.rightCompleted,
                      leftWeight: s.leftWeight,
                      leftReps: s.leftReps,
                      leftRir: s.leftRir,
                      rightWeight: s.rightWeight,
                      rightReps: s.rightReps,
                      rightRir: s.rightRir,
                      sideRestSeconds: s.sideRestSeconds,
                    ),
                  )
                  .toList(),
            ),
          )
          .toList(),
    );
  }
}