import 'dart:io';
import 'package:core/domain/models/macro_distribution.dart';
import 'package:core/domain/models/nutrition_goal_plan.dart';
import 'package:core/domain/models/nutrition_intelligence.dart';
import 'package:core/features/nutrition/data/nutrition_goal_plan_repository.dart';
import 'package:hive/hive.dart';
import 'package:test/test.dart';

const estimate = EnergyEstimate(maintenanceLow: 2100, maintenanceHigh: 2400,
  targetLow: 2100, targetHigh: 2400, referenceBmr: 1460, goal: EnergyGoal.maintenance,
  method: 'test', assumptions: []);
NutritionGoalPlan plan({int age = 27, int day = 15}) => NutritionGoalPlan(
  savedAt: DateTime(2026, 11, day), weightRecordId: 'w', heightRecordId: 'h',
  weightRecordedAt: DateTime(2026, 11, 14), heightRecordedAt: DateTime(2026, 10, 20),
  weightKg: 72, heightCm: 173, ageYears: age, equationSex: EnergyEquationSex.female,
  activityLevel: EnergyActivityLevel.moderate, goal: EnergyGoal.maintenance, estimate: estimate);

void main() {
  final valid = MacroDistribution.fromPercentages(estimate, 27, proteinPercent: 20, fatPercent: 25)!;
  test('custom allocation keeps rounded energy and all ratios within the saved range', () {
    expect(valid.isValidFor(estimate, 27), isTrue);
    expect(valid.energy, inInclusiveRange(2100, 2400));
    expect(MacroDistribution.fromPercentages(estimate, 18, proteinPercent: 20, fatPercent: 25), isNull);
    expect(MacroDistribution.fromPercentages(estimate, 27, proteinPercent: 35, fatPercent: 35), isNull);
    expect(MacroDistribution.fromPercentages(estimate, 27, proteinPercent: 5, fatPercent: 25), isNull);
    expect(const MacroDistribution(999999999, 100, 100).isValidFor(estimate, 27), isFalse);
  });
  test('optional custom macros survive JSON and lifecycle, invalid payloads retain the plan', () {
    final original = plan();
    expect(NutritionGoalPlan.fromJson(original.toJson()).customMacros, isNull);
    final customized = original.copyWith(customMacros: valid);
    final restored = NutritionGoalPlan.fromJson(customized.toJson());
    expect(restored.customMacros?.toJson(), valid.toJson());
    expect(restored.copyWith(isPaused: true).customMacros?.toJson(), valid.toJson());
    expect(restored.copyWith(clearCustomMacros: true).customMacros, isNull);
    final corrupted = restored.toJson()..['customMacros'] = {'proteinG': -100, 'carbsG': 2, 'fatG': 1};
    expect(NutritionGoalPlan.fromJson(corrupted).customMacros, isNull);
    expect(NutritionGoalPlan.fromJson(corrupted).estimate.targetLow, 2100);
    expect(NutritionGoalPlan.fromJson(plan(age: 18).copyWith(customMacros: valid).toJson()).customMacros, isNull);
  });
  test('account-scoped edits preserve energy/history, reject stale and paused plans', () async {
    final dir = await Directory.systemTemp.createTemp('stk_macro_test');
    Hive.init(dir.path);
    final box = await Hive.openBox<dynamic>('macros');
    try {
      final a = NutritionGoalPlanRepository(box, 'a');
      final b = NutritionGoalPlanRepository(box, 'b');
      await a.save(plan(day: 15));
      await b.save(plan(day: 15));
      await a.save(plan(day: 16));
      final before = a.read()!;
      final edited = await a.updateMacros(before, valid);
      expect(edited.savedAt, before.savedAt);
      expect(edited.estimate.targetLow, before.estimate.targetLow);
      expect(a.previousPlans().length, 1);
      expect(b.read()!.customMacros, isNull);
      await expectLater(a.updateMacros(before, null), throwsStateError);
      final reset = await a.updateMacros(edited, null);
      expect(reset.customMacros, isNull);
      expect(a.previousPlans().length, 1);
      await a.save(reset.copyWith(isPaused: true));
      await expectLater(a.updateMacros(a.read()!, valid), throwsStateError);
    } finally {
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });
}
