import 'dart:io';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/quick_set_entry_dialog.dart';

void main() {
  test('quick entry does not select omitted series or a resolved partial', () {
    const exercise = WorkoutExercise(exerciseId: 'movement',
      exerciseNameSnapshot: 'Movimiento', muscleGroupSnapshot: 'Grupo', sets: [
        WorkoutSet(setId: 'omitted', recordingMode: SeriesRecordingMode.bilateral,
          weight: 0, reps: 0, completed: false, recordedOutcome: 'skipped'),
        WorkoutSet(setId: 'partial', recordingMode: SeriesRecordingMode.unilateral,
          weight: 0, reps: 0, completed: false, leftCompleted: true,
          leftWeight: 1, leftReps: 1, rightOmitted: true),
        WorkoutSet(setId: 'pending', recordingMode: SeriesRecordingMode.bilateral,
          weight: 0, reps: 0, completed: false),
      ]);
    expect(QuickSetEntryDialog.nextPendingIndex(exercise), 2);
    expect(QuickSetEntryDialog.canOpen(exercise), isTrue);
    expect(QuickSetEntryDialog.canOpen(exercise.copyWith(sets: exercise.sets.take(2).toList())), isFalse);
  });

  test('all series actions route to Core, including non-mass rows', () {
    final source = File('lib/features/workout/presentation/active_workout_page_content.dart').readAsStringSync();
    for (final method in ['changeSeriesMode', 'omitSeries', 'restoreSeries',
      'omitExercise', 'restoreExerciseOmissions', 'replacePendingExercise',
      'removePendingSeries']) {
      expect(source, contains('.$method('));
    }
    expect(source, contains('Sustituir solo hoy'));
    expect(source, contains('La próxima sesión de la rutina mantendrá el ejercicio original.'));
    expect(source, contains('if (widget.nonMass) return _resistanceSeries(context);'));
    expect(source, contains('setId:widget.initialSet.setId'));
    expect(source, contains('!exercise.resolved'));
  });
}
