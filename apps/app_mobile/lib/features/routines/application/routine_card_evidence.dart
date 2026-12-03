import 'package:core/domain/models/workout_session.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/features/workout/application/todays_workout_status.dart';

/// Display-only evidence. Never infer schedule, frequency or duration from a
/// routine name or from incomplete/unlinked workout snapshots.
class RoutineCardEvidence {
  const RoutineCardEvidence({
    required this.lastFinishedAt,
    this.typicalMinutes,
  });

  final DateTime lastFinishedAt;
  final int? typicalMinutes;

  static Map<String, RoutineCardEvidence> fromHistory(
    Iterable<WorkoutSession> history, {
    DateTime? asOf,
    Iterable<Routine>? routines,
  }) {
    final now = (asOf ?? DateTime.now()).toLocal();
    final grouped = <String, List<WorkoutSession>>{};
    for (final session in history) {
      final routineId = session.routineId;
      if (routineId == null ||
          routineId.trim().isEmpty ||
          session.finishedAt.toLocal().isAfter(now) ||
          !session.finishedAt.isAfter(session.startedAt) ||
          !TodaysWorkoutStatus.isComplete(session)) {
        continue;
      }
      (grouped[routineId] ??= []).add(session);
    }

    final byId = {for (final routine in routines ?? const <Routine>[]) routine.id: routine};
    return {
      for (final entry in grouped.entries)
        entry.key: _forRoutine(entry.value, byId[entry.key]),
    };
  }

  static RoutineCardEvidence _forRoutine(List<WorkoutSession> sessions, Routine? routine) {
    sessions.sort((a, b) => b.finishedAt.compareTo(a.finishedAt));
    // Only three or more valid recorded durations justify a typical estimate.
    bool comparable(WorkoutSession session) {
      if (routine == null) return true;
      final actual = session.exercises.map((e) => e.exerciseId).toList();
      final planned = routine.exercises.map((e) => e.exerciseId).toList();
      return actual.length == planned.length &&
          actual.indexed.every((e) => e.$2 == planned[e.$1]);
    }
    final durations = sessions.where(comparable)
        .take(8)
        .map((session) => session.durationSeconds)
        .where((seconds) => seconds >= 300 && seconds <= 21600)
        .toList()
      ..sort();
    final typicalMinutes = durations.length < 3
        ? null
        : ((durations[(durations.length - 1) ~/ 2] + durations[durations.length ~/ 2]) / 120).round();
    return RoutineCardEvidence(
      lastFinishedAt: sessions.first.finishedAt.toLocal(),
      typicalMinutes: typicalMinutes,
    );
  }
}
