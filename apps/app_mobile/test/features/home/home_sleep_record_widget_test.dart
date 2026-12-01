import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/home/presentation/widgets/home_sleep_card.dart';

class _SleepStub extends SleepDiaryNotifier {
  @override
  SleepDiary build()=>SleepDiary.empty().withGoal(480);
  @override
  Object? get storageIdentity=>null;
  @override
  Future<void> saveNight(DateTime date,int minutes,{int? quality,Object? expectedStorage})async{
    state=state.withEntry(date,minutes);
  }
}
void main(){
  testWidgets('quick sleep starts empty, records duration only, and closes safely at large text',(tester)async{
    tester.view.physicalSize=const Size(320,780);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now=DateTime.now();
    await tester.pumpWidget(ProviderScope(overrides:[sleepDiaryProvider.overrideWith(_SleepStub.new)],
      child:MaterialApp(home:MediaQuery(data:const MediaQueryData(textScaler:TextScaler.linear(2)),
        child:Scaffold(body:HomeSleepCard(now:now))))));
    await tester.tap(find.text('Descanso nocturno'));
    await tester.pumpAndSettle();
    expect(find.text('Sin duración'),findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton,'Guardar registro')).onPressed,isNull);
    expect(find.text('Calidad percibida'),findsNothing);
    final hours = find.byType(TextField).first;
    await tester.ensureVisible(hours);
    await tester.enterText(hours,'7');
    await tester.pumpAndSettle();
    expect(find.text('7 h 0 min'),findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Añadir Horas'));
    await tester.tap(find.byTooltip('Añadir Horas'));
    await tester.pumpAndSettle();
    expect(find.text('8 h 0 min'),findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton,'Guardar registro'));
    await tester.pumpAndSettle();
    expect(find.textContaining('8 h 0 min · Meta'),findsOneWidget);
    expect(find.text('Sueño y descanso'),findsNothing);
    expect(tester.takeException(),isNull);
  });
}
