import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/series_recording_policy.dart';
import 'package:core/features/workout/application/unilateral_set_coordinator.dart';
import 'package:core/features/workout/data/active_workout_repository.dart';
import 'package:test/test.dart';

const bilateral = SeriesRecordingMode.bilateral;
const unilateral = SeriesRecordingMode.unilateral;

RoutineExercise template({int count = 2, Map<String, SeriesRecordingMode> modes = const {}}) =>
    RoutineExercise(exerciseId: 'movement', order: 0, targetSets: count,
      targetRepsMin: 0, targetRepsMax: 0, restSeconds: 0, seriesModes: modes);

WorkoutSession snapshot(List<WorkoutSet> sets) => WorkoutSession(
  id: 'legacy-session', routineId: 'routine', routineNameSnapshot: 'Routine',
  startedAt: DateTime.utc(2026, 12, 1),
  finishedAt: DateTime.utc(2026, 12, 1, 1), durationSeconds: 3600,
  exercises: [
    WorkoutExercise(instanceId: 'slot', exerciseId: 'movement',
      exerciseNameSnapshot: 'Movement', muscleGroupSnapshot: 'Group',
      sets: sets),
  ],
);

void main() {
  test('legacy series identity is reproducible and does not weaken snapshot checks', () {
    const legacy = WorkoutSet(weight: 1, reps: 1, completed: true);
    const pending = WorkoutSet(weight: 0, reps: 0, completed: false,
      recordingMode: unilateral, leftOmitted: true);
    const named = WorkoutSet(setId: 'retained', weight: 1, reps: 1, completed: true);
    final original = snapshot([legacy, pending, named, named]);
    final migrated = ActiveWorkoutRepository.withStableSeriesIds(original);
    final reread = ActiveWorkoutRepository.decodeSnapshot(
      ActiveWorkoutRepository.encodeSnapshot(original),
    );
    final again = ActiveWorkoutRepository.withStableSeriesIds(reread);
    final sets = migrated.exercises.single.sets;
    final ids = sets.map((set) => set.setId).toList();
    expect(ids.every((id) => id.isNotEmpty), isTrue);
    expect(ids.toSet(), hasLength(4));
    expect(ids[2], 'retained');
    expect(again.exercises.single.sets.map((set) => set.setId), ids);
    expect(identical(ActiveWorkoutRepository.withStableSeriesIds(migrated), migrated), isTrue);
    expect(sets[0].completed, isTrue);
    expect(sets[0].reps, 1);
    expect(sets[1].recordingMode, unilateral);
    expect(sets[1].leftOmitted, isTrue);
    expect(sets[1].rightCompleted, isFalse);
    expect(original.exercises.single.sets[0].setId, isEmpty);
    expect(ActiveWorkoutRepository.matchesSavedSnapshot(original, migrated), isTrue);
    expect(ActiveWorkoutRepository.matchesSavedSnapshot(reread, migrated), isTrue);
    expect(ActiveWorkoutRepository.matchesSavedSnapshot(migrated,
      snapshot([sets[0].copyWith(reps: 2), ...sets.skip(1)])), isFalse);
    expect(ActiveWorkoutRepository.matchesSavedSnapshot(migrated,
      snapshot([sets[0].copyWith(setId: 'different-valid-id'), ...sets.skip(1)])), isFalse);
    expect(ActiveWorkoutRepository.matchesSavedSnapshot(migrated,
      snapshot([sets[0], sets[1].copyWith(leftOmitted: false), ...sets.skip(2)])), isFalse);
  });

  test('independent routines and mixed slots preserve explicit overrides', () {
    final a = template(count: 1);
    final b = template(modes: {'working:1': unilateral});
    expect(a.modeForSeries('working', 0), bilateral);
    expect(b.modeForSeries('working', 0), bilateral);
    expect(b.modeForSeries('working', 1), unilateral);
    expect(b.hasSeriesMode(unilateral), isTrue);
    expect(b.hasSeriesMode(bilateral), isTrue);
    expect(a.hasSeriesMode(unilateral), isFalse);
    expect(b.copyWith(unilateral: true).modeForSeries('working', 1), unilateral);
  });

  test('reducing count and switching phase never reassign old slots', () {
    final configured = template(modes: {'working:0': unilateral, 'working:1': bilateral,
      'working:8': unilateral, 'warmup:0': unilateral});
    expect(configured.validSeriesModes, {'working:0': unilateral, 'working:1': bilateral});
    expect(configured.copyWith(targetSets: 1).validSeriesModes, {'working:0': unilateral});
    expect(configured.copyWith(phase: RoutineExercisePhase.mobility).validSeriesModes, isEmpty);
    expect(configured.copyWith(warmupSets: 1).validSeriesModes['warmup:0'], unilateral);
  });

  test('omitted side is protected from typing and completion until restored', () {
    const pending = WorkoutSet(setId: 'slot', recordingMode: unilateral, weight: 0,
      reps: 0, completed: false);
    final omitted = SeriesRecordingPolicy.omit(pending, side: WorkoutSide.right);
    final edited = UnilateralSetCoordinator.editSide(omitted, WorkoutSide.right,
      weight: 1, reps: 1, rir: null);
    expect(identical(edited, omitted), isTrue);
    final blocked = UnilateralSetCoordinator.toggleSide(omitted, WorkoutSide.right);
    expect(identical(blocked.set, omitted), isTrue);
    expect(blocked.shouldStartInterSideRest, isFalse);

    final left = UnilateralSetCoordinator.editSide(omitted, WorkoutSide.left,
      weight: 1, reps: 2, rir: null, sameWeightForBothSides: true);
    expect(left.rightWeight, isNull);
    final partial = UnilateralSetCoordinator.toggleSide(left, WorkoutSide.left, useSideValues: true);
    expect(partial.set.leftCompleted, isTrue);
    expect(partial.set.rightCompleted, isFalse);
    expect(partial.set.resolved, isTrue);
    expect(partial.set.completed, isFalse);
    expect(partial.shouldStartInterSideRest, isFalse);
    final restored = SeriesRecordingPolicy.restore(partial.set, side: WorkoutSide.right);
    expect(restored.leftReps, 2);
    expect(restored.rightOmitted, isFalse);
    expect(restored.resolved, isFalse);
  });
}
