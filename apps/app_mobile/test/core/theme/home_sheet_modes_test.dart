import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/app_summary_controls.dart';

void main() {
  for (final readOnly in [false,true]) {
    testWidgets('sheet mode readOnly=$readOnly has correct exit controls',(tester) async {
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
        TextButton(onPressed:()=>BottomActionSheet.open<void>(context:context,readOnly:readOnly,
          builder:(ctx)=>PopScope(canPop:readOnly,child:AppSheetFrame(
            title: 'Registro', onClose:null, showCloseButton:false,
            content:const SizedBox(height:120,child:Text('Contenido')),
            footer:readOnly?AppSummaryActions(onEdit:(){},onHistory:(){}):
              TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
          ))),child:const Text('Abrir'))))));
      await tester.tap(find.text('Abrir'));await tester.pumpAndSettle();
      final sheet=tester.widget<BottomSheet>(find.byType(BottomSheet));
      expect(sheet.enableDrag,readOnly);
      expect(sheet.showDragHandle,readOnly);
      expect(find.byIcon(Icons.close),findsNothing);
      await tester.tapAt(const Offset(10,10));await tester.pumpAndSettle();
      expect(find.text('Contenido'),readOnly?findsNothing:findsOneWidget);
      if (readOnly) {
        await tester.tap(find.text('Abrir'));await tester.pumpAndSettle();
        await tester.drag(find.text('Registro'),const Offset(0,400));await tester.pumpAndSettle();
        expect(find.text('Contenido'),findsNothing);
      } else {
        await tester.binding.handlePopRoute();await tester.pumpAndSettle();
        expect(find.text('Contenido'),findsOneWidget);
        await tester.drag(find.text('Registro'),const Offset(0,400));await tester.pumpAndSettle();
        expect(find.text('Contenido'),findsOneWidget);
        await tester.tap(find.text('Cancelar'));await tester.pumpAndSettle();
        expect(find.text('Contenido'),findsNothing);
      }
      expect(tester.takeException(),isNull);
    });
  }
}
