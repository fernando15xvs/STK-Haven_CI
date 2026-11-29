import 'package:core/domain/models/nutrition_intelligence.dart';

/// Small, offline catalog. Values per 100 g edible portion from INS Peru,
/// Tablas Peruanas de Composición de Alimentos, accessed 2026-11-29.
/// https://tablasperuanas.ins.gob.pe/ (codes below).
/// Explicit preparation is essential; no fuzzy nutritional substitution.
class ManualFoodReference {
  const ManualFoodReference(this.code,this.name,this.kcal,this.protein,this.carbs,this.fat);
  final String code,name;
  final int kcal;
  final double protein,carbs,fat;
}
abstract final class ManualMealCatalog {
  static const foods = <ManualFoodReference>[
    ManualFoodReference('A2','Arroz blanco cocido',115,2.4,25.2,0.1),
    ManualFoodReference('A3','Arroz blanco corriente crudo',358,7.8,77.6,0.7),
    ManualFoodReference('A6','Avena en hojuelas cocida',54,1.3,10.9,0.5),
    ManualFoodReference('A7','Avena en hojuelas cruda',333,13.3,72.2,4),
    ManualFoodReference('A53','Quinua cocida',89,2.8,16.3,1.3),
    ManualFoodReference('A54','Quinua cruda',351,13.6,66.6,5.8),
    ManualFoodReference('A23','Tallarín fortificado sancochado',90,3.1,21.3,0),
    ManualFoodReference('F82','Pechuga de pollo sin piel, sancochada sin sal',150,30.4,0,2.2),
    ManualFoodReference('J3','Huevo de gallina entero sancochado',148,12.8,0.8,9.9),
    ManualFoodReference('U37','Yuca blanca sancochada',136,0.5,36.4,0.2),
  ];
  static const source = 'INS Perú · TPCA · valores por 100 g de parte comestible';
  static FoodVisionItem item(ManualFoodReference food, double grams, {required bool adultAuthorized}) {
    if (!grams.isFinite || grams<=0 || grams>2000 || !foods.contains(food)) {
      throw const FormatException('Revisa alimento y cantidad.');
    }
    final scale=grams/100;
    return FoodVisionItem(name:food.name,portionDescription:'${grams.toStringAsFixed(grams==grams.roundToDouble()?0:1)} g',
      confidence:FoodVisionConfidence.medium,uncertaintyNote:'$source · ${food.code}; estimación de composición.',
      gramsLow:adultAuthorized?grams.floor():null,gramsHigh:adultAuthorized?grams.ceil():null,
      caloriesLow:adultAuthorized?(food.kcal*scale).floor():null,
      caloriesHigh:adultAuthorized?(food.kcal*scale).ceil():null,
      proteinGramsLow:adultAuthorized?food.protein*scale:null,proteinGramsHigh:adultAuthorized?food.protein*scale:null,
      carbsGramsLow:adultAuthorized?food.carbs*scale:null,carbsGramsHigh:adultAuthorized?food.carbs*scale:null,
      fatGramsLow:adultAuthorized?food.fat*scale:null,fatGramsHigh:adultAuthorized?food.fat*scale:null);
  }
  static FoodVisionItem descriptive(String name,String portion) {
    if(name.trim().isEmpty||name.trim().length>100||portion.trim().length>100) {
      throw const FormatException('Revisa el nombre y la porción.');
    }
    return FoodVisionItem(name:name.trim(),portionDescription:portion.trim(),
      confidence:FoodVisionConfidence.low,uncertaintyNote:'Descripción del usuario; sin composición verificada.');
  }
  static FoodVisionEstimate meal(String name,List<FoodVisionItem> items,{required bool adultAuthorized}) {
    if(name.trim().isEmpty||name.trim().length>100||items.isEmpty||items.length>30) {
      throw const FormatException('Indica el nombre y al menos un alimento.');
    }
    bool valid(num? low,num? high)=>low!=null&&high!=null&&low.isFinite&&high.isFinite&&low>=0&&high>=low;
    final complete=adultAuthorized&&items.every((i)=>valid(i.caloriesLow,i.caloriesHigh)&&
      valid(i.proteinGramsLow,i.proteinGramsHigh)&&valid(i.carbsGramsLow,i.carbsGramsHigh)&&valid(i.fatGramsLow,i.fatGramsHigh));
    double? sum(num? Function(FoodVisionItem) field)=>complete?items.fold<double>(0,(a,b)=>a+field(b)!.toDouble()):null;
    final estimate=FoodVisionEstimate(dishName:name.trim(),items:List.unmodifiable(items),
      confidence:FoodVisionConfidence.medium,numericNutritionAvailable:complete,
      caloriesLow:sum((i)=>i.caloriesLow)?.floor(),caloriesHigh:sum((i)=>i.caloriesHigh)?.ceil(),
      proteinGramsLow:sum((i)=>i.proteinGramsLow),proteinGramsHigh:sum((i)=>i.proteinGramsHigh),
      carbsGramsLow:sum((i)=>i.carbsGramsLow),carbsGramsHigh:sum((i)=>i.carbsGramsHigh),
      fatGramsLow:sum((i)=>i.fatGramsLow),fatGramsHigh:sum((i)=>i.fatGramsHigh),
      disclaimer:complete?'Composición estimada de alimentos del catálogo INS Perú; depende de preparación y cantidad.':
        'Registro descriptivo: falta composición verificable de uno o más alimentos.');
    return complete?estimate:estimate.withoutNumericNutrition();
  }
}
