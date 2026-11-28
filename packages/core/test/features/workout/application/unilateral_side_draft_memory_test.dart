import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/unilateral_set_coordinator.dart';
import 'package:core/features/workout/application/exercise_memory_actions.dart';
import 'package:test/test.dart';

WorkoutExercise exercise(WorkoutSet set)=>WorkoutExercise(
  exerciseId:'curl',exerciseNameSnapshot:'Curl',muscleGroupSnapshot:'Biceps',
  unilateral:true,sets:[set]);

void main(){
  const previous=WorkoutSet(weight:45,reps:10,rir:0,completed:true,
    leftCompleted:true,rightCompleted:true,leftWeight:45,leftReps:12,leftRir:0,
    rightWeight:45,rightReps:10,rightRir:1);
  const empty=WorkoutSet(weight:0,reps:0,completed:false,sideRestSeconds:60);
  test('memory preserves actual side reps and RIR without marking work complete',(){
    final draft=ExerciseMemoryActions.applyPreviousExercise(
      current:exercise(empty),previousAligned:exercise(previous),sameWeightForBothSides:true).sets.single;
    expect(draft.leftReps,12);
    expect(draft.rightReps,10);
    expect(draft.leftRir,0);
    expect(draft.rightRir,1);
    expect(draft.leftCompleted,isFalse);
    expect(draft.rightCompleted,isFalse);
    expect(draft.completed,isFalse);
    expect(draft.combinedSideVolume,0);
    expect(draft.performedVolume,0);
    final first=UnilateralSetCoordinator.toggleSide(draft,WorkoutSide.right,
      useSideValues:true,sameWeightForBothSides:true);
    expect(first.shouldStartInterSideRest,isTrue);
    expect(first.set.completed,isFalse);
    final edited=UnilateralSetCoordinator.editSide(first.set,WorkoutSide.left,
      weight:50,reps:13,rir:0,sameWeightForBothSides:true);
    expect(edited.leftWeight,45);
    expect(edited.rightReps,10);
    final last=UnilateralSetCoordinator.toggleSide(edited,WorkoutSide.left,
      useSideValues:true,sameWeightForBothSides:true);
    expect(last.set.completed,isTrue);
    expect(last.shouldStartInterSideRest,isFalse);
    expect(last.set.leftReps,13);
    expect(last.set.rightReps,10);
    expect(last.set.combinedSideVolume,1035);
    expect(last.set.performedVolume,517.5);
    final reopened=UnilateralSetCoordinator.toggleSide(last.set,WorkoutSide.left,
      useSideValues:true).set;
    expect(reopened.leftReps,13);
    expect(reopened.leftCompleted,isFalse);
    expect(reopened.rightCompleted,isTrue);
    expect(reopened.completed,isFalse);
  });
  test('independent loads, legacy shared history and direct switch are preserved',(){
    final draft=UnilateralSetCoordinator.editSide(empty,WorkoutSide.left,weight:0,reps:12,rir:null);
    final both=UnilateralSetCoordinator.editSide(draft,WorkoutSide.right,weight:5,reps:10,rir:2);
    final first=UnilateralSetCoordinator.toggleSide(both.copyWith(sideRestSeconds:0),WorkoutSide.left,useSideValues:true);
    expect(first.shouldStartInterSideRest,isFalse);
    final last=UnilateralSetCoordinator.toggleSide(first.set,WorkoutSide.right,useSideValues:true).set;
    expect(last.leftWeight,0);
    expect(last.rightWeight,5);
    expect(last.leftReps,12);
    expect(last.rightReps,10);
    final shared=ExerciseMemoryActions.applyPreviousExercise(current:exercise(empty),
      previousAligned:exercise(const WorkoutSet(weight:20,reps:8,completed:true))).sets.single;
    expect(shared.hasDetailedSideData,isFalse);
    expect(shared.reps,8);
  });
  test('memory never overwrites an already completed side',(){
    final partial=UnilateralSetCoordinator.toggleSide(previous.copyWith(
      completed:false,leftCompleted:false),WorkoutSide.left,useSideValues:true).set;
    final updated=ExerciseMemoryActions.applyPreviousExercise(
      current:exercise(partial),previousAligned:exercise(previous)).sets.single;
    expect(identical(updated,partial),isTrue);
  });
}
