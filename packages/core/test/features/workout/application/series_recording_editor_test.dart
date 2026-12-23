import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/series_recording_policy.dart';
import 'package:core/features/workout/application/unilateral_set_coordinator.dart';
import 'package:test/test.dart';

const bilateral = SeriesRecordingMode.bilateral;
const unilateral = SeriesRecordingMode.unilateral;

RoutineExercise template({int count = 2, Map<String, SeriesRecordingMode> modes = const {}}) =>
    RoutineExercise(exerciseId: 'movement', order: 0, targetSets: count,
      targetRepsMin: 0, targetRepsMax: 0, restSeconds: 0, seriesModes: modes);

void main() {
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
