import 'package:core/domain/models/body_measurement.dart';
import 'package:core/domain/models/daily_steps_state.dart';
import 'package:core/domain/models/nutrition_goal_plan.dart';
import 'package:core/domain/models/nutrition_intelligence.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/nutrition/application/nutrition_review_policy.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:test/test.dart';

void main(){
  final now=DateTime(2026,11,29,12);
  final profile=UserExperienceProfile(dateOfBirth:DateTime(2000,1,1),
    equationSexForEnergy:EnergyEquationSex.male,optionalDemographicsConsented:true);
  final plan=NutritionGoalPlan(savedAt:DateTime(2026,11,15),weightRecordId:'w',heightRecordId:'h',
    weightRecordedAt:DateTime(2026,11,15),heightRecordedAt:DateTime(2026,11,15),
    weightKg:85,heightCm:175,ageYears:26,equationSex:EnergyEquationSex.male,
    activityLevel:EnergyActivityLevel.moderate,goal:EnergyGoal.maintenance,
    estimate:const EnergyEstimate(maintenanceLow:2100,maintenanceHigh:2400,targetLow:2100,targetHigh:2400,
      referenceBmr:1700,goal:EnergyGoal.maintenance,method:'test',assumptions:[]));
  final records=[
    BodyMeasurement(id:'w',date:DateTime(2026,11,15),weightKg:85),
    BodyMeasurement(id:'h',date:DateTime(2026,11,15),heightCm:175),
  ];
  List<DailyStepsState> steps(int value)=>[
    for(var d=1;d<=7;d++)DailyStepsState(dateString:SleepDiary.dayKey(now.subtract(Duration(days:d))),
      steps:value,deviceSynced:true,lastSyncedAt:now.subtract(Duration(days:d))),
  ];
  WorkoutSession session(int days){
    final end=now.subtract(Duration(days:days,hours:1));
    return WorkoutSession(id:'s$days',routineNameSnapshot:'A',startedAt:end.subtract(const Duration(minutes:30)),
      finishedAt:end,durationSeconds:1800,exercises:[WorkoutExercise(exerciseId:'e',exerciseNameSnapshot:'Press',
        muscleGroupSnapshot:'Pecho',sets:[WorkoutSet(weight:10,reps:8,completed:true,setType:WorkoutSetType.working)])]);
  }
  final training=[session(1),session(4)];
  final evidence=[...records,for(final day in [17,18,19,24,25,26])BodyMeasurement(id:'w$day',date:DateTime(2026,11,day),weightKg:85)];
  NutritionReview review({NutritionGoalPlan? saved,UserExperienceProfile? user,bool authorized=true,
      List<BodyMeasurement>? measures,List<DailyStepsState> observations=const [],List<WorkoutSession> sessions=const [],SleepDiary? sleep})=>
    NutritionReview.evaluate(adultAuthorized:authorized,plan:saved??plan,profile:user??profile,
      records:measures??records,steps:observations,sessions:sessions,sleep:sleep??SleepDiary.empty(),recovery:null,now:now);
  test('no adult grant, missing profile and paused references cannot yield adjustment advice',(){
    expect(review(authorized:false).status,NutritionReviewStatus.unavailable);
    expect(review(user:profile.copyWith(dateOfBirth:DateTime(2010))).status,NutritionReviewStatus.unavailable);
    expect(review(user:profile.copyWith(optionalDemographicsConsented:false)).status,NutritionReviewStatus.missingInputs);
    expect(review(measures:[]).status,NutritionReviewStatus.missingInputs);
    expect(review(saved:plan.copyWith(isPaused:true)).status,NutritionReviewStatus.paused);
  });
  test('one weigh-in and poor sleep do not imply a change in calories',(){
    final result=review(measures:[...records,BodyMeasurement(id:'single',date:now,weightKg:86)],
      sleep:SleepDiary.empty().withEntry(now,240));
    expect(result.status,NutritionReviewStatus.collecting);
    expect(result.measurementsChanged,isTrue);
    expect(result.hasWeightEvidence,isFalse);
    expect(result.recoveryNeedsAttention,isTrue);
    expect(plan.estimate.targetLow,2100);
  });
  test('enough evidence keeps the plan unless a review reason exists',(){
    final stable=review(measures:evidence,observations:steps(9000),sessions:training);
    expect(stable.status,NutritionReviewStatus.keepPlan);
    expect(stable.measurementsChanged,isFalse);
    expect(stable.hasTrainingEvidence,isTrue);
    expect(stable.hasRecoveryEvidence,isFalse);
    final differing=review(measures:evidence,observations:steps(6000),sessions:training);
    expect(differing.status,NutritionReviewStatus.reviewDue);
    expect(differing.activityDiffers,isTrue);
    expect(review(saved:plan.copyWith(nextReviewAt:now)).status,NutritionReviewStatus.reviewDue);
    expect(plan.activityLevel,EnergyActivityLevel.moderate);
  });
}
