import 'package:core/domain/models/nutrition_intelligence.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'latest_body_measurements.dart';
import 'stk_age_aware_nutrition_plans.dart';

/// The saved plan owns the active adult goal. A proposed goal is only a draft.
/// Profile and Medidas own their inputs; a nutrition snapshot is provenance,
/// not a second editable profile.
abstract final class MobileNutritionPlanPolicy {
  static StkNutritionIntent intentFor(EnergyGoal goal) => switch (goal) {
    EnergyGoal.maintenance => StkNutritionIntent.maintenance,
    EnergyGoal.gradualGain => StkNutritionIntent.volume,
    EnergyGoal.gradualLoss => StkNutritionIntent.deficit,
  };

  static EnergyGoal goalFor(StkNutritionIntent intent) => switch (intent) {
    StkNutritionIntent.maintenance => EnergyGoal.maintenance,
    StkNutritionIntent.volume => EnergyGoal.gradualGain,
    StkNutritionIntent.deficit => EnergyGoal.gradualLoss,
  };

  /// The outside-training preference is intentionally not an activity
  /// multiplier. The user still confirms total activity in the energy plan.
  static AdultEnergyProfile inputs({
    required UserExperienceProfile? profile,
    required LatestBodyMeasurements body,
    required EnergyActivityLevel? totalActivity,
    required EnergyGoal goal,
    required DateTime now,
    required bool adultAuthorized,
  }) {
    final age = profile?.optionalDemographicsConsented == true ? profile?.ageAt(now) : null;
    if (!adultAuthorized || (age != null && age < 18)) {
      throw const FormatException('El plan requiere acceso adulto vigente.');
    }
    if (age == null) throw const FormatException('Completa tu edad en Perfil.');
    final sex = profile?.equationSexForEnergy;
    if (sex == null) throw const FormatException('Completa el parámetro de energía en Perfil.');
    final weight = body.weightKg?.value, height = body.heightCm?.value;
    if (weight == null || height == null) throw const FormatException('Registra peso y altura en Medidas.');
    if (totalActivity == null) throw const FormatException('Confirma tu actividad total antes de calcular.');
    return AdultEnergyProfile(ageYears: age, heightCm: height, weightKg: weight,
      equationSex: sex, activityLevel: totalActivity, goal: goal);
  }
}
