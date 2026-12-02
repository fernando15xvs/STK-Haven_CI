import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/gamification_state.dart';
import 'package:core/features/profile/application/profile_edit_policy.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/progression_suggestion.dart';
import 'package:core/features/workout/application/active_workout_suggestions_provider.dart';
import 'package:core/features/workout/application/progression_engine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/profile/application/gamification_provider.dart';
import 'package:test/test.dart';

void main(){
  test('optional display name shares normalization and validation',(){
    expect(ProfileEditPolicy.normalizeDisplayName('  Atleta  '),'Atleta');
    expect(ProfileEditPolicy.normalizeDisplayName('  '),'');
    expect(()=>ProfileEditPolicy.normalizeDisplayName('a\nb'),throwsFormatException);
  });
  test('new medals use dated full sessions, distinct weeks and preserve historical XP',(){
    WorkoutSession session(int day,String id,{bool partial=false})=>WorkoutSession(id:id,routineNameSnapshot:'Test',startedAt:DateTime(2025,1,day,9),finishedAt:DateTime(2025,1,day,10),durationSeconds:3600,exercises:[WorkoutExercise(exerciseId:'curl',exerciseNameSnapshot:'Curl',muscleGroupSnapshot:'Bíceps',sets:[const WorkoutSet(weight:20,reps:8,completed:true),if(partial)const WorkoutSet(weight:20,reps:0,completed:false)])]);
    final history=[for(var i=1;i<=10;i++)session(i*7,'s$i'),session(1,'s1'),session(2,'partial',partial:true)];
    final result=GamificationNotifier.recognizeHistory(const GamificationState(xp:300,level:2),history,DateTime(2025,5,1));
    expect(result.xp,300);expect(result.achievements.firstWhere((a)=>a.id=='sessions_10').isUnlocked,isTrue);
    expect(result.achievements.firstWhere((a)=>a.id=='sessions_25').progress,.4);
    expect(result.achievements.firstWhere((a)=>a.id=='weeks_4').isUnlocked,isTrue);
    final rebuilt=GamificationNotifier.recognizeHistory(result,[],DateTime(2025,6,1));
    expect(rebuilt.achievements.firstWhere((a)=>a.id=='sessions_10').isUnlocked,isTrue);
  });
  test('weekly workout reminders preserve previous daily behavior and round trip', () {
    final old = SettingsState.fromJson({});
    expect(old.workoutReminderDaysMask, 127);
    final weekdays = old.copyWith(workoutReminderDaysMask: 31);
    expect(SettingsState.fromJson(weekdays.toJson()).workoutReminderDaysMask, 31);
    expect(SettingsState.fromJson({'workoutReminderDaysMask': 0}).workoutReminderDaysMask, 127);
    expect(SettingsState.fromJson({'workoutReminderDaysMask': 128}).workoutReminderDaysMask, 127);
  });
  test('progression uses each recorded side independently and refuses legacy evidence', () {
    WorkoutSession session(String id, int day, WorkoutSet set) => WorkoutSession(
      id: id, routineNameSnapshot: 'Test', startedAt: DateTime(2026, 11, day, 9),
      finishedAt: DateTime(2026, 11, day, 10), durationSeconds: 3600,
      exercises: [WorkoutExercise(exerciseId: 'curl', exerciseNameSnapshot: 'Curl',
        muscleGroupSnapshot: 'Bíceps', unilateral: true, sets: [set])],
    );
    const actual = WorkoutSet(weight: 20, reps: 8, completed: true,
      leftCompleted: true, rightCompleted: true, leftWeight: 20, leftReps: 12, leftRir: 3,
      rightWeight: 24, rightReps: 8, rightRir: 2);
    final now = session('now', 2, actual);
    final before = session('before', 1, actual);
    const target = RoutineExercise(exerciseId: 'curl', order: 0, targetSets: 1,
      targetRepsMin: 8, targetRepsMax: 12, restSeconds: 90);
    ProgressionSuggestion analyze(WorkoutSide side) => ProgressionEngine.analyze(
      session: projectUnilateralPerformance(now, 'curl', side)!,
      recentSessions: [projectUnilateralPerformance(before, 'curl', side)!],
      routineTargets: [target], isRirEnabled: true, defaultIncrementKg: 1,
    ).single;
    expect(analyze(WorkoutSide.left).type, ProgressionType.increase);
    expect(analyze(WorkoutSide.left).suggestedWeightKg, 21);
    expect(analyze(WorkoutSide.right).type, ProgressionType.maintain);
    expect(analyze(WorkoutSide.right).currentWeightKg, 24);
    final legacy = session('legacy', 1, const WorkoutSet(weight: 20, reps: 12, completed: true));
    expect(projectUnilateralPerformance(legacy, 'curl', WorkoutSide.left), isNull);
    final partial = session('partial', 1, actual.copyWith(rightCompleted: false, completed: false));
    expect(projectUnilateralPerformance(partial, 'curl', WorkoutSide.right), isNull);
  });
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
