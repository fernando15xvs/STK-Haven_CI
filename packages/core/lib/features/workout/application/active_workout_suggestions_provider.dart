import 'package:core/features/workout/application/equipment_comparison_policy.dart';
import 'package:riverpod/riverpod.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/domain/models/progression_suggestion.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/workout/application/workout_history_index.dart';
import 'package:core/features/workout/application/progression_engine.dart';
import 'package:core/features/workout/application/exercise_performance_memory.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:core/features/recovery/application/recovery_session_snapshot.dart';
import 'package:core/features/recovery/application/adaptive_recovery.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';

/// Latest completed performance for every exercise in the active session,
/// independent of routineId. The history index avoids scanning every exercise
/// in every workout on each active-workout rebuild.
final activeWorkoutExerciseMemoryProvider =
    Provider<Map<String, ExercisePerformanceMemoryEntry>>((ref) {
  final session = ref.watch(activeWorkoutProvider.select((s) => s.session));
  if (session == null) return const {};
  final index = ref.watch(workoutHistoryIndexProvider);
  return ExercisePerformanceMemory.latestForExercisesInIndex(
    index,
    session.exercises.map((exercise) => exercise.exerciseId),
    excludeSessionId: session.id,
  );
});

final activeWorkoutSuggestionsProvider =
    Provider<Map<String, ProgressionSuggestion>>((ref) => _analyzeActiveWorkout(ref));

final activeWorkoutSideSuggestionsProvider =
    Provider.family<Map<String, ProgressionSuggestion>, WorkoutSide>(
      (ref, side) => _analyzeActiveWorkout(ref, side: side),
    );

Map<String, ProgressionSuggestion> _analyzeActiveWorkout(Ref ref, {WorkoutSide? side}) {
  final session = ref.watch(activeWorkoutProvider.select((s) => s.session));
  if (session == null || session.routineId == null) return {};

  final routineRepo = ref.watch(routineRepositoryProvider);
  final routines = routineRepo.getAllRoutines();
  final routine = routines
      .where((candidate) => candidate.id == session.routineId)
      .firstOrNull;
  if (routine == null) return {};

  final historyIndex = ref.watch(workoutHistoryIndexProvider);
  final memory = ref.watch(activeWorkoutExerciseMemoryProvider);
  final recovery = ref.watch(recoveryProvider);
  final snapshot = RecoverySessionSnapshot.read(session.id);
  final settings = ref.watch(settingsProvider);
  final result = <String, ProgressionSuggestion>{};

  for (final target in EquipmentComparisonPolicy.contextualTargets(routine,session)) {
    final entry = memory[target.exerciseId];
    if (entry == null) continue;
    // The legacy engine has one value per movement. Do not let it interpret
    // different modes or repeated slots as equivalent.
    final matches = session.exercises.where((e) => e.exerciseId == target.exerciseId).toList();
    if (matches.length != 1) continue;
    final current = matches.single;
    final currentModes = current.sets.where((s) => !s.warmup)
        .map(current.modalityFor).toSet();
    final priorModes = entry.completedWorkingSets.map(entry.exercise.modalityFor).toSet();
    if (currentModes.length != 1 || priorModes.length != 1 ||
        currentModes.single != priorModes.single) continue;

    final sourceTarget = _sourceRoutineTarget(
      routines,
      entry: entry,
      currentRoutine: routine,
      currentTarget: target,
    );
    final differentContext = _hasDifferentRepContext(
      currentRoutine: routine,
      currentTarget: target,
      entry: entry,
      sourceTarget: sourceTarget,
    );
    final latestSet = entry.latestRepresentativeSet;
    final source = side == null ? entry.session : projectUnilateralPerformance(entry.session, target.exerciseId, side);
    if (source == null) continue;
    final recent = _sessionsForExercise(historyIndex, target.exerciseId, excludeSessionId: entry.session.id);
    if (current.sets.any((s) => s.recordingMode != null) && recent.any((session) =>
        session.exercises.where((e) => e.exerciseId == target.exerciseId).any((e) =>
            e.sets.where((s) => s.completed && !s.warmup).any((s) =>
                e.modalityFor(s) != currentModes.single)))) continue;
    final analyzed = ProgressionEngine.analyze(
      session: source,
      routineTargets: [target],
      isRirEnabled: settings.isRirEnabled,
      defaultIncrementKg: settings.defaultIncrement,
      exerciseIncrementsKg: settings.exerciseIncrementsKg,
      recentSessions: side == null ? recent : recent.map((s) => projectUnilateralPerformance(s, target.exerciseId, side)).whereType<WorkoutSession>(),
      readiness: session.exercises.where((e) => e.exerciseId == target.exerciseId)
          .any((e) => AdaptiveRecovery.highEffort(e.sets)) ||
          (snapshot?.cautions(target.exerciseId) ?? false)
          ? ProgressionReadiness.caution
          : snapshot != null
              ? ProgressionReadiness.unknown
              : _readinessFor(recovery, session.startedAt),
      sourceRoutineName: entry.routineName,
      sourcePerformedAt: entry.performedAt,
      sourceRepsMin: sourceTarget?.targetRepsMin,
      sourceRepsMax: sourceTarget?.targetRepsMax,
      sourceLastWeightKg: side == null ? latestSet?.performanceWeight : null,
      sourceLastReps: side == null ? latestSet?.performanceReps : null,
      sourceLastRir: side == null ? latestSet?.performanceRir : null,
      differentContext: differentContext,
    );

    for (final suggestion in analyzed) {
      if (suggestion.exerciseId == target.exerciseId) {
        result[target.exerciseId] = suggestion;
      }
    }
  }

  return result;
}

