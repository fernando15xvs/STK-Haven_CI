import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/progress/application/exercise_progress_calculator.dart';
import 'package:test/test.dart';

WorkoutSession _session(String id,int day,List<WorkoutSet> sets,{String? gym,String exerciseId='movement'}) {
  final date=DateTime(2026,10,day);
  return WorkoutSession(id:id,routineNameSnapshot:'Routine',gymNameSnapshot:gym,
    startedAt:date,finishedAt:date.add(const Duration(minutes:30)),durationSeconds:1800,
    exercises:[WorkoutExercise(exerciseId:exerciseId,exerciseNameSnapshot:'Movement',
      muscleGroupSnapshot:'Hombros',unilateral:true,sets:sets)]);
}

const _bilateral=WorkoutSet(weight:24,reps:8,completed:true,
  recordingMode:SeriesRecordingMode.bilateral,rir:2);
const _sides=WorkoutSet(weight:0,reps:0,completed:true,
  recordingMode:SeriesRecordingMode.unilateral,leftCompleted:true,rightCompleted:true,
  leftWeight:12,leftReps:8,rightWeight:13,rightReps:7);
const _partial=WorkoutSet(weight:0,reps:0,completed:false,
  recordingMode:SeriesRecordingMode.unilateral,leftCompleted:true,leftWeight:14,leftReps:5,
  rightOmitted:true,rightWeight:99,rightReps:99);
const _shared=WorkoutSet(weight:18,reps:6,completed:true);
const _omitted=WorkoutSet(weight:99,reps:99,completed:false,recordedOutcome:'skipped',
  recordingMode:SeriesRecordingMode.bilateral);

void main(){
  test('one movement keeps independent modes across routines, mixed sessions and partials',(){
    final history=[
      _session('a',1,[_bilateral]),
      _session('mixed',2,[_bilateral,_sides,_omitted]),
      _session('shared',3,[_shared]),
      _session('partial',4,[_partial]),
    ];
    final trend=ExerciseProgressCalculator.calculateTrend(history,'movement');
    expect(trend.sessionCount,4);
    expect(trend.completedWorkSets,4);
    expect(trend.modalities,RecordedSeriesModality.values.toSet());
    final bilateral=trend.trendFor(RecordedSeriesModality.bilateral)!;
    final sided=trend.trendFor(RecordedSeriesModality.unilateralBySide)!;
    final shared=trend.trendFor(RecordedSeriesModality.unilateralShared)!;
    expect(bilateral.sessions.map((s)=>s.sessionId),['a','mixed']);
    expect(bilateral.completedWorkSets,2);
    expect(bilateral.latestSession!.recordedWeight,24);
    expect(bilateral.latestComparison!.comparableWeightDelta,0);
    expect(sided.sessions.map((s)=>s.sessionId),['mixed','partial']);
    expect(sided.completedWorkSets,1);
    expect(sided.latestSession!.partialWorkingSets,1);
    expect(sided.latestSession!.completedWorkingSets,0);
    expect(sided.latestSession!.leftRecorded!.weight,14);
    expect(sided.latestSession!.rightRecorded,isNull);
    expect(sided.latestSession!.recordedVolume,isNull);
    expect(shared.sessions.single.sessionId,'shared');
    expect(shared.latestSession!.recordedWeight,18);
    expect(shared.latestSession!.leftRecorded,isNull);
    expect(trend.sessionFor(RecordedSeriesModality.bilateral,'mixed')!.recordedWeight,24);
    expect(trend.sessionFor(RecordedSeriesModality.unilateralShared,'mixed'),isNull);
    expect(trend.latestComparison!.comparableWeightDelta,isNull);
    expect(trend.latestComparison!.rirDelta,isNull);
    expect(trend.hasPlateauSignal,isFalse);
    expect(ExerciseProgressCalculator.calculateTrend(history,'movement',
      from:DateTime(2026,10,2),to:DateTime(2026,10,3)).modalities,
      {RecordedSeriesModality.bilateral,RecordedSeriesModality.unilateralBySide});
  });

  test('same modality still cannot compare different recorded gyms',(){
    final trend=ExerciseProgressCalculator.calculateTrend([
      _session('a',1,[_bilateral],gym:'Gym A'),
      _session('b',2,[_bilateral],gym:'Gym B'),
    ],'movement');
    expect(trend.latestComparison!.comparableWeightDelta,isNull);
    expect(trend.latestComparison!.comparableVolumeDelta,isNull);
    expect(trend.latestComparison!.rirDelta,isNull);
  });

  test('explicit resistance adjustments are not mass observations',(){
    const id='equipment_levels_v1:movement:machine';
    final trend=ExerciseProgressCalculator.calculateTrend([
      _session('a',1,[const WorkoutSet(weight:8,reps:6,completed:true,
        recordingMode:SeriesRecordingMode.bilateral,resistanceLabel:'8')],exerciseId:id)
    ],id);
    expect(trend.sessionCount,1);
    expect(trend.completedWorkSets,1);
    expect(trend.latestSession!.recordedWeight,isNull);
    expect(trend.latestSession!.recordedVolume,isNull);
    expect(trend.historyWeight,isEmpty);
  });
}
