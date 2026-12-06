import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:gym_tracker/features/programs/presentation/pages/training_programs_page.dart';
import 'package:gym_tracker/features/routines/presentation/pages/routine_overview_page.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Programs extends TrainingProgramListNotifier {
  @override
  List<TrainingProgram> build() {
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day)
        .subtract(Duration(days: now.weekday - DateTime.monday));
    return [
      TrainingProgram(
        id: 'p', name: 'Programa semanal',
        routineIds: const ['r'],
        createdAt: monday,
        startedAt: monday,
        scheduleMode: ProgramScheduleMode.continuous,
        targetSessionsPerWeek: 1,
        trainingWeekdays: const {DateTime.monday},
        isActive: false,
      ),
    ];
  }

  @override
  Future<TrainingProgram?> reconcileActive() async => null;
}

class _Routines extends RoutineListNotifier {
  @override
  List<Routine> build() => [
    Routine(
      id: 'r', name: 'Upper A',
      scheduledDays: const [DateTime.monday],
      createdAt: DateTime(2026, 9, 1),
      exercises: const [
        RoutineExercise(
          exerciseId: 'bench', order: 0, targetSets: 3,
          targetRepsMin: 8, targetRepsMax: 12, restSeconds: 90,
        ),
      ],
    ),
  ];
}

class _Exercises extends ExerciseListNotifier {
  @override
  List<Exercise> build() => [
    Exercise(id: 'bench', name: 'Press banca', muscleGroup: 'Pecho'),
  ];
}

class _History extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build() => [];
}

class _Profile extends UserExperienceProfileNotifier {
  @override
  Future<UserExperienceProfile> build() async => UserExperienceProfile();
}

void main() {
  testWidgets('320 px program manager keeps scheduling readable without duplicated history',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        trainingProgramListProvider.overrideWith(_Programs.new),
        routineListProvider.overrideWith(_Routines.new),
        exerciseListProvider.overrideWith(_Exercises.new),
        workoutHistoryProvider.overrideWith(_History.new),
        userExperienceProfileProvider.overrideWith(_Profile.new),
      ],
      child: const MaterialApp(home: TrainingProgramsPage()),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byKey(const ValueKey('create_training_plan')), findsOneWidget);
    final scrollable = find.descendant(of: find.byType(TrainingProgramsPage),
      matching: find.byWidgetPredicate((widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down));
    expect(scrollable, findsOneWidget);
    await tester.scrollUntilVisible(find.text('Rotación del programa'), 140, scrollable: scrollable);
    await tester.ensureVisible(find.text('Rotación del programa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rotación del programa'));
    await tester.pumpAndSettle();
    expect(find.text('Upper A'), findsOneWidget);
    expect(find.text('Plan de esta semana'), findsNothing);
    // The complete calendar is only in Planificación; management owns rotation.
    expect(find.text('Volumen de esta semana'), findsNothing);
    expect(find.text('Frecuencia muscular de esta semana'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Upper A'));
    await tester.pumpAndSettle();
    expect(find.text('Upper A').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Upper A'));
    await tester.pumpAndSettle();
    expect(find.byType(RoutineOverviewPage), findsOneWidget);
    expect(find.text('Press banca'), findsOneWidget);
    expect(find.text('3 series · 8–12 repeticiones'), findsOneWidget);
    expect(find.text('Editar programa'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(TrainingProgramsPage), findsOneWidget);
  });

  testWidgets('template-only navigation hides regular plans and creator',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        trainingProgramListProvider.overrideWith(_Programs.new),
        routineListProvider.overrideWith(_Routines.new),
        exerciseListProvider.overrideWith(_Exercises.new),
        workoutHistoryProvider.overrideWith(_History.new),
        userExperienceProfileProvider.overrideWith(_Profile.new),
      ],
      child: const MaterialApp(
        home: TrainingProgramsPage(templatesOnly: true),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Plantillas de programas'), findsOneWidget);
    expect(find.textContaining('Aún no tienes plantillas de programas'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('create_training_plan')), findsNothing);
    expect(tester.takeException(), isNull);
  });

}
