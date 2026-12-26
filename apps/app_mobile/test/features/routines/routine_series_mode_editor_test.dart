import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:core/domain/models/routine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/routines/presentation/widgets/routine_series_mode_editor.dart';

void main() {
  testWidgets('changes only the selected slot and can restore the default', (tester) async {
    var exercise = const RoutineExercise(exerciseId: 'movement', order: 0,
      targetSets: 2, targetRepsMin: 0, targetRepsMax: 0, restSeconds: 0);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, setState) => SingleChildScrollView(child: RoutineSeriesModeEditor(
        exercise: exercise,
        onChanged: (modes) => setState(() => exercise = exercise.copyWith(seriesModes: modes)),
      )),
    ))));
    final menus = find.byType(AppSelectFormField<String>);
    expect(menus, findsNWidgets(2));
    await tester.tap(menus.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unilateral').last);
    await tester.pumpAndSettle();
    expect(exercise.seriesModes, {'working:1': SeriesRecordingMode.unilateral});
    expect(exercise.modeForSeries('working', 0), SeriesRecordingMode.bilateral);
    await tester.tap(menus.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Predet. · Bilateral').last);
    await tester.pumpAndSettle();
    expect(exercise.seriesModes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('slot fields fit narrow screen and large text', (tester) async {
    tester.view.physicalSize = const Size(320, 750);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: MediaQuery(
      data: const MediaQueryData(size: Size(320, 750), textScaler: TextScaler.linear(2)),
      child: SingleChildScrollView(child: RoutineSeriesModeEditor(
        exercise: const RoutineExercise(exerciseId: 'movement', order: 0,
          targetSets: 2, targetRepsMin: 0, targetRepsMax: 0, restSeconds: 0,
          warmupSets: 1, seriesModes: {'working:1': SeriesRecordingMode.unilateral}),
        onChanged: (_) {},
      )),
    ))));
    expect(find.byType(AppSelectFormField<String>), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });
}
