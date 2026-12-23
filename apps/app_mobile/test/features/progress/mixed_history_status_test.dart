import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/exercises/presentation/widgets/exercise_history_set_row.dart';

void main(){
  testWidgets('partial unilateral history omits draft values for the omitted side',(tester)async{
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:ExerciseHistorySetRow(
      weightUnit:WeightUnit.kg,modality:RecordedSeriesModality.unilateralBySide,
      set:WorkoutSet(weight:0,reps:0,completed:false,recordingMode:SeriesRecordingMode.unilateral,
        leftCompleted:true,leftWeight:12,leftReps:8,rightOmitted:true,rightWeight:99,rightReps:99),
    ))));
    expect(find.text('Izquierda · Completada'),findsOneWidget);
    expect(find.text('Derecha · Omitida'),findsOneWidget);
    expect(find.text('Serie parcial'),findsOneWidget);
    expect(find.text('Sin registro'),findsOneWidget);
    expect(find.textContaining('99'),findsNothing);
    expect(tester.takeException(),isNull);
  });
}
