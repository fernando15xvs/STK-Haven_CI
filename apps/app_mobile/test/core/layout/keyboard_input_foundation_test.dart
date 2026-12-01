import 'package:gym_tracker/core/theme/components/numeric_duration_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/layout/keyboard_field_navigation.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/theme/components/app_search_field.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';

void main(){
  testWidgets('integer dialog keeps invalid input open and accepts explicit zero only when allowed', (tester) async {
    int? result;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
      onPressed: () async { result = await NumericDurationDialog.show(context, title: 'Duración', label: 'Minutos', helper: '0 a 1440', maxSeconds: 1440, minValue: 0, unitLabel: 'minutos', actionLabel: 'Registrar'); },
      child: const Text('Abrir'),
    )))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    expect(find.text('Introduce entre 0 y 1440 minutos'), findsOneWidget);
    expect(result, isNull);
    await tester.enterText(find.byType(TextFormField), '1441');
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    expect(find.byType(NumericDurationDialog), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '0');
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    expect(find.byType(NumericDurationDialog), findsNothing);
    expect(result, 0);
  });
  test('numeric formatter rejects invalid paste rather than silently stripping it',(){
    const formatter=NumericDraftFormatter();
    const old=TextEditingValue(text:'45',selection:TextSelection.collapsed(offset:2));
    const invalid=TextEditingValue(text:'45kg');
    const draft=TextEditingValue(text:'45,',selection:TextSelection.collapsed(offset:3));
    expect(formatter.formatEditUpdate(old,invalid),old);
    expect(formatter.formatEditUpdate(old,draft),draft);
    expect(formatter.formatEditUpdate(old,TextEditingValue.empty),TextEditingValue.empty);
    const integer=NumericDraftFormatter(integer:true);
    expect(integer.formatEditUpdate(old,draft),old);
  });
  testWidgets('shared search retains query and clears with the same callback',(tester)async{
    final controller=TextEditingController();
    addTearDown(controller.dispose);
    var query='';
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:AppSearchField(
      controller:controller,hint:'Buscar',onChanged:(v)=>query=v))));
    await tester.enterText(find.byType(TextField),'Press');
    await tester.pump();
    expect(query,'Press');
    await tester.tap(find.byTooltip('Borrar búsqueda'));
    await tester.pump();
    expect(query,'');
    expect(controller.text,isEmpty);
    expect(find.byTooltip('Borrar búsqueda'),findsNothing);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('iOS accessory skips unavailable fields; Listo only dismisses focus',(tester)async{
    final first=FocusNode(),locked=FocusNode(canRequestFocus:false),last=FocusNode();
    final fields=[first,locked,last];
    addTearDown((){for(final node in fields)node.dispose();});
    await tester.pumpWidget(MaterialApp(theme:ThemeData(platform:TargetPlatform.iOS),
      home:Scaffold(body:Column(children:[
        TextField(focusNode:first),
        TextField(focusNode:locked,enabled:false),
        TextField(focusNode:last),
        KeyboardFieldNavigation(fields:fields,keyboardVisible:true),
      ]))));
    first.requestFocus();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Campo siguiente'));
    await tester.pumpAndSettle();
    expect(last.hasFocus,isTrue);
    await tester.tap(find.byTooltip('Campo anterior'));
    await tester.pumpAndSettle();
    expect(first.hasFocus,isTrue);
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(first.hasFocus,isFalse);
    expect(find.text('Listo'),findsNothing);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('single dock follows focused group rather than unrelated controls',(tester)async{
    final a=FocusNode(),b=FocusNode(),c=FocusNode();
    addTearDown((){a.dispose();b.dispose();c.dispose();});
    await tester.pumpWidget(MaterialApp(theme:ThemeData(platform:TargetPlatform.iOS),
      home:Scaffold(body:Column(children:[
        KeyboardFieldGroup(fields:[a,b],child:Column(children:[
          TextField(focusNode:a),TextField(focusNode:b),
        ])),
        KeyboardFieldGroup(fields:[c],child:TextField(focusNode:c)),
        const KeyboardFieldNavigation(useActiveGroup:true,keyboardVisible:true),
      ]))));
    a.requestFocus();
    await tester.pumpAndSettle();
    expect(find.text('Listo'),findsOneWidget);
    await tester.tap(find.byTooltip('Campo siguiente'));
    await tester.pumpAndSettle();
    expect(b.hasFocus,isTrue);
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_right)).onPressed,isNull);
    c.requestFocus();
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.chevron_left)).onPressed,isNull);
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(c.hasFocus,isFalse);
    expect(find.text('Listo'),findsNothing);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('sheet keeps safe inset once and long content reachable with IME',(tester)async{
    tester.view.devicePixelRatio=1;
    tester.view.physicalSize=const Size(320,640);
    tester.view.viewInsets=const FakeViewPadding(bottom:300);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    const last=ValueKey('last_sheet_action');
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:()=>BottomActionSheet.show<void>(context:context,title:'Editor',children:[
        for(var i=0;i<12;i++)SizedBox(height:48,child:Text('Campo $i')),
        TextButton(key:last,onPressed:()=>Navigator.of(context).pop(),child:const Text('Cerrar')),
      ]),child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(last));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(last)).bottom,lessThanOrEqualTo(340));
    expect(tester.takeException(),isNull);
  });
  testWidgets('sheet padding differs from Scaffold padding exactly once',(tester)async{
    late double modal;
    late EdgeInsets body;
    await tester.pumpWidget(MaterialApp(home:MediaQuery(data:const MediaQueryData(
      viewInsets:EdgeInsets.only(bottom:300),viewPadding:EdgeInsets.only(bottom:34)),
      child:Builder(builder:(context){
        modal=MobileKeyboard.sheetBottom(context);
        body=SecondaryScreenInsets.scrollPadding(context,const EdgeInsets.all(12));
        return const SizedBox();
      }))));
    expect(modal,300);
    expect(body.bottom,12);
  });

  testWidgets('global iOS dock works for ordinary forms and suppresses local duplicate', (tester) async {
    final semantics=tester.ensureSemantics();
    // Flutter checks semantics handles before package:test tearDown runs.
    try {
      final first=FocusNode(), last=FocusNode();
      final ctrl=TextEditingController(text:'120');
      addTearDown(first.dispose);
      addTearDown(last.dispose);
      addTearDown(ctrl.dispose);
      tester.view.devicePixelRatio=1;
      tester.view.physicalSize=const Size(390,844);
      tester.view.viewInsets=const FakeViewPadding(bottom:300);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(MaterialApp(theme:ThemeData(platform:TargetPlatform.iOS),
        builder:(context,child)=>GlobalKeyboardDock(child:child!),
        home:Scaffold(body:Column(children:[
          TextField(controller:ctrl,focusNode:first),
          TextField(focusNode:last),
          KeyboardFieldNavigation(fields:[first,last],keyboardVisible:true),
        ]))));
      first.requestFocus();
      await tester.pumpAndSettle();
      ctrl.selection=const TextSelection.collapsed(offset:2);
      expect(find.text('Listo'),findsOneWidget);
      expect(tester.getRect(find.text('Listo')).bottom,lessThanOrEqualTo(544));
      expect(ctrl.selection.isCollapsed,isTrue);
      expect(tester.takeException(),isNull);
      expect(find.bySemanticsLabel('Campo siguiente'),findsOneWidget);
      final next=find.byKey(const ValueKey('keyboard_next'));
      final previous=find.byKey(const ValueKey('keyboard_previous'));
      expect(tester.widget<IconButton>(previous).onPressed,isNull);
      expect(tester.widget<IconButton>(next).onPressed,isNotNull);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(last.hasFocus,isTrue);
      expect(tester.widget<IconButton>(next).onPressed,isNull);
      await tester.tap(previous);
      await tester.pumpAndSettle();
      expect(first.hasFocus,isTrue);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(last.hasFocus,isTrue);
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      expect(last.hasFocus,isFalse);
      expect(find.text('Listo'),findsNothing);
      expect(tester.takeException(),isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('shared modal has one explicit close, protected draft and fixed action',(tester)async{
    var closeAllowed=false;
    var closeRequests=0;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:()=>BottomActionSheet.show<void>(context:context,title:'Editar',
        confirmClose:()async{closeRequests++;return closeAllowed;},
        children:[for(var i=0;i<18;i++)SizedBox(height:48,child:Text('Dato $i'))],
        footer:FilledButton(onPressed:()=>Navigator.of(context).pop(),child:const Text('Guardar')),
      ),child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Cerrar'),findsOneWidget);
    expect(find.text('Cancelar'),findsNothing);
    expect(find.text('Guardar'),findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(closeRequests,1);
    expect(find.text('Editar'),findsOneWidget);
    await tester.drag(find.byType(SingleChildScrollView).last,const Offset(0,-400));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Cerrar'),findsOneWidget);
    expect(find.text('Guardar'),findsOneWidget);
    closeAllowed=true;
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(closeRequests,2);
    expect(find.text('Editar'),findsNothing);
    expect(tester.takeException(),isNull);
  });
}
