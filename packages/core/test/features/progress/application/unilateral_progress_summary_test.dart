import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/progress/application/exercise_progress_calculator.dart';
import 'package:core/features/progress/application/unilateral_progress_summary.dart';
import 'package:test/test.dart';

void main() {
  test('reports latest and historical e1RM/volume records independently per side', () {
    final first = _session(
      id: 'first',
      date: DateTime(2026, 8, 1),
      leftWeight: 20,
      leftReps: 10,
      rightWeight: 18,
      rightReps: 10,
    );
    final second = _session(
      id: 'second',
      date: DateTime(2026, 8, 5),
      leftWeight: 19,
      leftReps: 10,
      rightWeight: 22,
      rightReps: 8,
    );

    final trend = ExerciseProgressCalculator.calculateTrend(
      [second, first],
      'split-squat',
    );
    final summary = UnilateralProgressCalculator.fromTrend(trend);

    expect(summary.hasComparison, isTrue);
    expect(summary.hasHistoricalRecords, isTrue);
    expect(summary.leftVolume, 190);
    expect(summary.rightVolume, 176);
    expect(summary.bestLeftVolume, 200);
    expect(summary.bestRightVolume, 180);
    expect(summary.bestLeftEstimated1RM, isNotNull);
    expect(summary.bestRightEstimated1RM, isNotNull);
    expect(summary.estimated1RmDifferencePercent, isNotNull);
  });
  test('representative e1RM uses one actual side pair and difference is shared',(){
    final session=_session(id:'cross',date:DateTime(2026,8,1),
      leftWeight:20,leftReps:10,rightWeight:25,rightReps:5);
    final trend=ExerciseProgressCalculator.calculateTrend([session],'split-squat');
    final summary=UnilateralProgressCalculator.fromTrend(trend);
    final latest=trend.latestSession!;
    final limiting=latest.leftEstimated1RM!<latest.rightEstimated1RM!
      ?latest.leftEstimated1RM!:latest.rightEstimated1RM!;
    expect(latest.estimated1RM,limiting);
    expect((latest.bestWeight==20&&latest.bestReps==10)||(latest.bestWeight==25&&latest.bestReps==5),isTrue);
    expect(summary.estimated1RmDifferencePercent,trend.latestSideDifferencePercent);
    expect(summary.observedAt,session.finishedAt);
    expect(latest.volume,162.5);
  });
  test('legacy or partial side evidence never invents a side pair',(){
    const legacy=WorkoutSet(weight:20,reps:8,completed:true);
    expect(ExerciseProgressCalculator.recordedSide(legacy,WorkoutSide.left),isNull);
    const partial=WorkoutSet(weight:20,reps:8,completed:true,leftCompleted:true,rightCompleted:true,leftWeight:22,leftReps:7);
    expect(ExerciseProgressCalculator.recordedSide(partial,WorkoutSide.right),isNull);
    expect(ExerciseProgressCalculator.representativePair(partial),isNull);
    expect(ExerciseProgressCalculator.sideDifferencePercent(null,20),isNull);
    expect(ExerciseProgressCalculator.sideDifferencePercent(0,20),100);
  });
  test('chart sampling preserves extrema, selected and endpoints',(){
    final values=List<double>.generate(1000,(i)=>i==223?9999:i==451?-1:10);
    final indices=ExerciseProgressCalculator.chartSampleIndices(values,48,selected:777);
    expect(indices.length,48);
    expect(indices,containsAll([0,223,451,777,999]));
    expect(indices,orderedEquals(indices.toList()..sort()));
  });

}

WorkoutSession _session({
  required String id,
  required DateTime date,
  required double leftWeight,
  required int leftReps,
  required double rightWeight,
  required int rightReps,
}) {
  return WorkoutSession(
    id: id,
    routineId: 'legs-${id == 'first' ? 'a' : 'b'}',
    routineNameSnapshot: 'Pierna',
    startedAt: date,
    finishedAt: date.add(const Duration(hours: 1)),
    durationSeconds: 3600,
    exercises: [
      WorkoutExercise(
        exerciseId: 'split-squat',
        exerciseNameSnapshot: 'Split squat',
        muscleGroupSnapshot: 'Piernas',
        unilateral: true,
        sets: [
          WorkoutSet(
            weight: leftWeight < rightWeight ? leftWeight : rightWeight,
            reps: leftReps < rightReps ? leftReps : rightReps,
            completed: true,
            leftCompleted: true,
            rightCompleted: true,
            leftWeight: leftWeight,
            leftReps: leftReps,
            rightWeight: rightWeight,
            rightReps: rightReps,
          ),
        ],
      ),
    ],
  );
}
