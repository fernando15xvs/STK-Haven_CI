import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'series_recording_policy.dart';

/// Only exact, identified movement/equipment identities are comparable.
/// Old exercise IDs keep their previous semantics; unknown snapshots do not
/// imply an equivalent mechanical load.
class EquipmentComparisonPolicy {
  static String baseId(String id){
    try{return EquipmentIdentity.baseId(id);}catch(_){return id;}
  }
  static bool contextual(WorkoutSession s)=>s.gymNameSnapshot!=null||
    s.exercises.any((e)=>EquipmentIdentity.isVariant(e.exerciseId));
  static Set<String> performedIds(Iterable<WorkoutSession> sessions)=>{
    for(final s in sessions)
      for(final e in s.exercises)
        if(e.sets.any((set)=>set.completed&&!set.warmup))e.exerciseId,
  };
  static bool comparable(Iterable<WorkoutSession> a,Iterable<WorkoutSession> b){
    final left=a.toList(),right=b.toList();
    Set<(String, RecordedSeriesModality)> modes(List<WorkoutSession> sessions) => {
      for (final session in sessions)
        for (final e in session.exercises)
          for (final set in e.sets)
            if (set.completed && !set.warmup) (e.exerciseId, e.modalityFor(set)),
    };
    final explicit = [...left, ...right].any((session) =>
        session.exercises.any((e) => e.sets.any((s) => s.recordingMode != null)));
    if (explicit) {
      final a = modes(left), b = modes(right);
      if (a.isEmpty || b.isEmpty || a.length != b.length || !a.containsAll(b)) return false;
      // Mixed modes do not form one mechanically comparable total.
      if (a.map((entry) => entry.$1).toSet().length != a.length) return false;
    }
    if(![...left,...right].any(contextual))return true;
    final x=performedIds(left),y=performedIds(right);
    return x.isNotEmpty&&y.isNotEmpty&&
      ![...x,...y].any((id)=>EquipmentIdentity.isUnidentified(id)||EquipmentIdentity.isNonMass(id))&&
      x.length==y.length&&x.containsAll(y);
  }
  /// Project a template target only onto the same movement. Ambiguous targets
  /// (duplicate base movements) and actual substitutions are never guessed.
  static List<RoutineExercise> contextualTargets(Routine routine,WorkoutSession session){
    final needsResolution = contextual(session) || session.exercises.any((e) =>
        e.plannedExerciseId != null && e.plannedExerciseId != e.exerciseId ||
        e.sets.any((s) => s.recordingMode != null));
    if (!needsResolution) return routine.exercises;
    final result=<RoutineExercise>[];
    final seen=<String>{};
    for(final e in session.exercises){
      if(EquipmentIdentity.isUnidentified(e.exerciseId)||EquipmentIdentity.isNonMass(e.exerciseId)||!seen.add(e.exerciseId))continue;
      if(e.plannedExerciseId!=null&&baseId(e.plannedExerciseId!)!=baseId(e.exerciseId))continue;
      final exact=routine.exercises.where((r)=>r.exerciseId==e.exerciseId).toList();
      final matches=exact.isNotEmpty?exact:routine.exercises.where((r)=>baseId(r.exerciseId)==baseId(e.exerciseId)).toList();
      if(matches.length!=1)continue;
      if(session.exercises.where((x)=>x.exerciseId==e.exerciseId).length!=1)continue;
      final working = e.sets.where((s) => !s.warmup);
      final modes = working.map((s) => SeriesRecordingPolicy.modeOf(e, s)).toSet();
      if (modes.length != 1) continue;
      final target = matches.single;
      if (working.any((s) => s.recordingMode != null) &&
          (modes.single != target.modeForSeries('working', 0) ||
          target.seriesModes.values.any((mode) => mode != modes.single))) continue;
      result.add(target.copyWith(exerciseId:e.exerciseId));
    }
    return result;
  }
  static bool resolved(WorkoutSet s) => s.resolved;
  static bool isAdaptedComplete(WorkoutSession session){
    final sets=session.exercises.expand((e)=>e.sets).where((s)=>!s.warmup).toList();
    if(sets.isEmpty)return false;
    // Previously completed legacy sessions retain their historical status.
    if (!contextual(session) && sets.every((set) =>
        set.recordingMode == null && set.completed)) return true;
    return sets.any((s)=>s.hasRecordedReps)&&sets.every(resolved);
  }
  /// Bulk omission preserves partial legacy evidence unless the caller has
  /// explicitly requested to omit the remaining work in an active exercise.
  /// New per-series modes already identify the pending side unambiguously.
  static WorkoutExercise omitPending(
    WorkoutExercise current, {
    bool resolveLegacyPartial = false,
  }) {
    return current.copyWith(sets: [
      for (final set in current.sets)
        if (!resolveLegacyPartial &&
            set.recordingMode == null &&
            (set.leftCompleted || set.rightCompleted))
          set
        else
          SeriesRecordingPolicy.omit(set),
    ]);
  }
}
