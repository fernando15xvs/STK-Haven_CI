import 'package:core/domain/models/macro_distribution.dart';
import 'package:core/domain/models/nutrition_goal_plan.dart';
import 'package:core/domain/models/nutrition_intelligence.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/nutrition/presentation/widgets/macro_distribution_editor.dart';

void main() {
  testWidgets('editor is accessible at large text, cancel is not a save, preview is valid', (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final plan = NutritionGoalPlan(savedAt: DateTime(2026,11,29), weightRecordId: 'w', heightRecordId: 'h',
      weightRecordedAt: DateTime(2026,11,29), heightRecordedAt: DateTime(2026,11,29),
      weightKg: 85, heightCm: 175, ageYears: 22, equationSex: EnergyEquationSex.male,
      activityLevel: EnergyActivityLevel.moderate, goal: EnergyGoal.maintenance,
      estimate: const EnergyEstimate(maintenanceLow: 2100, maintenanceHigh: 2400,
        targetLow: 2100, targetHigh: 2400, referenceBmr: 1700, goal: EnergyGoal.maintenance,
        method: 'test', assumptions: []));
    MacroDistribution? confirmed;
    var canceled = false;
    await tester.pumpWidget(MaterialApp(home: MediaQuery(data: const MediaQueryData(textScaler: TextScaler.linear(2)),
      child: Scaffold(body: SingleChildScrollView(child: MacroDistributionEditor(plan: plan, initial: null,
        onConfirm: (value) => confirmed = value, onCancel: () => canceled = true))))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Cancelar'));
    await tester.tap(find.text('Cancelar'));
    expect(canceled, isTrue);
    expect(confirmed, isNull);
    await tester.ensureVisible(find.text('Guardar referencia'));
    await tester.tap(find.text('Guardar referencia'));
    expect(confirmed?.isValidFor(plan.estimate, 22), isTrue);
  });
}
