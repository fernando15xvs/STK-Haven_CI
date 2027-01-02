import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/progress/application/exercise_progress_calculator.dart';
import 'package:core/features/progress/application/progress_analytics_cache.dart';
import 'package:core/features/workout/application/workout_history_index.dart';
import 'package:test/test.dart';

void main() {
  group('ExerciseProgressCalculator Roadmap 2.0', () {
    test('directory location filter uses actual eligible sessions and independent cache entries',(){
      final history=[
        _session('a','R',DateTime(2026,1,1),1,2,0,gym:' Local A '),
        _session('b','R',DateTime(2026,1,2),2,2,0,gym:'Local B'),
        _session('c','R',DateTime(2026,1,3),3,2,0,gym:'local a'),
        _session('d','R',DateTime(2026,1,4),4,2,0),
      ];
      final cache=ProgressAnalyticsCache(WorkoutHistoryIndex.build(history));
      final all=cache.trend(const ExerciseAnalyticsRequest('press'));
      expect(cache.recordedGymChoices([all]).keys.toSet(),{'local a','local b',''});
      final a=cache.trend(const ExerciseAnalyticsRequest('press',gymKey:'local a'));
      expect(a.sessions.map((s)=>s.sessionId),['a','c']);
      expect(a.latestSession!.sessionId,'c');
      expect(a.canConnectObservations('a','c',
        hasObservation:(s)=>s.recordedWeight!=null),isFalse);
      expect(a.comparisonFor('c')!.previous.sessionId,'a');
      final unknown=cache.trend(const ExerciseAnalyticsRequest('press',gymKey:''));
      expect(unknown.sessions.single.sessionId,'d');
      expect(cache.trend(const ExerciseAnalyticsRequest('press',gymKey:'local b')).sessions.single.sessionId,'b');
      expect(cache.trend(const ExerciseAnalyticsRequest('press')).sessionCount,4);
      expect(cache.cachedEntryCount,4);
    });
    test('compares latest session with previous across different routines', () {
      final history = [
        _session('s1', 'Push A', DateTime(2026, 1, 1), 50, 8, 2),
        _session('s2', 'Push B', DateTime(2026, 1, 5), 52, 9, 1),
      ];

      final trend = ExerciseProgressCalculator.calculateTrend(history, 'press');
      final comparison = trend.latestComparison!;

      expect(trend.sessionCount, 2);
      expect(comparison.latest.routineName, 'Push B');
      expect(comparison.previous.routineName, 'Push A');
      expect(comparison.weightDelta, 2);
      expect(comparison.repsDelta, 1);
      expect(comparison.rirDelta, -1);
      expect(comparison.volumeDelta, greaterThan(0));
    });

    test('recorded pair and zero deltas are evidence, not missing values', () {
      final trend=ExerciseProgressCalculator.calculateTrend([
        _session('a','A',DateTime(2026,1,1),0,8,0),
        _session('b','B',DateTime(2026,1,2),0,8,0),
      ],'press');
      expect(trend.latestSession!.recordedWeight,0);
      expect(trend.latestSession!.recordedReps,8);
      expect(trend.latestSession!.averageRir,0);
      expect(trend.latestComparison!.comparableWeightDelta,0);
      expect(trend.latestComparison!.comparableRepsDelta,0);
      expect(trend.latestComparison!.rirDelta,0);
      expect(trend.latestComparison!.comparableVolumeDelta,0);
      expect(trend.latestComparison!.comparableEstimated1RmDelta,isNull);
      expect(trend.historyWeight,hasLength(2));
    });

    test('incomplete explicit side evidence cannot fabricate load or volume', () {
      final date=DateTime(2026,1,3);
      final session=WorkoutSession(id:'missing',routineNameSnapshot:'A',
        startedAt:date,finishedAt:date.add(const Duration(hours:1)),durationSeconds:3600,
        exercises:const [WorkoutExercise(exerciseId:'press',exerciseNameSnapshot:'Press',
          muscleGroupSnapshot:'Pecho',unilateral:true,sets:[
            WorkoutSet(weight:20,reps:8,completed:true,leftCompleted:true,rightCompleted:true,
              leftWeight:20,leftReps:8,rightReps:8),
          ])]);
      final trend=ExerciseProgressCalculator.calculateTrend([
        _session('a','A',DateTime(2026,1,1),20,8,0),session,
      ],'press');
      expect(trend.latestSession!.recordedWeight,isNull);
      expect(trend.latestSession!.recordedReps,isNull);
      expect(trend.latestSession!.recordedVolume,isNull);
      expect(trend.latestComparison!.comparableWeightDelta,isNull);
      expect(trend.latestComparison!.comparableVolumeDelta,isNull);
      expect(trend.historyWeight,hasLength(1));
      expect(trend.historyVolume,hasLength(1));
      expect(trend.latestSession!.leftVolume,160);
      expect(trend.latestSession!.rightVolume,isNull);
    });

    test('plateau is informational after three tightly clustered e1RM sessions', () {
      final history = [
        _session('a', 'A', DateTime(2026, 2, 1), 50, 10, 2),
        _session('b', 'B', DateTime(2026, 2, 5), 50, 10, 2),
        _session('c', 'C', DateTime(2026, 2, 9), 50, 10, 2),
      ];

      final trend = ExerciseProgressCalculator.calculateTrend(history, 'press');
      expect(trend.hasPlateauSignal, true);
    });

    test('unilateral latest session exposes neutral side difference', () {
      final date = DateTime(2026, 3, 1);
      final session = WorkoutSession(
        id: 'u1',
        routineId: 'legs',
        routineNameSnapshot: 'Pierna',
        startedAt: date,
        finishedAt: date.add(const Duration(hours: 1)),
        durationSeconds: 3600,
        exercises: const [
          WorkoutExercise(
            exerciseId: 'split',
            exerciseNameSnapshot: 'Split squat',
            muscleGroupSnapshot: 'Piernas',
            unilateral: true,
            sets: [
              WorkoutSet(
                weight: 20,
                reps: 10,
                completed: true,
                leftCompleted: true,
                rightCompleted: true,
                leftWeight: 20,
                leftReps: 10,
                rightWeight: 18,
                rightReps: 10,
              ),
            ],
          ),
        ],
      );

      final trend = ExerciseProgressCalculator.calculateTrend([session], 'split');
      expect(trend.latestSession!.hasUnilateralDetail, true);
      expect(trend.latestSideDifferencePercent, isNotNull);
      expect(trend.latestSideDifferencePercent!, greaterThan(0));
      expect(trend.totalVolume, 190);
    });

    test('chart point collections are downsampled without changing session count', () {
      final history = List.generate(
        300,
        (index) => _session(
          's$index',
          'R${index % 3}',
          DateTime(2025, 1, 1).add(Duration(days: index)),
          40 + (index % 20).toDouble(),
          8 + (index % 4),
          2,
        ),
      );

      final trend = ExerciseProgressCalculator.calculateTrend(
        history,
        'press',
        maxChartPoints: 60,
      );

      expect(trend.sessionCount, 300);
      expect(trend.history1RM.length, lessThanOrEqualTo(60));
      expect(trend.historyWeight.length, lessThanOrEqualTo(60));
      expect(trend.historyReps.length, lessThanOrEqualTo(60));
    });
  });
}

WorkoutSession _session(
  String id,
  String routineName,
  DateTime date,
  double weight,
  int reps,
  int rir, {String? gym}
) {
  return WorkoutSession(
    id: id,
    routineId: routineName,
    routineNameSnapshot: routineName,
    gymNameSnapshot:gym,
    startedAt: date,
    finishedAt: date.add(const Duration(hours: 1)),
    durationSeconds: 3600,
    exercises: [
      WorkoutExercise(
        exerciseId: 'press',
        exerciseNameSnapshot: 'Press',
        muscleGroupSnapshot: 'Pecho',
        sets: [
          WorkoutSet(
            weight: weight,
            reps: reps,
            rir: rir,
            completed: true,
          ),
        ],
      ),
    ],
  );
}
