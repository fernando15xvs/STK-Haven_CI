import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/features/exercises/application/canonical_muscle_projection.dart';

/// Descriptive ranking of planned main work, not a physiological prediction.
class RoutineMuscleSummary {
  const RoutineMuscleSummary._();
  static List<String> primaryLabels(Routine routine, Map<String, Exercise> exercises) {
    final counts = <String, int>{};
    final labels = <String, String>{};
    for (final item in routine.exercises) {
      if (item.phase != RoutineExercisePhase.main || item.targetSets <= 0) continue;
      final raw = exercises[item.exerciseId]?.muscleGroup;
      if (raw == null) continue;
      final group = CanonicalMuscleProjector.resolve(raw);
      if (group == null) continue;
      labels.putIfAbsent(group.key, () => group.label);
      counts.update(group.key, (n) => n + item.targetSets,
        ifAbsent: () => item.targetSets);
    }
    final keys = counts.keys.toList()
      ..sort((a,b) {
        final count = counts[b]!.compareTo(counts[a]!);
        return count != 0 ? count : a.compareTo(b);
      });
    return List.unmodifiable(keys.take(2).map((key) => labels[key]!));
  }
}
