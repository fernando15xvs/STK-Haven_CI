import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/workout/application/workout_launcher.dart';

class _ExistingWorkout extends ActiveWorkoutNotifier {
  int discardCalls = 0;

  @override
  ActiveWorkoutState build() => ActiveWorkoutState(
    session: WorkoutSession(
      id: 'existing-session',
      routineNameSnapshot: 'Sesión conservada',
      startedAt: DateTime(2026, 12, 16),
      finishedAt: DateTime(2026, 12, 16),
      durationSeconds: 0,
      exercises: const [],
    ),
  );

  @override
  Future<void> cancelWorkout() async {
    discardCalls++;
    state = const ActiveWorkoutState();
  }
}

void main() {
  testWidgets('free launch uses the same confirmation and preserves an existing draft', (tester) async {
    final container=ProviderContainer(overrides:[activeWorkoutProvider.overrideWith(_ExistingWorkout.new)]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container:container,child:MaterialApp(home:Scaffold(
      body:Consumer(builder:(context,ref,_)=>TextButton(onPressed:()=>WorkoutLauncher.launchFree(context,ref),
        child:const Text('Sesión libre')))))));
    await tester.tap(find.text('Sesión libre'));
    await tester.pumpAndSettle();
    expect(find.text('Entrenamiento en curso'),findsOneWidget);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(container.read(activeWorkoutProvider).session!.id,'existing-session');
    expect((container.read(activeWorkoutProvider.notifier) as _ExistingWorkout).discardCalls,0);
  });

  testWidgets('leaving a new launch preserves the current session', (tester) async {
    final routine = Routine(
      id: 'new-routine',
      name: 'Otra rutina',
      scheduledDays: const [],
      exercises: const [],
      createdAt: DateTime(2026, 12, 16),
    );
    final container = ProviderContainer(overrides: [
      activeWorkoutProvider.overrideWith(_ExistingWorkout.new),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(builder: (context, ref, _) => TextButton(
            onPressed: () => WorkoutLauncher.launch(context, ref, routine),
            child: const Text('Abrir rutina'),
          )),
        ),
      ),
    ));
    await tester.tap(find.text('Abrir rutina'));
    await tester.pumpAndSettle();
    expect(find.text('Entrenamiento en curso'), findsOneWidget);
    expect(find.text('Descartar e iniciar nuevo'), findsNothing);
    expect(find.text('Preparar otra sesión'), findsOneWidget);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    final notifier = container.read(activeWorkoutProvider.notifier) as _ExistingWorkout;
    expect(notifier.discardCalls, 0);
    expect(container.read(activeWorkoutProvider).session!.id, 'existing-session');
    await tester.tap(find.text('Abrir rutina'));
    await tester.pumpAndSettle();
    expect(find.text('Entrenamiento en curso'), findsOneWidget);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(notifier.discardCalls, 0);
  });
}
