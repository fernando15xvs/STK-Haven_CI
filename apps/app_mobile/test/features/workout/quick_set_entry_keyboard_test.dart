import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/quick_set_entry_dialog.dart';

final _initial=WorkoutExercise(instanceId:'one',exerciseId:'push',exerciseNameSnapshot:'Flexiones',
  muscleGroupSnapshot:'Pecho',sets:const [WorkoutSet(weight:0,reps:8,rir:1,completed:false)]);
WorkoutSession _session(WorkoutExercise exercise)=>WorkoutSession(
  id:'workout',routineNameSnapshot:'Prueba',startedAt:DateTime(2026,11,29),
  finishedAt:DateTime(2026,11,29),exercises:[exercise],durationSeconds:0);

class _Workout extends ActiveWorkoutNotifier {
  int writes=0;
  @override ActiveWorkoutState build()=>ActiveWorkoutState(session:_session(_initial));
  @override void updateSet(int exerciseIndex,int setIndex,WorkoutSet updatedSet){
    writes++;
    state=ActiveWorkoutState(session:_session(WorkoutExercise(instanceId:'one',exerciseId:'push',
      exerciseNameSnapshot:'Flexiones',muscleGroupSnapshot:'Pecho',sets:[updatedSet])));
  }
}

void main(){
  testWidgets('quick entry rejects zero reps, accepts zero kg, and does not mutate on Done',(tester)async{
    tester.view.physicalSize=const Size(390,850);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final notifier=_Workout();
    await tester.pumpWidget(ProviderScope(overrides:[activeWorkoutProvider.overrideWith(()=>notifier)],
      child:MaterialApp(home:Scaffold(body:Consumer(builder:(context,ref,_){
        final exercise=ref.watch(activeWorkoutProvider).session!.exercises.single;
        return TextButton(onPressed:()=>QuickSetEntryDialog.show(context,ref,
          exerciseIndex:0,exercise:exercise,settings:const SettingsState()),child:const Text('Abrir'));
      })))));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    final weight=find.widgetWithText(TextField,'Peso (kg)');
    final reps=find.widgetWithText(TextField,'Repeticiones');
    await tester.enterText(weight,'0');
    await tester.enterText(reps,'0');
    await tester.tap(find.text('Completar serie'));
    await tester.pumpAndSettle();
    expect(notifier.writes,0);
    expect(find.text('Revisa peso, repeticiones y RIR. Peso 0 válido.'),findsOneWidget);
    await tester.enterText(reps,'12');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(notifier.writes,0);
    await tester.tap(find.text('Completar serie'));
    await tester.pumpAndSettle();
    expect(notifier.writes,1);
    final container=ProviderScope.containerOf(tester.element(find.text('Abrir')));
    final set=container.read(activeWorkoutProvider).session!.exercises.single.sets.single;
    expect(set.completed,isTrue);
    expect(set.weight,0);
    expect(set.reps,12);
    expect(tester.takeException(),isNull);
  });
}
