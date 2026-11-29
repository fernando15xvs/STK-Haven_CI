import 'package:core/domain/models/nutrition_intelligence.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/features/nutrition/application/latest_body_measurements.dart';
import 'package:core/features/nutrition/application/mobile_nutrition_plan_policy.dart';
import 'package:core/features/nutrition/application/stk_age_aware_nutrition_plans.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026, 11, 29);
  final profile = UserExperienceProfile(dateOfBirth: DateTime(2000, 1, 1),
    equationSexForEnergy: EnergyEquationSex.male, optionalDemographicsConsented: true,
    dailyActivityLevel: DailyActivityLevel.moderate);
  final body = LatestBodyMeasurements(
    weightKg: LatestBodyValue(value: 85, recordId: 'weight', recordedAt: now),
    heightCm: LatestBodyValue(value: 175, recordId: 'height', recordedAt: now));
  test('goal mapping round trips', () {
    for (final goal in EnergyGoal.values) {
      expect(MobileNutritionPlanPolicy.goalFor(MobileNutritionPlanPolicy.intentFor(goal)), goal);
    }
    expect(MobileNutritionPlanPolicy.goalFor(StkNutritionIntent.volume), EnergyGoal.gradualGain);
  });
  test('uses actual profile and measures, without inferring total activity', () {
    AdultEnergyProfile calculate(UserExperienceProfile p, EnergyActivityLevel? activity, bool allowed) =>
      MobileNutritionPlanPolicy.inputs(profile: p, body: body, totalActivity: activity,
        goal: EnergyGoal.maintenance, now: now, adultAuthorized: allowed);
    expect(() => calculate(profile, null, true), throwsFormatException);
    expect(() => calculate(profile, EnergyActivityLevel.moderate, false), throwsFormatException);
    expect(() => calculate(profile.copyWith(optionalDemographicsConsented: false), EnergyActivityLevel.moderate, true), throwsFormatException);
    expect(() => calculate(profile.copyWith(dateOfBirth: DateTime(2010)), EnergyActivityLevel.moderate, true), throwsFormatException);
    final result = calculate(profile, EnergyActivityLevel.high, true);
    expect(result.weightKg, 85);
    expect(result.heightCm, 175);
    expect(result.activityLevel, EnergyActivityLevel.high);
  });
}
