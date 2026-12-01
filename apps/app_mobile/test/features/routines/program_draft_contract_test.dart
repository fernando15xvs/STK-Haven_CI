import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main(){
  test('program draft reuses routine editor and persists only selected new routines',(){
    final editor=File('lib/features/programs/presentation/pages/training_programs_page.dart').readAsStringSync();
    final routine=File('lib/features/routines/presentation/pages/create_routine_page.dart').readAsStringSync();
    expect(editor,contains('CreateRoutinePage(draftOnly:true)'));
    expect(editor,contains('staged.values.where((r)=>routineIds.contains(r.id))'));
    expect(editor,contains('Guardar sin activar'));
    expect(editor,contains('requestClose()'));
    final draft=routine.indexOf('if (widget.draftOnly)');
    final persist=routine.indexOf('await notifier.addRoutine(routine)');
    expect(draft,greaterThan(0));
    expect(persist,greaterThan(draft));
    expect(routine.substring(draft,persist),contains('Navigator.pop(context, routine)'));
  });
}
