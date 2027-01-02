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
  // Flutter test views report physical pixels; the layout is in logical dp.
  // Measure the delta from a zero-inset baseline so design-token padding is
  // not mistaken for system padding. Detect both missing and doubled insets.
  for (final dpr in [1.0, 3.0]) {
    testWidgets('shared sheet reserves bottom and keyboard insets once at DPR $dpr', (tester) async {
      tester.view.devicePixelRatio=dpr;
      tester.view.physicalSize=Size(390*dpr,844*dpr);
      tester.view.padding=const FakeViewPadding();
      tester.view.viewPadding=const FakeViewPadding();
      tester.view.viewInsets=const FakeViewPadding();
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
        TextButton(onPressed:()=>BottomActionSheet.open<void>(context:context,builder:(ctx)=>
          AppSheetFrame(title:'Prueba',onClose:()=>Navigator.of(ctx).pop(),
            content:const SizedBox(height:60),footer:const SizedBox(key:ValueKey('footer'),height:40))),
          child:const Text('Abrir'))))));
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      double gap()=>tester.view.physicalSize.height/dpr-
          tester.getBottomLeft(find.byKey(const ValueKey('footer'))).dy;
      final baseline=gap();
      expect(baseline,greaterThanOrEqualTo(0));
      for (final inset in [24.0,34.0,48.0]) {
        tester.view.padding=FakeViewPadding(bottom:inset*dpr);
        tester.view.viewPadding=FakeViewPadding(bottom:inset*dpr);
        await tester.pumpAndSettle();
        expect(gap()-baseline,closeTo(inset,0.01),reason:'system inset $inset dp');
      }
      // With IME visible Flutter reports zero bottom padding while viewPadding
      // retains the underlying system navigation area.
      tester.view.padding=const FakeViewPadding();
      tester.view.viewPadding=FakeViewPadding(bottom:34*dpr);
      tester.view.viewInsets=FakeViewPadding(bottom:280*dpr);
      await tester.pumpAndSettle();
      expect(gap()-baseline,closeTo(280,0.01),reason:'keyboard inset without extra system padding');
      tester.view.viewInsets=const FakeViewPadding();
      tester.view.padding=FakeViewPadding(bottom:34*dpr);
      await tester.pumpAndSettle();
      expect(gap()-baseline,closeTo(34,0.01),reason:'system inset restored after IME');
      expect(tester.takeException(),isNull);
    });
  }
  testWidgets('editable sheet scroll is protected; the handle closes', (tester) async {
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
    expect(find.byIcon(Icons.close),findsNothing);
    await tester.drag(find.byType(AppSheetDragHandle),const Offset(0,100));
    await tester.pumpAndSettle();
    expect(find.text('Contenido de prueba'),findsNothing);
  });
  testWidgets('handle drag respects discard confirmation and can be cancelled',(tester) async {
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:()=>BottomActionSheet.open<void>(context:context,confirmDiscard:true,
        builder:(_)=>const SizedBox(height:120,child:Text('Editor'))),child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));await tester.pumpAndSettle();
    expect(find.byIcon(Icons.close),findsNothing);
    await tester.drag(find.byType(AppSheetDragHandle),const Offset(0,100));await tester.pumpAndSettle();
    expect(find.text('¿Descartar cambios?'),findsOneWidget);
    await tester.tap(find.text('Seguir editando'));await tester.pumpAndSettle();
    expect(find.text('Editor'),findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar'));await tester.pumpAndSettle();
    await tester.tap(find.text('Descartar'));await tester.pumpAndSettle();
    expect(find.text('Editor'),findsNothing);
  });
  testWidgets('editable handle cannot bypass a pending save guard', (tester) async {
    var saving = true;
    late StateSetter refresh;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:()=>BottomActionSheet.open<void>(context:context,
        builder:(_)=>StatefulBuilder(builder:(context,setState){
          refresh = setState;
          return PopScope(canPop:!saving,child:AppSheetFrame(
            title:'Editor',onClose:()=>Navigator.pop(context),
            content:const Text('Datos del registro')));
        })), child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.byType(AppSheetDragHandle),findsOneWidget);
    expect(find.byIcon(Icons.close),findsNothing);
    await tester.drag(find.byType(AppSheetDragHandle),const Offset(0,100));
    await tester.pumpAndSettle();
    expect(find.text('Datos del registro'),findsOneWidget);
    refresh(()=>saving=false);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AppSheetDragHandle));
    await tester.pumpAndSettle();
    expect(find.text('Datos del registro'),findsNothing);
    expect(tester.takeException(),isNull);
  });

  testWidgets('read-only frame has native handle and no duplicate close', (tester) async {
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:()=>BottomActionSheet.open<void>(context:context,readOnly:true,
        builder:(ctx)=>AppSheetFrame(title:'Historial',onClose:()=>Navigator.pop(ctx),
          content:const Text('Registro anterior'))), child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle,isTrue);
    expect(find.byType(AppSheetDragHandle),findsNothing);
    expect(find.byIcon(Icons.close),findsNothing);
    await tester.tapAt(const Offset(10,10));
    await tester.pumpAndSettle();
    expect(find.text('Registro anterior'),findsNothing);
    expect(tester.takeException(),isNull);
  });
}
