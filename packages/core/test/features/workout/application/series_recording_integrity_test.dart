import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/equipment_comparison_policy.dart';
import 'package:core/features/workout/application/exercise_memory_actions.dart';
import 'package:core/features/workout/application/series_recording_policy.dart';
import 'package:core/features/workout/application/workout_summary_snapshot.dart';
import 'package:core/features/workout/data/active_workout_repository.dart';
import 'package:test/test.dart';

const bilateral = SeriesRecordingMode.bilateral;
const unilateral = SeriesRecordingMode.unilateral;

WorkoutExercise exercise(List<WorkoutSet> sets, {bool legacyUnilateral = false}) =>
    WorkoutExercise(instanceId: 'slot-1', exerciseId: 'movement',
      exerciseNameSnapshot: 'Movement', muscleGroupSnapshot: 'group',
      unilateral: legacyUnilateral, sets: sets);

WorkoutSession session(List<WorkoutSet> sets) => WorkoutSession(
    id: 'session-1', routineId: 'routine-1', routineNameSnapshot: 'Routine',
    startedAt: DateTime.utc(2026, 12, 1), finishedAt: DateTime.utc(2026, 12, 1, 1),
    exercises: [exercise(sets)], durationSeconds: 3600);

void main() {
  const recorded = WorkoutSet(setId: 'b', recordingMode: bilateral,
      weight: 24, reps: 5, completed: true);
  const partial = WorkoutSet(setId: 'u', recordingMode: unilateral,
      weight: 0, reps: 0, completed: false,
      leftCompleted: true, leftWeight: 10, leftReps: 4);
  const pending = WorkoutSet(setId: 'p', recordingMode: bilateral,
      weight: 0, reps: 0, completed: false);

  test('routine slots independently preserve a mixed pattern', () {
    const entry = RoutineExercise(exerciseId: 'movement', order: 0,
      targetSets: 2, targetRepsMin: 0, targetRepsMax: 0, restSeconds: 60,
      unilateral: true, preparationUnilateral: false,
      seriesModes: {'working:0': bilateral});
    expect(entry.modeForSeries('working', 0), bilateral);
    expect(entry.modeForSeries('working', 1), unilateral);
    expect(entry.modeForSeries('warmup', 0), bilateral);
    expect(entry.copyWith(order: 1).seriesModes, entry.seriesModes);
  });

  test('history aligns set type ordinal and recording mode, not page position', () {
    const prep = WorkoutSet(setType:WorkoutSetType.warmup,
      recordingMode:bilateral,weight:1,reps:1,completed:true);
    final previous = exercise([recorded,partial]);
    final current = exercise([prep,pending,partial]);
    expect(current.previousSeriesReference(previous,0),isNull);
    expect(current.previousSeriesReference(previous,1),same(recorded));
    expect(current.previousSeriesReference(previous,2),same(partial));
    expect(exercise([partial]).previousSeriesReference(previous,0),isNull);
    expect(current.copyWith(exerciseId:'other').previousSeriesReference(previous,1),isNull);
  });

  test('mode changes never reinterpret recorded work or partial side evidence', () {
    final source = exercise([recorded, partial, pending]);
    final b = SeriesRecordingPolicy.changeMode(source, recorded, unilateral);
    expect(b.recordingMode, bilateral);
    expect(b.weight, 24);
    expect(b.leftCompleted, isFalse);
    final u = SeriesRecordingPolicy.changeMode(source, partial, bilateral);
    expect(u.recordingMode, unilateral);
    expect(u.leftReps, 4);
    expect(u.rightReps, isNull);
    expect(u.completed, isFalse);
    final p = SeriesRecordingPolicy.changeMode(source, pending, unilateral);
    expect(p.recordingMode, unilateral);
    expect(p.setId, 'p');
    expect(p.hasEvidence, isFalse);
  });

  test('old shared unilateral records stay shared without fabricated sides', () {
    const shared = WorkoutSet(weight: 12, reps: 5, completed: true);
    final original = exercise([shared], legacyUnilateral: true);
    final frozen = SeriesRecordingPolicy.changeMode(original, shared, bilateral);
    final changed = original.copyWith(unilateral: false, sets: [frozen]);
    expect(changed.modalityFor(frozen), RecordedSeriesModality.unilateralShared);
    expect(frozen.leftWeight, isNull);
    expect(frozen.rightWeight, isNull);
  });

  test('global omission preserves recorded sides and resolves without completion', () {
    final changed = EquipmentComparisonPolicy.omitPending(
        exercise([recorded, partial, pending]));
    final sets = changed.sets;
    expect(identical(sets.first, recorded), isTrue);
    expect(sets[1].leftReps, 4);
    expect(sets[1].rightOmitted, isTrue);
    expect(sets[1].resolution, SeriesResolution.partial);
    expect(sets[1].completed, isFalse);
    expect(sets[2].resolution, SeriesResolution.skipped);
    expect(sets.every((set) => set.resolved), isTrue);
    expect(EquipmentComparisonPolicy.isAdaptedComplete(session(sets)), isTrue);
    final summary = WorkoutSummarySnapshot.fromSession(session(sets));
    expect(summary.completedWorkingSets, 1);
    expect(summary.partialWorkingSets, 1);
    expect(summary.skippedWorkingSets, 1);
    final restored = SeriesRecordingPolicy.restore(sets[1], side: WorkoutSide.right);
    expect(restored.leftCompleted, isTrue);
    expect(restored.rightOmitted, isFalse);
    expect(restored.resolved, isFalse);
  });

  test('legacy partial is preserved by default and resolved only on explicit omission', () {
    const legacyPartial = WorkoutSet(
      weight: 0, reps: 0, completed: false,
      leftCompleted: true, leftWeight: 10, leftReps: 4,
    );
    final original = exercise([legacyPartial]);
    final preserved = EquipmentComparisonPolicy.omitPending(original);
    expect(identical(preserved.sets.single, legacyPartial), isTrue);
    expect(preserved.sets.single.resolved, isFalse);

    final omitted = EquipmentComparisonPolicy.omitPending(
      original, resolveLegacyPartial: true,
    ).sets.single;
    expect(omitted.leftCompleted, isTrue);
    expect(omitted.leftWeight, 10);
    expect(omitted.leftReps, 4);
    expect(omitted.rightOmitted, isTrue);
    expect(omitted.rightWeight, isNull);
    expect(omitted.completed, isFalse);
    expect(omitted.resolution, SeriesResolution.partial);
    expect(omitted.resolved, isTrue);
  });

  test('an entirely omitted session has no performed evidence', () {
    final skipped = SeriesRecordingPolicy.omit(pending);
    expect(skipped.recordedOutcome, 'skipped');
    expect(EquipmentComparisonPolicy.isAdaptedComplete(session([skipped])), isFalse);
  });

  test('explicit bilateral and unilateral slots never borrow each other’s records', () {
    final target = exercise([pending.copyWith(recordingMode: unilateral)]);
    final source = exercise([recorded]);
    final copied = ExerciseMemoryActions.applyPreviousExercise(
        current: target, previousAligned: source);
    expect(identical(copied.sets.single, target.sets.single), isTrue);
    final shared = exercise([const WorkoutSet(weight: 12, reps: 5,
        completed: true)], legacyUnilateral: true);
    final noShared = ExerciseMemoryActions.applyPreviousExercise(
        current: target, previousAligned: shared);
    expect(noShared.sets.single.hasDetailedSideData, isFalse);
    expect(noShared.sets.single.reps, 0);
  });

  test('draft and finish/recovery snapshots preserve slot identities and omissions', () {
    final original = session([recorded, SeriesRecordingPolicy.omit(partial), pending]);
    final payload = ActiveWorkoutRepository.encodeSnapshot(original);
    final restored = ActiveWorkoutRepository.decodeSnapshot(payload);
    expect(ActiveWorkoutRepository.encodeSnapshot(restored), payload);
    expect(restored.exercises.single.instanceId, 'slot-1');
    expect(restored.exercises.single.sets.map((s) => s.setId), ['b', 'u', 'p']);
    expect(restored.exercises.single.sets[1].rightOmitted, isTrue);
    expect(restored.exercises.single.sets[1].rightWeight, isNull);
  });
}
