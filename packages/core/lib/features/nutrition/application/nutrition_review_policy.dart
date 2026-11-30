import 'package:core/domain/models/body_measurement.dart';
import 'package:core/domain/models/daily_steps_state.dart';
import 'package:core/domain/models/nutrition_goal_plan.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart' show isRecordedTrainingActivityAsOf;
import 'adult_activity_suggestion.dart';
import 'latest_body_measurements.dart';
import 'nutrition_daily_context.dart';
import 'nutrition_plan_measurement_review.dart';

enum NutritionReviewStatus { unavailable, noPlan, paused, missingInputs, reviewDue, collecting, keepPlan }

/// Read-only interpretation. Neither evidence nor a due date changes any
/// saved target. A single measurement is not a trend or a reason to cut food.
class NutritionReview {
  const NutritionReview({required this.status, this.measurementsChanged=false,
    this.profileChanged=false,this.activityDiffers=false,this.due=false,
    this.hasMeasurements=false,this.hasWeightEvidence=false,this.hasActivityEvidence=false,
    this.hasTrainingEvidence=false,this.hasRecoveryEvidence=false,this.recoveryNeedsAttention=false});
  final NutritionReviewStatus status;
  final bool measurementsChanged,profileChanged,activityDiffers,due;
  final bool hasMeasurements,hasWeightEvidence,hasActivityEvidence,hasTrainingEvidence;
  final bool hasRecoveryEvidence,recoveryNeedsAttention;

  static NutritionReview evaluate({required bool adultAuthorized,
    required NutritionGoalPlan? plan,required UserExperienceProfile? profile,
    required Iterable<BodyMeasurement> records,required Iterable<DailyStepsState> steps,
    required Iterable<WorkoutSession> sessions,required SleepDiary sleep,
    required RecoveryCheckIn? recovery,required DateTime now}) {
    final age=profile?.ageAt(now);
    if(!adultAuthorized||age==null||age<18) {
      return const NutritionReview(status:NutritionReviewStatus.unavailable);
    }
    if(plan==null)return const NutritionReview(status:NutritionReviewStatus.noPlan);
    if(plan.isPaused)return const NutritionReview(status:NutritionReviewStatus.paused);
    final body=LatestBodyMeasurements.fromRecords(records,asOf:now);
    final measurement=NutritionPlanMeasurementReview.compare(plan,body);
    final hasProfile=profile?.optionalDemographicsConsented==true&&profile?.equationSexForEnergy!=null;
    final profileChanged=hasProfile&&(age!=plan.ageYears||profile?.equationSexForEnergy!=plan.equationSex);
    final activity=AdultActivitySuggestionPolicy.suggest(recordedSteps:steps,sessions:sessions,now:now);
    final weight=NutritionDailyContext.weightReview(records,now);
    final today=now.toLocal();
    final start=DateTime(today.year,today.month,today.day-13);
    final training=sessions.any((s)=>!s.finishedAt.toLocal().isBefore(start)&&isRecordedTrainingActivityAsOf(s,now));
    final check=recovery!=null&&!recovery.updatedAt.isAfter(now)&&
      SleepDiary.dayKey(recovery.date)==SleepDiary.dayKey(today)?recovery:null;
    final minutes=sleep.minutesFor(today);
    final low=(minutes!=null&&minutes<360)||(check!=null&&
      (check.painReported||check.energy<=2||check.soreness>=4));
    final due=plan.nextReviewAt!=null&&!plan.nextReviewAt!.isAfter(now);
    final differs=activity!=null&&activity.level!=plan.activityLevel;
    // Same-value re-recording is not a material input change.
    final changed=measurement.needsReview&&measurement.canRecalculate&&
      (body.weightKg!.value!=plan.weightKg||body.heightCm!.value!=plan.heightCm);
    final status=!hasProfile||!measurement.canRecalculate?NutritionReviewStatus.missingInputs:
      due||profileChanged||differs?NutritionReviewStatus.reviewDue:
      weight==null||activity==null?NutritionReviewStatus.collecting:
      changed?NutritionReviewStatus.reviewDue:NutritionReviewStatus.keepPlan;
    return NutritionReview(status:status,measurementsChanged:changed,profileChanged:profileChanged,
      activityDiffers:differs,due:due,hasMeasurements:measurement.canRecalculate,
      hasWeightEvidence:weight!=null,hasActivityEvidence:activity!=null,
      hasTrainingEvidence:training,hasRecoveryEvidence:minutes!=null||check!=null,
      recoveryNeedsAttention:low);
  }
}
