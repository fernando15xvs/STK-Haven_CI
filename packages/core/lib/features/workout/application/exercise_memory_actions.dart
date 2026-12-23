import 'package:core/domain/models/workout_session.dart';
import 'series_recording_policy.dart';

/// Pure helpers for applying Exercise Memory values to an active workout.
///
/// They never mark work as completed and they preserve the current routine's
/// set type/rest configuration. Shared/bilateral values remain conservative;
/// unilateral targets also keep independent pending side values.
class ExerciseMemoryActions {
  const ExerciseMemoryActions._();

  static WorkoutExercise applyPreviousExercise({
    required WorkoutExercise current,
    required WorkoutExercise previousAligned,
    bool sameWeightForBothSides = false,
  }) {
    if (current.exerciseId != previousAligned.exerciseId) return current;
    final nextSets = <WorkoutSet>[];

    for (var index = 0; index < current.sets.length; index++) {
      final target = current.sets[index];

      // Never overwrite work that the user has already completed in the
      // current session, including a partially completed unilateral set.
      if (target.hasEvidence) {
        nextSets.add(target);
        continue;
      }

      if (index >= previousAligned.sets.length) {
        nextSets.add(target);
        continue;
      }

      final source = previousAligned.sets[index];
      if (!SeriesRecordingPolicy.compatibleMemory(current, target, previousAligned, source)) {
        nextSets.add(target);
        continue;
      }

      var prefilled = target.copyWith(
          weight: source.performanceWeight,
          reps: source.performanceReps,
          rir: source.performanceRir,
          clearRir: source.performanceRir == null,
          completed: false,
          leftCompleted: false,
          rightCompleted: false,
          clearLeftPerformance: true,
          clearRightPerformance: true,
        );
      if (current.usesUnilateralTracking(target)) {
        prefilled = _withSideDrafts(prefilled,source,sameWeightForBothSides: sameWeightForBothSides);
      }
      nextSets.add(prefilled);
    }

    return current.copyWith(sets: nextSets);
  }

  static WorkoutSet _withSideDrafts(WorkoutSet target,WorkoutSet source,{
    required bool sameWeightForBothSides,
  }) {
    // Never fabricate distinct history from a bilateral/legacy shared record.
    if (!source.hasDetailedSideData) return target;
    final shared = source.performanceWeight;
    return target.copyWith(
      leftWeight:sameWeightForBothSides?shared:source.weightForSide(WorkoutSide.left),
      leftReps:source.repsForSide(WorkoutSide.left),
      leftRir:source.rirForSide(WorkoutSide.left),
      clearLeftRir:source.rirForSide(WorkoutSide.left)==null,
      rightWeight:sameWeightForBothSides?shared:source.weightForSide(WorkoutSide.right),
      rightReps:source.repsForSide(WorkoutSide.right),
      rightRir:source.rirForSide(WorkoutSide.right),
      clearRightRir:source.rirForSide(WorkoutSide.right)==null,
    );
  }

  /// Copies values from the nearest previous set of the same type in the
  /// current exercise. Completion/side state is intentionally reset.
  static WorkoutExercise copyPreviousSet({
    required WorkoutExercise current,
    required int setIndex,
    bool sameWeightForBothSides = false,
  }) {
    if (setIndex <= 0 || setIndex >= current.sets.length) return current;

    final target = current.sets[setIndex];
    if (target.hasEvidence) {
      return current;
    }

    WorkoutSet? source;
    for (var index = setIndex - 1; index >= 0; index--) {
      final candidate = current.sets[index];
      if (candidate.setType == target.setType &&
          !candidate.leftOmitted && !candidate.rightOmitted && candidate.recordedOutcome == null &&
          SeriesRecordingPolicy.modeOf(current, candidate) == SeriesRecordingPolicy.modeOf(current, target)) {
        source = candidate;
        break;
      }
    }
    if (source == null) return current;

    var copied = target.copyWith(
      weight: source.weight,
      reps: source.reps,
      rir: source.rir,
      clearRir: source.rir == null,
      completed: false,
      leftCompleted: false,
      rightCompleted: false,
      clearLeftPerformance: true,
      clearRightPerformance: true,
    );

    if (current.usesUnilateralTracking(target)) {
      copied = _withSideDrafts(copied,source,sameWeightForBothSides: sameWeightForBothSides);
    }
    final nextSets = List<WorkoutSet>.from(current.sets);
    nextSets[setIndex] = copied;
    return current.copyWith(sets: nextSets);
  }
}
