import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main(){
  test('Nutrition shares theme, measure history and explicit user-owned wellness settings',(){
    final overview=File('lib/features/nutrition/presentation/widgets/nutrition_overview_sections.dart').readAsStringSync();
    final food=File('lib/features/nutrition/presentation/pages/nutrition_food_presentation.dart').readAsStringSync();
    final summary=File('lib/features/progress/presentation/widgets/body_measurement_summary.dart').readAsStringSync();
    expect(overview,contains('PremiumCard('));
    expect(overview,isNot(contains('color: colors.primaryContainer')));
    final review=File('../../packages/core/lib/features/nutrition/application/nutrition_review_policy.dart').readAsStringSync();
    expect(overview,contains('NutritionReview.evaluate('));
    expect(review,contains('LatestBodyMeasurements.fromRecords(records,asOf:now)'));
    expect(review,contains('NutritionDailyContext.weightReview('));
    expect(overview,isNot(contains('FitnessFormatter.formatMeasuredWeight(')));
    expect(overview,isNot(contains('FitnessFormatter.formatWeightChange(')));
    expect(summary,contains('FitnessFormatter.formatMeasuredWeight('));
    expect(summary,contains('FitnessFormatter.formatWeightChange('));
    expect(overview.split('openNutritionWellnessSettings(context,water:true').length-1,1);
    expect(overview.split('openNutritionWellnessSettings(context,water:false').length-1,1);
    expect(food,contains('PremiumCard('));
    expect(food,contains("ValueKey('nutrition_mobile_analyze_photo')"));
    expect(food,contains("ValueKey('nutrition_mobile_discard_photo')"));
    expect(food,contains('BorderRadius.circular(ui.cardRadius)'));
  });
}
