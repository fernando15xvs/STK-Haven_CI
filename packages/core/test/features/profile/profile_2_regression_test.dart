import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/profile/application/gamification_provider.dart';
import 'package:test/test.dart';

void main(){
  test('unilateral preferences preserve legacy null and explicit false',(){
    const legacy=RoutineExercise(exerciseId:'curl',order:0,targetSets:3,targetRepsMin:8,targetRepsMax:12,restSeconds:90);
    expect(legacy.sameWeightForBothSides,isNull);
    final configured=legacy.copyWith(sameWeightForBothSides:false);
    expect(configured.copyWith(targetSets:4).sameWeightForBothSides,isFalse);
    const sessionExercise=WorkoutExercise(exerciseId:'curl',exerciseNameSnapshot:'Curl',muscleGroupSnapshot:'Bíceps',sets:[],sameWeightForBothSides:false);
    expect(sessionExercise.copyWith(notes:'Nota').sameWeightForBothSides,isFalse);
  });
  test('constancy counts valid distinct calendar dates, not preparation or duplicate workouts',(){
    WorkoutSession session(int day,String id,{bool warmup=false})=>WorkoutSession(id:id,routineNameSnapshot:'Test',
      startedAt:DateTime(2026,11,day,9),finishedAt:DateTime(2026,11,day,10),durationSeconds:3600,
      exercises:[WorkoutExercise(exerciseId:'curl',exerciseNameSnapshot:'Curl',muscleGroupSnapshot:'Bíceps',
        sets:[WorkoutSet(weight:20,reps:8,completed:true,warmup:warmup)])]);
    expect(GamificationNotifier.longestStreak([session(1,'a'),session(1,'b'),session(2,'c'),session(3,'d',warmup:true)]),2);
    expect(GamificationNotifier.longestStreak([session(1,'a'),session(2,'b'),session(3,'c')]),3);
    expect(GamificationNotifier.eligibleSet(const WorkoutSet(weight:double.nan,reps:8,completed:true)),isFalse);
  });
}
