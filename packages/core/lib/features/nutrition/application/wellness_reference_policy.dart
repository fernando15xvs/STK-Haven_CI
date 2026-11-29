import 'package:core/domain/models/user_experience_profile.dart';
import 'wellness_goal_suggestions.dart';
import 'stk_age_aware_nutrition_plans.dart';

/// Product references, not clinical prescriptions. No automatic mutation.
/// Weight-based oral fluid heuristic: NHS oral fluid guidance uses 30–35
/// ml/kg; other beverages contribute too. This is not an exact water need.
/// https://www.nhs.uk/live-well/eat-well/food-guidelines-and-food-labels/water-drinks-nutrition/
/// https://doclibrary-rcht.cornwall.nhs.uk/GET/d10172405
abstract final class WellnessReferencePolicy {
  static int? hydrationMl({required int? age, required double? weightKg,
      required bool adultAuthorized, required bool fluidRestriction}) {
    // Conservative scope for a nonclinical heuristic; outside this scope
    // retain personal goals and avoid extrapolating with actual body mass.
    if (!adultAuthorized || fluidRestriction || age == null || age < 18 ||
        age > 64 || weightKg == null || !weightKg.isFinite ||
        weightKg < 40 || weightKg > 100) return null;
    return (weightKg * 30 / 100).round() * 100;
  }

  /// Baseline takes precedence. No phase-based step multiplier and no
  /// increases when recovery is poor. Starting bands are product defaults,
  /// not evidence of a person's actual step count or clinical targets.
  static int? steps({required int? age, required bool adultAuthorized,
      required Iterable<int> recordedSteps, required DailyActivityLevel? dailyActivity,
      required bool lowRecovery}) {
    if (!adultAuthorized || age == null || age < 18) return null;
    final observations = recordedSteps.where((v) => v >= 0 && v <= 250000).toList();
    final baseline = WellnessGoalSuggestions.stepsFromBaseline(observations);
    if (baseline != null) return baseline;
    if (observations.length >= 7 || lowRecovery || dailyActivity == null) return null;
    return switch (dailyActivity) {
      DailyActivityLevel.mostlySeated => 3000,
      DailyActivityLevel.light => 4000,
      DailyActivityLevel.moderate => 5000,
      DailyActivityLevel.high => 6000,
      DailyActivityLevel.physicalWork => 7000,
    };
  }

  static String activityContext(StkNutritionIntent? intent, {required bool lowRecovery}) {
    if (lowRecovery) return 'Prioriza recuperación y movimiento cómodo. No aumentes la meta por un día difícil.';
    return switch (intent) {
      StkNutritionIntent.volume => 'Mantén una actividad compatible con tu fuerza y recuperación.',
      StkNutritionIntent.deficit => 'Mantén movimiento sostenible; no uses pasos para compensar comidas.',
      StkNutritionIntent.maintenance => 'Mantén una actividad habitual sostenible.',
      null => 'Empieza desde tu capacidad habitual, sin perseguir una cifra a toda costa.',
    };
  }
}
