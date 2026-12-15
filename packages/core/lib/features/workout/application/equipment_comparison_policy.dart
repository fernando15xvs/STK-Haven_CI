import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';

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
    if(![...left,...right].any(contextual))return true;
    final x=performedIds(left),y=performedIds(right);
    return x.isNotEmpty&&y.isNotEmpty&&
      ![...x,...y].any((id)=>EquipmentIdentity.isUnidentified(id)||EquipmentIdentity.isNonMass(id))&&
      x.length==y.length&&x.containsAll(y);
  }
  /// Project a template target only onto the same movement. Ambiguous targets
  /// (duplicate base movements) and actual substitutions are never guessed.
  static List<RoutineExercise> contextualTargets(Routine routine,WorkoutSession session){
    if(!contextual(session))return routine.exercises;
    final result=<RoutineExercise>[];
    final seen=<String>{};
    for(final e in session.exercises){
      if(EquipmentIdentity.isUnidentified(e.exerciseId)||EquipmentIdentity.isNonMass(e.exerciseId)||!seen.add(e.exerciseId))continue;
      if(e.plannedExerciseId!=null&&baseId(e.plannedExerciseId!)!=baseId(e.exerciseId))continue;
      final exact=routine.exercises.where((r)=>r.exerciseId==e.exerciseId).toList();
      final matches=exact.isNotEmpty?exact:routine.exercises.where((r)=>baseId(r.exerciseId)==baseId(e.exerciseId)).toList();
      if(matches.length!=1)continue;
      if(session.exercises.where((x)=>x.exerciseId==e.exerciseId).length!=1)continue;
      result.add(matches.single.copyWith(exerciseId:e.exerciseId));
    }
    return result;
  }
  static bool resolved(WorkoutSet s)=>s.completed||(s.recordedOutcome=='skipped'&&!s.leftCompleted&&!s.rightCompleted);
  static bool isAdaptedComplete(WorkoutSession session){
    final sets=session.exercises.expand((e)=>e.sets).where((s)=>!s.warmup).toList();
    if(sets.isEmpty)return false;
    if(!contextual(session))return sets.every((s)=>s.completed);
    return sets.any((s)=>s.completed&&s.performanceReps>0)&&sets.every(resolved);
  }
  static WorkoutExercise omitPending(WorkoutExercise current){
    return current.copyWith(sets:[
      for(final s in current.sets)
        if(!s.completed&&!s.leftCompleted&&!s.rightCompleted&&s.recordedOutcome==null)
          WorkoutSet(weight:0,reps:0,completed:false,recordedOutcome:'skipped',setType:s.setType,
            restSeconds:s.restSeconds,sideRestSeconds:s.sideRestSeconds)
        else s,
    ]);
  }
}
