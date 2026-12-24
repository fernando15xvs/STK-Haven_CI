import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/home/presentation/widgets/home_sleep_card.dart';

class _SleepStub extends SleepDiaryNotifier {
  _SleepStub(this.initial);
  final SleepDiary initial;
  int writes=0;
  @override
  SleepDiary build()=>initial;
  @override
  Object? get storageIdentity=>null;
  @override
  bool matchesStorage(Object? expected)=>expected==null;
  @override
  Future<void> saveNight(DateTime date,int minutes,{int? quality,Object? expectedStorage})async{
    writes++;state=state.withEntry(date,minutes);
  }
  @override
  Future<void> dismissSetup({Object? expectedStorage})async{state=state.resolveSetup();}
}
void main(){
  Future<_SleepStub> mount(WidgetTester tester,SleepDiary diary,{double width=390,double scale=1,DateTime? cardDate})async{
    tester.view.physicalSize=Size(width,780);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final stub=_SleepStub(diary);
    await tester.pumpWidget(ProviderScope(overrides:[sleepDiaryProvider.overrideWith(()=>stub)],
      child:MaterialApp(builder:(context,child)=>MediaQuery(data:MediaQuery.of(context).copyWith(textScaler:TextScaler.linear(scale)),child:child!),
        home:Scaffold(body:HomeSleepCard(now:cardDate??DateTime.now())))));
    await tester.tap(find.byKey(const ValueKey('home_sleep_card')));
    await tester.pumpAndSettle();
    return stub;
  }
  final save=find.byKey(const ValueKey('sleep_save'));
  final fixedDate=find.byKey(const ValueKey('sleep_fixed_date'));
  for(final (width,scale) in [(320.0,2.0),(390.0,1.0)]){
    testWidgets('quick sleep records only duration, summary and editing at $width / $scale',(tester)async{
      final stub=await mount(tester,SleepDiary.empty().withGoal(480),width:width,scale:scale);
      expect(fixedDate,findsOneWidget);
      expect(tester.widget(save),isA<FilledButton>());
      expect(find.byTooltip('Cerrar sueño'),findsNothing);
      expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).enableDrag,isFalse);
      expect(find.text('Cancelar'),findsOneWidget);
      expect(find.text('Gestionar sueño'),findsNothing);
      expect(find.text('Fecha de despertar'),findsNothing);
      expect(find.text('Calidad percibida'),findsNothing);
      expect(find.text('Configurar sueño'),findsNothing);
      final minus=find.byWidgetPredicate((w)=>w is IconButton&&w.tooltip=='Restar Horas');
      expect(minus,findsOneWidget);
      expect(tester.widget<IconButton>(minus).onPressed,isNull);
      final minusMinutes=find.byWidgetPredicate((w)=>w is IconButton&&w.tooltip=='Restar Minutos');
      expect(minusMinutes,findsOneWidget);
      expect(tester.widget<IconButton>(minusMinutes).onPressed,isNull);
      expect(stub.writes,0);
      final initialSave=tester.widget(save);
      expect(initialSave is TextButton?initialSave.onPressed:(initialSave as FilledButton).onPressed,isNull);
      final hours=find.byType(TextField).first;
      await tester.ensureVisible(hours);
      await tester.enterText(hours,'25');
      await tester.pumpAndSettle();
      expect(find.text('Introduce entre 0 y 24 h; minutos de 0 a 59.'),findsOneWidget);
      await tester.enterText(hours,'7');
      await tester.pumpAndSettle();
      final plus=find.byWidgetPredicate((w)=>w is IconButton&&w.tooltip=='Añadir Horas');
      expect(plus,findsOneWidget);
      expect(tester.widget<IconButton>(plus).onPressed,isNotNull);
      expect(tester.widget<IconButton>(minus).onPressed,isNotNull);
      await tester.ensureVisible(plus);
      await tester.tap(plus);
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sleep_saved_duration')),findsOneWidget);
      expect(find.text('Registro guardado'),findsOneWidget);
      expect(find.byType(TextField),findsNothing);
      expect(stub.writes,1);
      expect(tester.widget<Text>(find.byKey(const ValueKey('sleep_saved_duration'))).data,'8 h');
      await tester.ensureVisible(find.text('Editar'));
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      final saveWidget=tester.widget(save);
      expect(saveWidget is TextButton?saveWidget.onPressed:(saveWidget as FilledButton).onPressed,isNull);
      await tester.ensureVisible(find.text('Cancelar'));
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('sleep_saved_duration')),findsOneWidget);
      expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).enableDrag,isTrue);
      expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle,isTrue);
      await tester.tapAt(const Offset(10,10));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home_sleep_duration')),findsOneWidget);
      expect(find.byKey(const ValueKey('sleep_saved_duration')),findsNothing);
      expect(stub.writes,1);
      expect(tester.takeException(),isNull);
    });
  }
  testWidgets('initial suggestion can be dismissed and does not return after reopening',(tester)async{
    await mount(tester,SleepDiary.empty());
    expect(find.text('Configurar sueño'),findsOneWidget);
    await tester.ensureVisible(find.text('Ahora no'));
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(find.text('Configurar sueño'),findsNothing);
    await tester.ensureVisible(find.text('Cancelar'));await tester.tap(find.text('Cancelar'));await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home_sleep_card')));await tester.pumpAndSettle();
    expect(find.text('Configurar sueño'),findsNothing);
    expect(tester.takeException(),isNull);
  });
  testWidgets('quick open ignores stale Home date and preserves measured zero',(tester)async{
    final now=DateTime.now();
    final prior=DateTime(now.year,now.month,now.day-1);
    await mount(tester,SleepDiary.empty().withEntry(now,0).withGoal(480),cardDate:prior);
    expect(find.textContaining('Hoy ·'),findsOneWidget);
    expect(find.byKey(const ValueKey('sleep_saved_duration')),findsOneWidget);
    expect(find.text('0 min'),findsOneWidget);
    expect(find.byType(TextField),findsNothing);
    expect(tester.takeException(),isNull);
  });
}

