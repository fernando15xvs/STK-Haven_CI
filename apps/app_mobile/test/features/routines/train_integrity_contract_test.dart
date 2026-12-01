import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main(){
  test('routine and program mutations await storage and use shared global controls',(){
    final train=File('lib/features/routines/presentation/pages/routines_page.dart').readAsStringSync();
    final editor=File('lib/features/routines/presentation/pages/create_routine_page.dart').readAsStringSync();
    final programs=File('lib/features/programs/presentation/pages/training_programs_page.dart').readAsStringSync();
    final library=File('lib/features/exercises/presentation/pages/exercise_library_page.dart').readAsStringSync();
    final workout=File('lib/features/workout/presentation/active_workout_page_content.dart').readAsStringSync();
    expect(train,contains('await ref.read(routineListProvider.notifier).updateRoutineNotes'));
    expect(train,contains('await ref.read(routineListProvider.notifier).duplicateRoutine'));
    expect(train,isNot(contains('updateRoutine(routine.copyWith(notes:')));
    expect(editor,contains('AppReorderHandle('));
    expect(programs,contains('AppReorderableRow('));
    expect(programs,contains('_mutationBusy'));
    expect(library,contains('_selectionSheetOpen'));
    expect(workout,contains('e.instanceId==originalExercise'));
    expect(workout,contains('latest.id!=originalSession'));
  });
}
