import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/components/app_history_picker.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';

void main(){
  testWidgets('history picker uses one scroll view and searches abbreviated dates',(tester)async{
    tester.view.devicePixelRatio=1;
    tester.view.physicalSize=const Size(320,600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    String? result;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(child:const Text('Abrir'),onPressed:()async{
        result=await AppHistoryPicker.show<int>(context,picker:AppHistoryPicker<int>(
          title:'Seleccionar sesión',items:List.generate(40,(i)=>i),
          selectedId:'0',idOf:(i)=>'$i',dateOf:(i)=>DateTime(2026,12,23-i),
          titleOf:(i)=>'Rutina $i',subtitleOf:(_)=>'Registro',
          searchOf:(i)=>'Rutina $i'));
      })))));
    await tester.tap(find.text('Abrir'));await tester.pumpAndSettle();
    expect(find.byType(AppSheetDragHandle),findsOneWidget);
    expect(find.byIcon(Icons.close),findsNothing);
    expect(find.byType(CustomScrollView),findsOneWidget);
    expect(find.byType(ListView),findsNothing);
    await tester.enterText(find.byType(TextField),'23 dic');
    await tester.pumpAndSettle();
    tester.view.viewInsets=const FakeViewPadding(bottom:180);
    await tester.pumpAndSettle();
    expect(tester.takeException(),isNull);
    tester.view.viewInsets=const FakeViewPadding();
    await tester.pumpAndSettle();
    final match=find.byKey(const ValueKey('history_pick_0'));
    await tester.ensureVisible(match);
    await tester.tap(match);
    await tester.pumpAndSettle();
    expect(result,'0');
  });
}
