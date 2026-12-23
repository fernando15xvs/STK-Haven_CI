import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/domain/models/workout_analysis.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/exercise_performance_memory.dart';

class ExerciseSessionComparison {
  const ExerciseSessionComparison._();

  static List<ExercisePerformanceComparison> build({
    required WorkoutSession currentSession,
    required Iterable<WorkoutSession> history,
  }) {
    final currentExercises = currentSession.exercises
        .where((e)=>!EquipmentIdentity.isNonMass(e.exerciseId)&&_hasCompletedWorkingSet(e))
        .toList(growable: false);
    if (currentExercises.isEmpty) return const [];

    final previousByExercise = ExercisePerformanceMemory.latestForExercises(
      history,
      currentExercises.map((exercise) => exercise.exerciseId),
      excludeSessionId: currentSession.id,
    );

    final result = <ExercisePerformanceComparison>[];
    for (final current in currentExercises) {
      final previousEntry = previousByExercise[current.exerciseId];
      if (previousEntry == null) continue;

      final previous = previousEntry.exercise;
      final currentSets = _completedWorkingSets(current);
      final previousSets = _completedWorkingSets(previous);
      if (previousSets.isEmpty) continue;
      final currentModes = currentSets.map(current.modalityFor).toSet();
      final previousModes = previousSets.map(previous.modalityFor).toSet();
      if (currentModes.length != 1 || previousModes.length != 1) continue;

      // Before per-series modes, unilateral history could store a shared
      // value or separate sides. Preserve its historical normalized summary
      // comparison without inventing side values. Explicit new recordings
      // must still match the recorded modality exactly.
      final legacyOnly = [...currentSets, ...previousSets]
          .every((set) => set.recordingMode == null);
      final legacyUnilateralPair = legacyOnly &&
          currentModes.single != RecordedSeriesModality.bilateral &&
          previousModes.single != RecordedSeriesModality.bilateral;
      if (currentModes.single != previousModes.single &&
          !legacyUnilateralPair) continue;

      result.add(
        ExercisePerformanceComparison(
          exerciseId: current.exerciseId,
          exerciseName: current.exerciseNameSnapshot,
          previousPerformedAt: previousEntry.performedAt,
          previousRoutineName: previousEntry.routineName,
          currentVolume: _volume(currentSets),
          previousVolume: _volume(previousSets),
          currentWorkingSets: currentSets.length,
          previousWorkingSets: previousSets.length,
          currentBestWeight: _bestWeight(currentSets),
          previousBestWeight: _bestWeight(previousSets),
        ),
      );
    }

    return List<ExercisePerformanceComparison>.unmodifiable(result);
  }

  static bool _hasCompletedWorkingSet(WorkoutExercise exercise) =>
      exercise.sets.any(
        (set) => set.setType == WorkoutSetType.working && set.completed,
      );

  static List<WorkoutSet> _completedWorkingSets(WorkoutExercise exercise) =>
      exercise.sets
          .where(
            (set) => set.setType == WorkoutSetType.working && set.completed,
          )
          .toList(growable: false);

  static double _volume(Iterable<WorkoutSet> sets) => sets.fold<double>(
        0,
        (total, set) => total + set.performedVolume,
      );

  static double _bestWeight(Iterable<WorkoutSet> sets) {
    var best = 0.0;
    for (final set in sets) {
      final weight = set.performanceWeight;
      if (weight > best) best = weight;
    }
    return best;
  }
}
