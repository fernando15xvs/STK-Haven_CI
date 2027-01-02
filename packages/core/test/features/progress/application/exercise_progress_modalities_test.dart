import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/progress/application/exercise_progress_calculator.dart';
import 'package:test/test.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart' show recordedMassVolume;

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

  test('comparison follows the selected id and does not cross context changes',(){
    final trend=ExerciseProgressCalculator.calculateTrend([
      _session('first',1,[_bilateral],gym:'Gym A'),
      _session('side',2,[_sides],gym:'Gym A'),
      _session('other',3,[_bilateral],gym:'Gym B'),
      _session('back',4,[_bilateral],gym:'Gym A'),
      _session('later',5,[_bilateral],gym:'Gym A'),
    ],'movement');
    final bilateral=trend.trendFor(RecordedSeriesModality.bilateral)!;
    expect(bilateral.comparisonFor('first'),isNull);
    expect(bilateral.comparisonFor('other'),isNull);
    expect(bilateral.comparisonFor('back')!.previous.sessionId,'first');
    expect(bilateral.comparisonFor('back')!.latest.sessionId,'back');
    expect(bilateral.comparisonFor('later')!.previous.sessionId,'back');
    expect(bilateral.comparisonFor('side'),isNull);
    expect(bilateral.canConnectObservations('first','back',hasObservation:(s)=>s.recordedWeight!=null),isFalse);
    expect(bilateral.canConnectObservations('back','later',hasObservation:(s)=>s.recordedWeight!=null),isTrue);
    expect(bilateral.canConnectObservations('back','later',hasObservation:(s)=>s.sessionId!='later'),isFalse);
    expect(trend.trendFor(RecordedSeriesModality.unilateralBySide)!.comparisonFor('side'),isNull);
  });

  test('a filtered chart does not connect over a modality-only gap in the same gym', () {
    final trend = ExerciseProgressCalculator.calculateTrend([
      _session('back',4,[_bilateral],gym:'Gym A'),
      _session('first',1,[_bilateral],gym:'Gym A'),
      _session('side',2,[_sides],gym:'Gym A'),
      _session('later',5,[_bilateral],gym:'Gym A'),
    ], 'movement');
    final bilateral = trend.trendFor(RecordedSeriesModality.bilateral)!;
    expect(bilateral.comparisonFor('back')!.previous.sessionId, 'first');
    expect(bilateral.canConnectObservations('first','back',
      hasObservation:(s)=>s.recordedWeight != null), isFalse);
    expect(bilateral.canConnectObservations('back','later',
      hasObservation:(s)=>s.recordedWeight != null), isTrue);
  });

  test('gym and modality filters preserve historical discontinuities', () {
    final trend=ExerciseProgressCalculator.calculateTrend([
      _session('a',1,[_bilateral],gym:'Gym A'),
      _session('b',2,[_bilateral],gym:'Gym B'),
      _session('c',3,[_bilateral],gym:'Gym A'),
      _session('d',4,[_sides],gym:'Gym A'),
      _session('e',5,[_bilateral],gym:'Gym A'),
      _session('f',6,[_bilateral],gym:'Gym A'),
    ],'movement',gymKey:'gym a');
    expect(trend.sessions.map((s)=>s.sessionId),['a','c','d','e','f']);
    expect(trend.completedWorkSets,5);
    final bilateral=trend.trendFor(RecordedSeriesModality.bilateral)!;
    expect(bilateral.sessions.map((s)=>s.sessionId),['a','c','e','f']);
    expect(bilateral.completedWorkSets,4);
    expect(bilateral.comparisonFor('c')!.previous.sessionId,'a');
    bool hasWeight(ExerciseSessionPerformance s)=>s.recordedWeight!=null;
    expect(bilateral.canConnectObservations('a','c',hasObservation:hasWeight),isFalse);
    expect(bilateral.canConnectObservations('c','e',hasObservation:hasWeight),isFalse);
    expect(bilateral.canConnectObservations('e','f',hasObservation:hasWeight),isTrue);
  });

  test('actual historical side outcomes take precedence over contradictory defaults',(){
    final set=_sides.copyWith(recordingMode:SeriesRecordingMode.bilateral);
    final exercise=_session('legacy',1,[set]).exercises.single;
    expect(exercise.usesUnilateralTracking(set),isTrue);
    expect(exercise.modalityFor(set),RecordedSeriesModality.unilateralBySide);
    final sides=ExerciseProgressCalculator.calculateTrend([
      _session('legacy',1,[set]),
    ],'movement').trendFor(RecordedSeriesModality.unilateralBySide)!;
    expect(sides.latestSession!.leftRecorded!.weight,12);
    expect(sides.latestSession!.rightRecorded!.weight,13);
  });

  test('stale side fields in explicitly bilateral history do not override recorded shared data',(){
    const set=WorkoutSet(weight:24,reps:8,completed:true,rir:2,
      recordingMode:SeriesRecordingMode.bilateral,leftWeight:12,leftReps:4);
    final session=_session('bilateral-stale',1,[set]);
    final exercise=session.exercises.single;
    expect(exercise.modalityFor(set),RecordedSeriesModality.bilateral);
    expect(recordedMassVolume(exercise.exerciseId,set,modality:exercise.modalityFor(set)),192);
    final record=ExerciseProgressCalculator.calculateTrend([session],'movement').latestSession!;
    expect(record.recordedWeight,24);
    expect(record.recordedReps,8);
    expect(record.averageRir,2);
    expect(record.recordedVolume,192);
    expect(record.leftRecorded,isNull);
    expect(record.rightRecorded,isNull);
  });

  test('missing side evidence is not a zero or a shared mass record',(){
    const set=WorkoutSet(weight:24,reps:8,completed:true,
      recordingMode:SeriesRecordingMode.unilateral,leftCompleted:true,leftWeight:12,leftReps:8);
    final session=_session('missing-side',1,[set]);
    final exercise=session.exercises.single;
    expect(exercise.modalityFor(set),RecordedSeriesModality.unilateralBySide);
    expect(recordedMassVolume(exercise.exerciseId,set,modality:exercise.modalityFor(set)),isNull);
    final record=ExerciseProgressCalculator.calculateTrend([session],'movement').latestSession!;
    expect(record.recordedVolume,isNull);
    expect(record.rightRecorded,isNull);
    expect(record.leftRecorded!.reps,8);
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
