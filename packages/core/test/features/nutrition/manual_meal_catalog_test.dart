import 'package:core/features/nutrition/application/manual_meal_catalog.dart';
import 'package:test/test.dart';

void main(){
  final rice=ManualMealCatalog.foods.firstWhere((f)=>f.code=='A2');
  final rawRice=ManualMealCatalog.foods.firstWhere((f)=>f.code=='A3');
  final chicken=ManualMealCatalog.foods.firstWhere((f)=>f.code=='F82');
  test('verified edible gram amounts scale distinct cooked and uncooked records',(){
    final cooked=ManualMealCatalog.item(rice,200,adultAuthorized:true);
    final raw=ManualMealCatalog.item(rawRice,200,adultAuthorized:true);
    final meat=ManualMealCatalog.item(chicken,150,adultAuthorized:true);
    final estimate=ManualMealCatalog.meal('Almuerzo',[cooked,meat],adultAuthorized:true);
    expect(cooked.caloriesLow,230);
    expect(raw.caloriesLow,716);
    expect(estimate.caloriesLow,455);
    expect(estimate.proteinGramsLow,closeTo(50.4,0.000001));
    expect(estimate.carbsGramsLow,closeTo(50.4,0.000001));
    expect(estimate.fatGramsLow,closeTo(3.5,0.000001));
    expect(cooked.uncertaintyNote,contains('A2'));
    expect(ManualMealCatalog.foods.map((f)=>f.code).toSet().length,ManualMealCatalog.foods.length);
  });
  test('unknown food or revoked authorization never fabricate numeric totals',(){
    final cooked=ManualMealCatalog.item(rice,200,adultAuthorized:true);
    final unknown=ManualMealCatalog.descriptive('Salsa casera','una porción');
    final mixed=ManualMealCatalog.meal('Comida',[cooked,unknown],adultAuthorized:true);
    expect(mixed.numericNutritionAvailable,isFalse);
    expect(mixed.caloriesLow,isNull);
    expect(mixed.items.first.caloriesLow,isNull);
    final teen=ManualMealCatalog.meal('Comida',[cooked],adultAuthorized:false);
    expect(teen.numericNutritionAvailable,isFalse);
    expect(teen.items.first.caloriesLow,isNull);
    expect(()=>ManualMealCatalog.item(rice,0,adultAuthorized:true),throwsFormatException);
    expect(()=>ManualMealCatalog.item(rice,double.nan,adultAuthorized:true),throwsFormatException);
    expect(()=>ManualMealCatalog.meal('',[unknown],adultAuthorized:true),throwsFormatException);
  });
}
