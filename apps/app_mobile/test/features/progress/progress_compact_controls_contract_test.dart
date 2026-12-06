import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('analytics tabs own compact shared period, not the four tab labels', () {
    final root = File('lib/features/progress/presentation/pages/progress_page.dart').readAsStringSync();
    final muscle = File('lib/features/progress/presentation/widgets/muscle_heatmap_grid.dart').readAsStringSync();
    // Only the four navigation names belong inside the TabBar.
    for (final label in ['Resumen', 'Ejercicios', 'Músculos', 'Medidas']) {
      expect(root, contains("Tab(text: '$label')"));
    }
    expect(root, isNot(contains('const ProgressSharedPeriodSelector()')));
    expect(root, contains('const CompactProgressPeriodSelector()'));
    expect(muscle, contains('child: CompactProgressPeriodSelector()'));
    expect(muscle, isNot(contains('El período se cambia arriba')));
    final exercises = File('lib/features/progress/presentation/pages/progress_intelligence_page.dart').readAsStringSync();
    expect(exercises, isNot(contains('const CompactProgressPeriodSelector()')));
    expect(exercises, contains('final from = widget.useSharedPeriod'));
    expect(exercises, contains('static const _directoryOrders=[ExerciseProgressOrder.recent,ExerciseProgressOrder.alphabetical,ExerciseProgressOrder.sessions]'));
    expect(exercises, contains("ValueKey('progress_exercise_directory')"));
    expect(exercises, contains("ValueKey('progress_records_scope')"));
  });

  test('focused performance retains period independent of main tabs', () {
    final route = File('lib/features/progress/presentation/pages/focused_exercise_progress_page.dart').readAsStringSync();
    expect(route, contains('initialExerciseId: exercise.id'));
    expect(route, isNot(contains('useSharedPeriod: true')));
  });
}
