import 'package:core/core/constants/preset_exercises.dart';
import 'package:core/core/constants/preset_programs.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/features/programs/application/program_catalog.dart';
import 'package:core/features/onboarding/application/onboarding_recommendation_service.dart';
import 'package:core/features/routines/application/routine_template_service.dart';
import 'package:test/test.dart';

void main(){
  test('one catalog has unique variants, valid exercise references and frequencies',(){
    final exercises={for(final e in presetExercises)e.id:e};
    expect(presetPrograms.map((p)=>p.id).toSet().length,presetPrograms.length);
    final flattened=buildRoutineTemplates();
    for(final p in presetPrograms){
      expect(ProgramCatalog.familyOf(p.id),isNot(ProgramFamily.other));
      expect(p.routines.expand((r)=>r.scheduledDays).toSet().length,p.daysPerWeek,reason:p.id);
      for(final (i,r) in p.routines.indexed){
        expect(r.exercises,isNotEmpty);
        expect(flattened.where((t)=>t.id=='${p.id}_$i').length,1);
        for(final e in r.exercises){
          expect(exercises.containsKey(e.exerciseId),isTrue,reason:'${p.id}: ${e.exerciseId}');
          expect(e.targetSets,greaterThan(0));
          if(ProgramCatalog.isHome(p))expect(['Mancuernas','Peso corporal'],contains(exercises[e.exerciseId]!.equipment));
        }
        final materialized=materializePresetExercises(r.exercises);
        expect(materialized.map((e)=>e.exerciseId),orderedEquals(r.exercises.map((e)=>e.exerciseId)));
        expect(materialized.where((e)=>e.exerciseId=='exv2_single_arm_db_row').every((e)=>e.unilateral&&e.unilateralTarget==UnilateralTarget.back),isTrue);
      }
    }
    expect(ProgramCatalog.variants(ProgramFamily.arnold).map((p)=>p.daysPerWeek),orderedEquals([3,6]));
    expect(ProgramCatalog.variants(ProgramFamily.bro).single.daysPerWeek,5);
  });

  test('visible routines preserve active order, other plans and legacy payloads',(){
    final now=DateTime(2026,12,1);
    Routine r(String id)=>Routine(id:id,name:id,scheduledDays:const [],exercises:const [],createdAt:now);
    TrainingProgram p(String id,List<String> ids,{bool active=false})=>TrainingProgram(
      id:id,name:id,routineIds:ids,createdAt:now,startedAt:now,isActive:active);
    final routines=[r('independent'),r('a'),r('b'),r('old')];
    final active=p('active',['b','a','missing','b'],active:true);
    final old=p('old',['old','a']);
    expect(ProgramCatalog.visibleRoutines(routines,[active,old],active).map((r)=>r.id),orderedEquals(['b','a']));
    expect(ProgramCatalog.visibleRoutines(routines,[active,old],null).map((r)=>r.id),orderedEquals(['independent']));
    expect(old.routineIds,['old','a']);
    final source=active.copyWith(sourcePresetId:'prog_ppl_3');
    expect(TrainingProgram.fromJson(source.toJson()).sourcePresetId,'prog_ppl_3');
    expect(TrainingProgram.fromJson(active.toJson()).sourcePresetId,isNull);
    expect(source.duplicate(newId:'copy',newName:'copy',now:now).sourcePresetId,'prog_ppl_3');
  });

  test('recommendations respect declared age, availability, equipment and time',(){
    final adult=UserExperienceProfile(
      eligibilityBirthDate:DateTime(DateTime.now().year-30,1,1),
      planningPreference:PlanningPreference.recommendation,
      trainingExperience:TrainingExperience.intermediate,
      trainingGoal:TrainingGoal.hypertrophy,
      trainingEnvironment:TrainingEnvironment.fullGym,
      trainingDaysPerWeek:1);
    expect(OnboardingRecommendationService.recommend(adult)?.id,'prog_fullbody_1');
    for(final days in [1,2,3,4,5,6,7]){
      for(final level in TrainingExperience.values){
        final home=adult.copyWith(trainingDaysPerWeek:days,trainingExperience:level,
          trainingEnvironment:TrainingEnvironment.homeWeights,sessionDuration:SessionDurationPreference.minutes30);
        final choice=OnboardingRecommendationService.recommend(home)!;
        expect(ProgramCatalog.isHome(choice),isTrue);
        expect(choice.daysPerWeek,lessThanOrEqualTo(days));
        expect(ProgramCatalog.estimatedSessionMinutes(choice),lessThanOrEqualTo(30));
      }
    }
    final short=adult.copyWith(trainingDaysPerWeek:6,sessionDuration:SessionDurationPreference.minutes30);
    expect(ProgramCatalog.estimatedSessionMinutes(OnboardingRecommendationService.recommend(short)!),lessThanOrEqualTo(30));
    expect(OnboardingRecommendationService.recommend(adult.copyWith(trainingEnvironment:TrainingEnvironment.minimalEquipment)),isNull);
    final self=adult.copyWith(planningPreference:PlanningPreference.selfDirected);
    expect(OnboardingRecommendationService.recommend(self),isNull);
    expect(OnboardingRecommendationService.recommend(self,explicitlyRequested:true),isNotNull);
    expect(OnboardingRecommendationService.recommend(self.copyWith(eligibilityBirthDate:DateTime(DateTime.now().year-16,1,1)),explicitlyRequested:true),isNull);
  });
}
