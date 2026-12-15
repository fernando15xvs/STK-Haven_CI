import 'package:core/domain/models/workout_session.dart';

/// A historical session belongs to the local calendar day it finished.
/// Same convention as Inicio's completed-today tile and Progreso.
class WorkoutHistoryDatePolicy {
  const WorkoutHistoryDatePolicy._();

  static DateTime localCompletionTime(WorkoutSession session) =>
      session.finishedAt.toLocal();

  static DateTime correctedFinish(WorkoutSession original,DateTime start,int minutes,
      DateTime now,Iterable<WorkoutSession> history) {
    if(minutes<1||minutes>720)throw ArgumentError('Duración inválida.');
    final finish=start.add(Duration(minutes:minutes));
    if(finish.isAfter(now)||start.isAfter(now))throw ArgumentError('Fecha futura.');
    if(history.any((s)=>s.id!=original.id&&start.isBefore(s.finishedAt)&&finish.isAfter(s.startedAt))){
      throw StateError('El horario coincide con otro entrenamiento.');
    }
    return finish;
  }

  static int latestFirst(WorkoutSession a, WorkoutSession b) =>
      b.finishedAt.compareTo(a.finishedAt);
}
