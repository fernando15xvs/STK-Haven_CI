import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/features/workout/application/equipment_comparison_policy.dart';
import 'package:core/features/workout/application/todays_workout_status.dart';
import 'package:core/features/workout/application/workout_summary_snapshot.dart';
import 'package:test/test.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/workout_comparator.dart';

void main() {
  group('WorkoutComparator', () {
    late WorkoutSession baseSession;

    setUp(() {
      baseSession = WorkoutSession(
        id: 'session_1',
        routineId: 'routine_1',
        routineNameSnapshot: 'Push A',
        startedAt: DateTime.now(),
        finishedAt: DateTime.now().add(const Duration(minutes: 60)),
        durationSeconds: 3600,
        exercises: [],
      );
    });

    test('contextual completion and comparison preserve actual results',(){
      final base=Exercise(id:'press',name:'Press',muscleGroup:'Pecho');
      final a=EquipmentIdentity.create(base,'A','1'),b=EquipmentIdentity.create(base,'B','1');
      final level=EquipmentIdentity.nonMass(a,levels:true);
      WorkoutSession session(String id,Exercise machine,List<WorkoutSet> sets)=>WorkoutSession(
        id:id,routineId:'r',routineNameSnapshot:'R',gymNameSnapshot:'A',
        startedAt:baseSession.startedAt,finishedAt:baseSession.finishedAt,durationSeconds:600,
        exercises:[WorkoutExercise(exerciseId:machine.id,plannedExerciseId:base.id,
          exerciseNameSnapshot:machine.name,muscleGroupSnapshot:'Pecho',sets:sets)]);
      const recorded=WorkoutSet(weight:40,reps:8,completed:true);
      const pending=WorkoutSet(weight:90,reps:5,completed:false);
      const partial=WorkoutSet(weight:0,reps:0,completed:false,leftCompleted:true,leftWeight:20,leftReps:5);
      final first=session('a',a,[recorded,pending]);
      final changed=EquipmentComparisonPolicy.omitPending(first.exercises.single);
      expect(changed.sets.first,recorded);
      expect(changed.sets.last.recordedOutcome,'skipped');
      expect(changed.sets.last.completed,isFalse);
      expect(changed.sets.last.weight,0);
      final finished=session('adapted',a,changed.sets);
      expect(TodaysWorkoutStatus.isComplete(finished),isTrue);
      expect(WorkoutSummarySnapshot.fromSession(finished).completedWorkingSets,1);
      expect(TodaysWorkoutStatus.isComplete(first),isFalse);
      expect(TodaysWorkoutStatus.isComplete(session('empty',a,[changed.sets.last])),isFalse);
      expect(EquipmentComparisonPolicy.omitPending(first.exercises.single.copyWith(sets:[partial])).sets.single,partial);
      expect(WorkoutComparator.compare(currentSession:finished,previousSession:session('b',b,[recorded])),isNull);
      expect(WorkoutComparator.compare(currentSession:finished,previousSession:session('same',a,[recorded])),isNotNull);
      final levels=session('levels',level,[const WorkoutSet(weight:0,reps:8,completed:true,resistanceLabel:'4')]);
      expect(WorkoutComparator.calculateVolume(levels),0);
      expect(WorkoutComparator.compare(currentSession:levels,previousSession:levels),isNull);
      final routine=Routine(id:'r',name:'R',scheduledDays:const [],createdAt:baseSession.startedAt,
        exercises:const [RoutineExercise(exerciseId:'press',order:0,targetSets:2,targetRepsMin:6,targetRepsMax:10,restSeconds:90)]);
      expect(EquipmentComparisonPolicy.contextualTargets(routine,finished).single.exerciseId,a.id);
      expect(EquipmentComparisonPolicy.contextualTargets(routine,levels),isEmpty);
    });

    test('calculateSets returns correct number of completed work sets', () {
      final session = WorkoutSession(
        id: 'session_1',
        routineId: 'routine_1',
        routineNameSnapshot: 'Push A',
        startedAt: baseSession.startedAt,
        finishedAt: baseSession.finishedAt,
        durationSeconds: 0,
        exercises: [
          WorkoutExercise(
            exerciseId: 'ex_1',
            exerciseNameSnapshot: 'Bench',
            muscleGroupSnapshot: 'Pecho',
            sets: [
              WorkoutSet(weight: 60, reps: 10, completed: true, warmup: true), // ignored
              WorkoutSet(weight: 80, reps: 10, completed: true), // +1
              WorkoutSet(weight: 80, reps: 10, completed: false), // ignored
              WorkoutSet(weight: 80, reps: 10, completed: true), // +1
            ],
          )
        ],
      );

      final sets = WorkoutComparator.calculateSets(session);
      expect(sets, 2);
    });

    test('calculateVolume returns correct total volume', () {
      final session = WorkoutSession(
        id: 'session_1',
        routineId: 'routine_1',
        routineNameSnapshot: 'Push A',
        startedAt: baseSession.startedAt,
        finishedAt: baseSession.finishedAt,
        durationSeconds: 0,
        exercises: [
          WorkoutExercise(
            exerciseId: 'ex_1',
            exerciseNameSnapshot: 'Bench',
            muscleGroupSnapshot: 'Pecho',
            sets: [
              WorkoutSet(weight: 80, reps: 10, completed: true), // 800
              WorkoutSet(weight: 80, reps: 10, completed: true), // 800
              WorkoutSet(weight: 0, reps: 15, completed: true), // 0
            ],
          ),
          WorkoutExercise(
            exerciseId: 'ex_2',
            exerciseNameSnapshot: 'Squat',
            muscleGroupSnapshot: 'Piernas',
            sets: [
              WorkoutSet(weight: 100, reps: 5, completed: true), // 500
              WorkoutSet(weight: 50, reps: 10, completed: false), // ignored
            ],
          )
        ],
      );

      final volume = WorkoutComparator.calculateVolume(session);
      expect(volume, 2100.0);
    });

    test('compare returns null if previous session is null', () {
      final comparison = WorkoutComparator.compare(currentSession: baseSession, previousSession: null);
      expect(comparison, isNull);
    });

    test('compare calculates correct percentages', () {
      final current = WorkoutSession(
        id: 'session_1',
        routineId: 'routine_1',
        routineNameSnapshot: 'Push A',
        startedAt: baseSession.startedAt,
        finishedAt: baseSession.finishedAt,
        durationSeconds: 0,
        exercises: [
          WorkoutExercise(
            exerciseId: 'ex_1',
            exerciseNameSnapshot: 'Bench',
            muscleGroupSnapshot: 'Pecho',
            sets: [
              WorkoutSet(weight: 100, reps: 10, completed: true), // 1000
            ],
          ),
        ],
      );

      final previous = WorkoutSession(
        id: 'session_0',
        routineId: 'routine_1',
        routineNameSnapshot: 'Push A',
        startedAt: baseSession.startedAt,
        finishedAt: baseSession.finishedAt,
        durationSeconds: 0,
        exercises: [
          WorkoutExercise(
            exerciseId: 'ex_1',
            exerciseNameSnapshot: 'Bench',
            muscleGroupSnapshot: 'Pecho',
            sets: [
              WorkoutSet(weight: 80, reps: 10, completed: true), // 800
            ],
          ),
        ],
      );

      final comparison = WorkoutComparator.compare(currentSession: current, previousSession: previous);
      
      expect(comparison, isNotNull);
      expect(comparison!.previousVolume, 800.0);
      expect(comparison.volumeDifferencePercent, 25.0); // (1000 - 800) / 800 = 0.25 -> 25%
      expect(comparison.setsDifference, 0);
    });
  });
}
