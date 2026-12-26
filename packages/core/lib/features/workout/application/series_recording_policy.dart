import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';

/// Recording transitions are independent of the UI, gym and routine defaults.
class SeriesRecordingPolicy {
  const SeriesRecordingPolicy._();

  static SeriesRecordingMode modeOf(WorkoutExercise exercise, WorkoutSet set) =>
      exercise.usesUnilateralTracking(set)
          ? SeriesRecordingMode.unilateral
          : SeriesRecordingMode.bilateral;

  static WorkoutSet emptyLike(WorkoutSet set, {SeriesRecordingMode? mode}) =>
      WorkoutSet(
        setId: set.setId,
        recordingMode: mode ?? set.recordingMode,
        weight: 0,
        reps: 0,
        completed: false,
        setType: set.setType,
        restSeconds: set.restSeconds,
        sideRestSeconds: set.sideRestSeconds,
      );

  /// Freeze the original mode on historical evidence before changing defaults.
  /// No conversion can create, delete or reattribute a recorded side.
  static WorkoutSet changeMode(
    WorkoutExercise exercise, WorkoutSet set, SeriesRecordingMode mode,
  ) {
    final old = modeOf(exercise, set);
    if (set.hasEvidence) return set.recordingMode == null ? set.copyWith(recordingMode: old) : set;
    if (old == mode) return set.copyWith(recordingMode: mode);
    return emptyLike(set, mode: mode);
  }

  static WorkoutSet omit(WorkoutSet set, {WorkoutSide? side}) {
    if (set.resolved || set.recordedOutcome != null) return set;
    if (side != null) {
      if (set.completedForSide(side) || set.omittedForSide(side)) return set;
      final next = set.copyWith(
        recordingMode: SeriesRecordingMode.unilateral,
        leftOmitted: side == WorkoutSide.left ? true : null,
        rightOmitted: side == WorkoutSide.right ? true : null,
        clearLeftPerformance: side == WorkoutSide.left,
        clearRightPerformance: side == WorkoutSide.right,
      );
      return next.leftOmitted && next.rightOmitted
          ? emptyLike(next).copyWith(recordedOutcome: 'skipped',
              leftOmitted: true, rightOmitted: true)
          : next;
    }
    if (set.leftCompleted || set.rightCompleted) {
      return omit(set, side: set.leftCompleted ? WorkoutSide.right : WorkoutSide.left);
    }
    return emptyLike(set).copyWith(recordedOutcome: 'skipped');
  }

  static WorkoutSet restore(WorkoutSet set, {WorkoutSide? side}) {
    if (set.completed) return set;
    if (side == null) {
      if (!set.leftOmitted && !set.rightOmitted && set.recordedOutcome == null) return set;
      return set.copyWith(clearRecordedOutcome: true, leftOmitted: false, rightOmitted: false);
    }
    if (!set.omittedForSide(side)) return set;
    return set.copyWith(
      clearRecordedOutcome: true,
      leftOmitted: side == WorkoutSide.left ? false : null,
      rightOmitted: side == WorkoutSide.right ? false : null,
    );
  }

  /// For old shared unilateral evidence, retain the old display-only fallback.
  /// New explicit per-series slots only accept evidence of the matching mode.
  static bool compatibleMemory(
    WorkoutExercise targetExercise, WorkoutSet target,
    WorkoutExercise sourceExercise, WorkoutSet source,
  ) {
    if (target.setType != source.setType) return false;
    // The pre-6.1 direct helper is backward compatible for ambiguous legacy
    // callers. Live sessions opt into strict explicitly captured modes.
    if (target.recordingMode == null && source.recordingMode == null) {
      return source.completed;
    }
    if (modeOf(targetExercise, target) != modeOf(sourceExercise, source)) return false;
    if (source.resolution != SeriesResolution.completed) return false;
    if (target.recordingMode == SeriesRecordingMode.unilateral &&
        sourceExercise.modalityFor(source) == RecordedSeriesModality.unilateralShared) return false;
    return true;
  }
}
