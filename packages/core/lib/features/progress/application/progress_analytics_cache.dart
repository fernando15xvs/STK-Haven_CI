import 'package:core/domain/models/workout_session.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/features/progress/application/exercise_progress_calculator.dart';
import 'package:core/features/workout/application/workout_history_index.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:riverpod/riverpod.dart';

class ProgressPeriod {
  final DateTime? from;
  final DateTime? to;
  final int maxChartPoints;

  const ProgressPeriod({
    this.from,
    this.to,
    this.maxChartPoints = 120,
  });

  @override
  bool operator ==(Object other) =>
      other is ProgressPeriod &&
      other.from == from &&
      other.to == to &&
      other.maxChartPoints == maxChartPoints;

  @override
  int get hashCode => Object.hash(from, to, maxChartPoints);
}

class ExerciseAnalyticsRequest {
  final String exerciseId;
  final ProgressPeriod period;
  /// Null means all sessions; an empty key means no recorded gym.
  final String? gymKey;

  const ExerciseAnalyticsRequest(
    this.exerciseId, {
    this.period = const ProgressPeriod(),
    this.gymKey,
  });

  @override
  bool operator ==(Object other) =>
      other is ExerciseAnalyticsRequest &&
      other.exerciseId == exerciseId &&
      other.period == period && other.gymKey == gymKey;

  @override
  int get hashCode => Object.hash(exerciseId, period, gymKey);
}

/// Cache lifetime equals one immutable WorkoutHistoryIndex revision. When Hive
/// history changes, workoutHistoryIndexProvider creates a new index object and
/// Riverpod disposes this cache instance, guaranteeing stale metrics are not
/// retained after create/edit/restore operations.
class ProgressAnalyticsCache {
  ProgressAnalyticsCache(this._index);

  final WorkoutHistoryIndex _index;
  final Map<ExerciseAnalyticsRequest, ExerciseProgressTrend> _cache = {};
  static const maxEntries = 256;

  static String recordedGymKey(WorkoutSession session)=>
      GymProfiles.gymKey(session.gymNameSnapshot??'');

  /// Only sessions included in the supplied real, eligible trends contribute
  /// choices. Legacy records without a location remain explicitly unnamed.
  Map<String,String> recordedGymChoices(Iterable<ExerciseProgressTrend> trends){
    final ids={for(final trend in trends)for(final session in trend.sessions)session.sessionId};
    final names=<String,String>{};
    for(final session in _index.sessionsNewestFirst){
      if(!ids.contains(session.id))continue;
      final key=recordedGymKey(session);
      names.putIfAbsent(key,()=>key.isEmpty?'Sin gimnasio registrado':GymProfiles.normalize(session.gymNameSnapshot!));
    }
    return Map.unmodifiable(names);
  }

  ExerciseProgressTrend trend(ExerciseAnalyticsRequest request) {
    final cached = _cache.remove(request);
    if (cached != null) {
      _cache[request] = cached;
      return cached;
    }
    final result = _cache.putIfAbsent(request, () {
      final sessions = _uniqueSessions(
        _index.exerciseOccurrences(
          request.exerciseId,
        ).where((o)=>request.gymKey==null||recordedGymKey(o.session)==request.gymKey),
      );
      return ExerciseProgressCalculator.calculateTrend(
        sessions,
        request.exerciseId,
        from: request.period.from,
        to: request.period.to,
        maxChartPoints: request.period.maxChartPoints,
      );
    });
    if (_cache.length > maxEntries) _cache.remove(_cache.keys.first);
    return result;
  }

  int get cachedEntryCount => _cache.length;

  /// A directory of recorded identities. Deleted catalog rows remain
  /// readable using their latest historical name and muscle snapshot.
  List<Exercise> recordedExercises(List<Exercise> catalog) {
    final byId={for(final exercise in catalog)exercise.id:exercise};
    return [
      for(final item in _index.byExerciseId.entries)
        byId[item.key]??Exercise(
          id:item.key,
          name:item.value.first.exercise.exerciseNameSnapshot.isEmpty?'Ejercicio histórico':item.value.first.exercise.exerciseNameSnapshot,
          muscleGroup:item.value.first.exercise.muscleGroupSnapshot.isEmpty?'Sin clasificar':item.value.first.exercise.muscleGroupSnapshot,
        ),
    ];
  }

  static List<WorkoutSession> _uniqueSessions(
    Iterable<WorkoutExerciseOccurrence> occurrences,
  ) {
    final seen = <String>{};
    final sessions = <WorkoutSession>[];
    for (final occurrence in occurrences) {
      if (seen.add(occurrence.session.id)) sessions.add(occurrence.session);
    }
    return sessions;
  }
}

final progressAnalyticsCacheProvider = Provider<ProgressAnalyticsCache>((ref) {
  final index = ref.watch(workoutHistoryIndexProvider);
  return ProgressAnalyticsCache(index);
});

final exerciseProgressTrendProvider =
    Provider.autoDispose.family<ExerciseProgressTrend, ExerciseAnalyticsRequest>((ref, request) {
  final cache = ref.watch(progressAnalyticsCacheProvider);
  return cache.trend(request);
});
