import 'package:core/features/nutrition/application/nutrition_review_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/nutrition/presentation/widgets/nutrition_overview_sections.dart';

void main(){
  testWidgets('review is legible at 320dp with large text, uses explicit navigation, and hides inaccessible state',(tester)async{
    tester.view.physicalSize=const Size(320,720);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var opens=0,reviews=0,measurements=0;
    Widget screen(NutritionReviewStatus status,{bool detailed=true})=>MaterialApp(
      theme:ThemeData.dark(),home:MediaQuery(data:const MediaQueryData(textScaler:TextScaler.linear(2)),
        child:Scaffold(body:SingleChildScrollView(padding:const EdgeInsets.all(12),
          child:NutritionReviewContent(review:NutritionReview(status:status,hasMeasurements:true,
            hasWeightEvidence:true,hasActivityEvidence:true,due:status==NutritionReviewStatus.reviewDue),
            hasPlan:true,hasActivePlan:status!=NutritionReviewStatus.paused,detailed:detailed,
            onOpen:()=>opens++,onReview:()=>reviews++,onMeasurements:()=>measurements++)))));
    await tester.pumpWidget(screen(NutritionReviewStatus.reviewDue,detailed:false));
    await tester.tap(find.byKey(const ValueKey('nutrition_review_open')));
    expect(opens,1);
    await tester.pumpWidget(screen(NutritionReviewStatus.reviewDue));
    await tester.pumpAndSettle();
    expect(find.text('Conviene revisar tu plan'),findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.ensureVisible(find.text('Medidas'));
    await tester.tap(find.text('Medidas'));
    expect(measurements,1);
    await tester.ensureVisible(find.text('Consultar mi plan'));
    await tester.tap(find.text('Consultar mi plan'));
    expect(reviews,1);
    await tester.pumpWidget(screen(NutritionReviewStatus.paused));
    expect(find.text('Plan en pausa'),findsOneWidget);
    expect(find.text('Información disponible'),findsNothing);
    await tester.pumpWidget(screen(NutritionReviewStatus.unavailable));
    expect(find.byKey(const ValueKey('nutrition_review_status')),findsNothing);
    expect(tester.takeException(),isNull);
  });
}
