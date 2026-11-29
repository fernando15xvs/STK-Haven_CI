import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main(){
  test('direct confirmation and manual diary reuse the account history, with explicit numeric access',(){
    final root='lib/features/nutrition/presentation/pages/';
    final page=File('${root}nutrition_intelligence_page.dart').readAsStringSync();
    final food=File('${root}nutrition_food_presentation.dart').readAsStringSync();
    final history=File('${root}nutrition_history_presentation.dart').readAsStringSync();
    final save=page.substring(page.indexOf('Future<void> _saveMobileMeal('),page.indexOf('Future<void> _importLegacyHistory('));
    expect(save,contains('if(_savingMeal||_analyzing||_pickingPhoto)return;'));
    expect(save,contains('_sameMutationSession(sessionAtStart)'));
    expect(save.indexOf('hasVerifiedAccess()'),lessThan(save.indexOf('_historyRepository.save(')));
    expect(save,contains('consumedAt:consumed,consumedFraction:fraction'));
    expect(food,contains('confirmMeal:true'));
    expect(food,contains('Guardar solo el análisis'));
    expect(history,contains('NutritionFoodDiary.mealsForDay('));
    expect(history,contains('NutritionFoodDiary.numericSummary('));
    expect(history,contains('Las comidas descriptivas no se cuentan como cero.'));
    expect(page,contains('_foodEntryId=const Uuid().v4()'));
  });
}
