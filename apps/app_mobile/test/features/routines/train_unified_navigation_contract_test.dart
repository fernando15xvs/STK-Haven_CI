import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Entrenar uniquely owns next session; Inicio only links to it', () {
    final routines = File(
      'lib/features/routines/presentation/pages/routines_page.dart',
    ).readAsStringSync();
    final hero = File(
      'lib/features/routines/presentation/widgets/next_training_session_hero.dart',
    ).readAsStringSync();
    final dashboard = File(
      'lib/features/home/presentation/pages/dashboard_page.dart',
    ).readAsStringSync();
    final shell = File(
      'lib/features/home/presentation/pages/home_screen.dart',
    ).readAsStringSync();
    expect(routines, contains('NextTrainingSessionHero('));
    expect(routines, contains('nextProgramSessionProvider'));
    expect(routines, contains("'Mis rutinas'"));
    expect(routines, contains("'Rutinas del programa'"));
    expect(routines, contains('ProgramCatalog.visibleRoutines'));
    expect(routines, isNot(contains("Text('Entrenar'")));
    expect(routines, contains('Tu entrenamiento empieza aquí'));
    expect(routines, contains("title: 'Planificación'"));
    expect(routines, contains("title: 'Retos'"));
    expect(RegExp(r'OrganizerSummaryCard\(').allMatches(routines).length, 2);
    expect(routines, contains("ValueKey('train_open_reviews')"));
    expect(routines, isNot(contains("ValueKey('train_open_cardio')")));
    expect(routines, isNot(contains("ValueKey('train_open_activity_history')")));
    expect(routines, contains('CardioRecordEditor.show(context, session:'));
    expect(routines, contains('WorkoutLauncher.launchFree(context, ref)'));
    expect(routines, isNot(contains('ProgramPlanInsights.calculate')));
    expect(routines, contains("ValueKey('train_open_planning')"));
    expect(routines, contains("ValueKey('train_open_gyms')"));
    expect(routines, contains("label: 'Gimnasios'"));
    expect(routines, contains("label: 'Programas'"));
    expect(routines, contains("label: 'Biblioteca de ejercicios'"));
    expect(routines, contains('const TrainingProgramsPage()'));
    final programs = File('lib/features/programs/presentation/pages/training_programs_page.dart').readAsStringSync();
    expect(programs, contains("tooltip:'Plantillas'"));
    expect(programs, contains('const RoutineTemplatesPage()'));
    expect(routines, isNot(contains("title: 'Plantillas de rutinas'")));
    expect(routines, isNot(contains("title: 'Plantillas de programas'")));
    expect(routines, contains('QuickTrainingPlanSheet.show(context,ref)'));
    expect(routines, contains('WorkoutLauncher.launch(context, ref, routine)'));
    expect(hero, contains('SESIÓN DE HOY'));
    expect(hero, contains('activeWorkoutProvider'));
    expect(hero, contains('activeWorkoutProvider.select((state) => state.session)'));
    expect(hero, contains('activeWorkoutLastActivityProvider'));
    expect(hero, contains('nextProgramSessionProvider'));
    expect(hero, contains('WorkoutLauncher.launch(context, ref, routine)'));
    expect(hero, contains('const ActiveWorkoutPage()'));
    final scheduleLabel = File(
      'lib/features/routines/application/next_training_session_label.dart',
    ).readAsStringSync();
    expect(hero, contains('TrainingDayDecision.resolve('));
    expect(scheduleLabel, contains('Rotación flexible · sin día obligatorio'));
    final homeShortcut = File(
      'lib/features/home/presentation/widgets/home_training_shortcut.dart',
    ).readAsStringSync();
    expect(dashboard, contains('HomeTrainingShortcut('));
    expect(homeShortcut, contains('home_continue_workout'));
    expect(dashboard, isNot(contains('home_open_train')));
    expect(dashboard, isNot(contains('_TodayRoutineCard')));
    expect(dashboard, isNot(contains('SIGUIENTE SESIÓN')));
    expect(shell, isNot(contains('void _openTrain()')));
    expect(shell, isNot(contains("label: 'Programas'")));
    expect(shell, contains("label: 'Entrenar'"));
  });

  test('full catalog with no duplicate Start action for the routine featured in the hero', () {
    final source = File(
      'lib/features/routines/presentation/pages/routines_page.dart',
    ).readAsStringSync();
    expect(source, contains('final featuredRoutineId = day.featuredRoutineId'));
    expect(source, contains('final eligibleRoutines = visibleRoutines;'));
    expect(source, contains('routine.id != featuredRoutineId'));
    expect(source, contains('eligibleRoutines.length'));
    expect(source, contains('eligibleRoutines[index - 1]'));
    expect(source, contains('ListView.builder'));
    expect(source, isNot(contains('eligibleRoutines.take(3)')));
    expect(source, isNot(contains('_showAllRoutines')));
    expect(source, isNot(contains("ValueKey('train_show_all_routines')")));
    expect(source, isNot(contains('includeAdapt')));
    expect(source, isNot(contains("'Adaptar planificación'")));
    expect(source, contains('allowStart: !workoutActive && routine.id != featuredRoutineId'));
    expect(source, contains('if (allowStart)'));
    expect(source, isNot(contains("Text('Plantillas', style: AppTypography.headlineMedium)")));
  });

  test('quick creator delegates to shared editor without a second form', () {
    final quick = File('lib/features/routines/presentation/widgets/quick_training_plan_sheet.dart').readAsStringSync();
    final editor = File('lib/features/programs/presentation/pages/training_programs_page.dart').readAsStringSync();
    expect(quick, contains('TrainingProgramsPage.createPlan('));
    expect(quick, isNot(contains('CheckboxListTile')));
    expect(quick, isNot(contains('.create(')));
    expect(editor, contains('program_editor_step_'));
    expect(editor, contains('confirmedActiveId: current?.id'));
    expect(editor, contains('Crear sin activar'));
  });
}