/// Project only genuinely recorded side evidence into the existing engine.
/// Never treat legacy shared records, skipped sets or an unrecorded side as completed evidence.
WorkoutSession? projectUnilateralPerformance(WorkoutSession session, String exerciseId, WorkoutSide side) {
  final exercises = session.exercises.where((e) => e.exerciseId == exerciseId && e.unilateral).map((e) {
    final sets = e.sets.map((set) {
      final detailed = side == WorkoutSide.left ? set.leftWeight != null && set.leftReps != null : set.rightWeight != null && set.rightReps != null;
      return WorkoutSet(
        weight: set.weightForSide(side), reps: set.repsForSide(side), rir: set.rirForSide(side),
        completed: detailed && set.completedForSide(side) && set.recordedOutcome == null,
        setType: set.setType, restSeconds: set.restSeconds, recordedOutcome: set.recordedOutcome,
      );
    }).toList(growable: false);
    return e.copyWith(unilateral: false, sets: sets);
  }).toList(growable: false);
  if (exercises.isEmpty || !exercises.any((e) => e.sets.any((s) => s.completed && !s.warmup))) return null;
  return WorkoutSession(id: session.id, routineId: session.routineId, routineNameSnapshot: session.routineNameSnapshot,
    startedAt: session.startedAt, finishedAt: session.finishedAt, durationSeconds: session.durationSeconds, exercises: exercises);
}

/// Compatibility provider used by the existing mobile/web ANTERIOR column.
/// It contains the latest completed occurrence of each exercise globally, but
/// aligned to the current routine's warmup/approach/working set structure.
final activeWorkoutPreviousSessionProvider = Provider<WorkoutSession?>((ref) {
  final session = ref.watch(activeWorkoutProvider.select((s) => s.session));
  if (session == null) return null;
  final index = ref.watch(workoutHistoryIndexProvider);

  return ExercisePerformanceMemory.syntheticPreviousSessionForCurrentInIndex(
    index,
    session,
  );
});

Iterable<WorkoutSession> _sessionsForExercise(
  WorkoutHistoryIndex index,
  String exerciseId, {
  String? excludeSessionId,
}) sync* {
  final seen = <String>{};
  for (final occurrence in index.exerciseOccurrences(exerciseId)) {
    final session = occurrence.session;
    if (session.id == excludeSessionId || !seen.add(session.id)) continue;
    yield session;
  }
}

RoutineExercise? _sourceRoutineTarget(
  List<Routine> routines, {
  required ExercisePerformanceMemoryEntry entry,
  required Routine currentRoutine,
  required RoutineExercise currentTarget,
}) {
  if (entry.routineId == currentRoutine.id) return currentTarget;
  if (entry.routineId == null) return null;

  final sourceRoutine = routines
      .where((candidate) => candidate.id == entry.routineId)
      .firstOrNull;
  if (sourceRoutine == null) return null;
  return sourceRoutine.exercises
      .where((candidate) => EquipmentComparisonPolicy.baseId(candidate.exerciseId) == EquipmentComparisonPolicy.baseId(entry.exerciseId))
      .firstOrNull;
}

bool _hasDifferentRepContext({
  required Routine currentRoutine,
  required RoutineExercise currentTarget,
  required ExercisePerformanceMemoryEntry entry,
  required RoutineExercise? sourceTarget,
}) {
  if (entry.routineId == currentRoutine.id) return false;

  if (sourceTarget == null) return true;

  final overlapMin = currentTarget.targetRepsMin > sourceTarget.targetRepsMin
      ? currentTarget.targetRepsMin
      : sourceTarget.targetRepsMin;
  final overlapMax = currentTarget.targetRepsMax < sourceTarget.targetRepsMax
      ? currentTarget.targetRepsMax
      : sourceTarget.targetRepsMax;
  return overlapMin > overlapMax;
}

ProgressionReadiness _readinessFor(RecoveryCheckIn? checkIn, DateTime startedAt) {
  if (checkIn == null || checkIn.updatedAt.isAfter(startedAt) ||
      checkIn.date.year != startedAt.year || checkIn.date.month != startedAt.month ||
      checkIn.date.day != startedAt.day) return ProgressionReadiness.unknown;
  if (checkIn.status != RecoveryStatus.ready || checkIn.soreness >= 4) {
    return ProgressionReadiness.caution;
  }
  return ProgressionReadiness.ready;
}
