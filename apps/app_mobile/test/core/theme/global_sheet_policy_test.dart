import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';

void main() {
  test('all mobile bottom sheets use shared route policy', () {
    for(final file in Directory('lib').listSync(recursive:true).whereType<File>()) {
      if(!file.path.endsWith('.dart')||file.path.endsWith('bottom_action_sheet.dart'))continue;
      final source=file.readAsStringSync();
      expect(RegExp(r'\bshowModalBottomSheet\s*(?:<[^\n(]+>)?\s*\(').hasMatch(source),isFalse,reason:file.path);
    }
  });
  testWidgets('shared sheet reserves the bottom system inset once', (tester) async {
    tester.view.padding=const FakeViewPadding(bottom:34);
    tester.view.viewPadding=const FakeViewPadding(bottom:34);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:()=>BottomActionSheet.open<void>(context:context,builder:(_)=>
        AppSheetFrame(title:'Prueba',onClose:()=>Navigator.of(context).pop(),
          content:const SizedBox(height:60),footer:const SizedBox(key:ValueKey('footer'),height:40))),
        child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));await tester.pumpAndSettle();
    final footer=tester.getBottomLeft(find.byKey(const ValueKey('footer'))).dy;
    final screen=tester.view.physicalSize.height/tester.view.devicePixelRatio;
    final gap=screen-footer;
    expect(gap,greaterThanOrEqualTo(34));
    expect(gap,lessThan(68));
    expect(tester.takeException(),isNull);
  });
  testWidgets('outside and downward gestures do not close; X closes', (tester) async {
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:()=>BottomActionSheet.open<void>(context:context,showClose:true,
        builder:(_)=>const SizedBox(height:120,child:Center(child:Text('Contenido de prueba')))),
        child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    final sheet=tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.enableDrag,isFalse);
    expect(sheet.showDragHandle,isFalse);
    await tester.tapAt(const Offset(12,12));
    await tester.pumpAndSettle();
    expect(find.text('Contenido de prueba'),findsOneWidget);
    await tester.drag(find.text('Contenido de prueba'),const Offset(0,240));
    await tester.pumpAndSettle();
    expect(find.text('Contenido de prueba'),findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('Contenido de prueba'),findsNothing);
  });
}
