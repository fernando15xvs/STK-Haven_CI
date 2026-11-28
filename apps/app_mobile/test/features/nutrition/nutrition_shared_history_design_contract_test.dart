import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main(){
  test('Nutrition shares theme, measure history and explicit user-owned wellness settings',(){
    final overview=File('lib/features/nutrition/presentation/widgets/nutrition_overview_sections.dart').readAsStringSync();
    final food=File('lib/features/nutrition/presentation/pages/nutrition_food_presentation.dart').readAsStringSync();
    final summary=File('lib/features/progress/presentation/widgets/body_measurement_summary.dart').readAsStringSync();
    expect(overview,contains('PremiumCard('));
    expect(overview,isNot(contains('color: colors.primaryContainer')));
    expect(overview,contains('NutritionDailyContext.recordedTrainingToday('));
    expect(overview,contains('LatestBodyMeasurements.fromRecords(records,asOf:now)'));
    expect(overview,contains('NutritionWeightTrend.fromRecords(records,asOf:now)'));
    expect(overview,contains('FitnessFormatter.formatMeasuredWeight('));
    expect(overview,contains('FitnessFormatter.formatWeightChange('));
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
