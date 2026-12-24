import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main(){
  test('adaptation exposes explicit and reversible actions',(){
    final sheet=File('lib/features/programs/presentation/widgets/adaptive_planning_sheet.dart').readAsStringSync();
    for(final label in ['No puedo entrenar hoy','Tengo menos días disponibles','Adelantar sesión','Intercambiar sesiones',
      'Lesión o molestia física','Reparar orden de rotación','Si no entreno más esta semana','Planificación cerrada']){
      expect(sheet,contains(label));
    }
    expect(sheet,contains('ProgramAdaptationPolicy.setUnavailableDays'));
    expect(sheet,contains('ProgramAdaptationPolicy.repairRolling'));
    expect(sheet,contains('ProgramAdaptationPolicy.repairRotationOrder'));
    expect(sheet,contains('ProgramAdaptationPolicy.configureInitialCredits'));
    expect(sheet,contains('Declarada · Sin datos de series'));
    expect(sheet,contains('AppReorderableRow'));
    final editor=File('lib/features/programs/presentation/pages/training_programs_page.dart').readAsStringSync();
    expect(editor,contains('ProgramStartCreditsSheet.show'));
    final workout=File('lib/features/workout/presentation/active_workout_page_content.dart').readAsStringSync();
    expect(workout,contains('requiresFinishReview'));
    expect(workout,contains('reviewedFinishAt'));
    expect(sheet,contains('ProgramAdaptationPolicy.exchange'));
    expect(sheet,contains('ProgramAdaptationPolicy.advance'));
    expect(sheet,contains('AppSheetFrame('));
    expect(sheet,isNot(contains('showDialog<')));
    expect(sheet,contains('Opciones avanzadas'));
    for(final label in ['Cancelar aplazamiento','Cambios de planificación',
      'Habitual · Descanso','Disponible excepcional','Sin fecha disponible',
      'Revisar disponibilidad','Quitar el descanso creado']) {
      expect(sheet,contains(label));
    }
    expect(sheet,contains('ProgramAdaptationPolicy.cancelPostponement'));
    expect(sheet,contains('ProgramAdaptationPolicy.editAvailability'));
    expect(sheet,contains('ProgramAdaptationPolicy.undoChange'));
  });
}
