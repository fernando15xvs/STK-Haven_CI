import 'package:core/domain/models/nutrition_intelligence.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/nutrition/presentation/widgets/manual_meal_editor.dart';

void main(){
  testWidgets('descriptive meal can be saved with no photo or invented nutrients', (tester)async{
    FoodVisionEstimate? result;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(child:
      ManualMealEditor(adultAuthorized:false,onConfirm:(value)=>result=value,onCancel:(){})))));
    final fields=find.byType(TextField);
    await tester.enterText(fields.at(0),'Almuerzo');
    await tester.enterText(fields.at(1),'Ensalada');
    await tester.enterText(fields.at(2),'Una porción');
    await tester.ensureVisible(find.text('Añadir'));
    await tester.tap(find.text('Añadir'));
    await tester.pumpAndSettle();
    expect(tester.takeException(),isNull);
    await tester.ensureVisible(find.text('Confirmar comida'));
    await tester.tap(find.text('Confirmar comida'));
    expect(result?.dishName,'Almuerzo');
    expect(result?.items.single.name,'Ensalada');
    expect(result?.numericNutritionAvailable,isFalse);
  });
}
