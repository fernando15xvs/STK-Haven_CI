import 'workout_entry_values.dart';
import 'package:core/domain/models/workout_session.dart';

class UnilateralSideToggleResult {
  final WorkoutSet set;
  final bool shouldStartInterSideRest;

  const UnilateralSideToggleResult({
    required this.set,
    required this.shouldStartInterSideRest,
  });
}

/// Pure state transition for recording one side of a unilateral set.
///
/// The shared weight/reps/RIR fields are treated as the values currently typed
/// by legacy callers. Mobile uses explicit pending side values and retains
/// them on reopening; completion flags separate actual work from drafts.
class UnilateralSetCoordinator {
  const UnilateralSetCoordinator._();

  /// Pending values use the existing side slots; completion flags alone
  /// determine whether they are performed work. No second storage model.
  static WorkoutSet editSide(WorkoutSet current, WorkoutSide side, {
    required double weight, required int reps, required int? rir,
    bool sameWeightForBothSides = false,
  }) {
    if (current.completedForSide(side) || current.omittedForSide(side) ||
        current.recordedOutcome != null) return current;
    final other = side == WorkoutSide.left ? WorkoutSide.right : WorkoutSide.left;
    final locked = sameWeightForBothSides && current.completedForSide(other);
    final load = locked ? current.weightForSide(other) : weight;
    if(!load.isFinite||load<0||reps<0||(rir!=null&&rir<0))return current;
    if(current.weightForSide(side)==load&&current.repsForSide(side)==reps&&current.rirForSide(side)==rir&&
      (!sameWeightForBothSides||current.weightForSide(other)==load))return current;
    var next = side == WorkoutSide.left
      ? current.copyWith(leftWeight:load,leftReps:reps,leftRir:rir,clearLeftRir:rir==null)
      : current.copyWith(rightWeight:load,rightReps:reps,rightRir:rir,clearRightRir:rir==null);
    if (sameWeightForBothSides && !current.completedForSide(other) && !current.omittedForSide(other)) {
      next = other == WorkoutSide.left
        ? next.copyWith(leftWeight:load,leftReps:current.repsForSide(other),
            leftRir:current.rirForSide(other),clearLeftRir:current.rirForSide(other)==null)
        : next.copyWith(rightWeight:load,rightReps:current.repsForSide(other),
            rightRir:current.rirForSide(other),clearRightRir:current.rirForSide(other)==null);
    }
    return next;
  }

  /// Atomic edit + completion. Invalid input must never toggle stale values.
  static UnilateralSideToggleResult? completeEntry(WorkoutSet current,WorkoutSide side,
      WorkoutEntryValues entry,{bool sameWeightForBothSides=false}) {
    if(current.completedForSide(side)||current.omittedForSide(side)||
        current.recordedOutcome!=null||!entry.canComplete)return null;
    final draft=editSide(current,side,weight:entry.weight,reps:entry.reps,rir:entry.rir,
      sameWeightForBothSides:sameWeightForBothSides);
    final accepted=WorkoutEntryValues.fromSet(draft,side:side);
    final other=side==WorkoutSide.left?WorkoutSide.right:WorkoutSide.left;
    final expectedWeight=sameWeightForBothSides&&current.completedForSide(other)?current.weightForSide(other):entry.weight;
    if(!accepted.canComplete||accepted.weight!=expectedWeight||accepted.reps!=entry.reps||accepted.rir!=entry.rir)return null;
    return toggleSide(draft,side,useSideValues:true,sameWeightForBothSides:sameWeightForBothSides);
  }

  static UnilateralSideToggleResult toggleSide(
    WorkoutSet current,
    WorkoutSide side, {
    bool sameWeightForBothSides = false,
    bool useSideValues = false,
  }) {
    if (current.omittedForSide(side) || current.recordedOutcome != null) {
      return UnilateralSideToggleResult(set: current, shouldStartInterSideRest: false);
    }
    final wasSelected = current.completedForSide(side);
    final select = !wasSelected;

    double snapshotWeight = useSideValues ? current.weightForSide(side) : current.weight;
    final snapshotReps = useSideValues ? current.repsForSide(side) : current.reps;
    final snapshotRir = useSideValues ? current.rirForSide(side) : current.rir;
    if (select && sameWeightForBothSides) {
      if (side == WorkoutSide.left && current.rightCompleted) {
        snapshotWeight = current.weightForSide(WorkoutSide.right);
      } else if (side == WorkoutSide.right && current.leftCompleted) {
        snapshotWeight = current.weightForSide(WorkoutSide.left);
      }
    }

    late WorkoutSet next;
    switch (side) {
      case WorkoutSide.left:
        next = current.copyWith(
          weight: select && sameWeightForBothSides && current.rightCompleted
              ? snapshotWeight
              : current.weight,
          clearRecordedOutcome: select,
          leftCompleted: select,
          rightCompleted: current.rightCompleted,
          leftWeight: select || useSideValues ? snapshotWeight : null,
          leftReps: select || useSideValues ? snapshotReps : null,
          leftRir: select || useSideValues ? snapshotRir : null,
          clearLeftRir: (select || useSideValues) && snapshotRir == null,
          clearLeftPerformance: !select && !useSideValues,
          completed: select && current.rightCompleted,
        );
        break;
      case WorkoutSide.right:
        next = current.copyWith(
          weight: select && sameWeightForBothSides && current.leftCompleted
              ? snapshotWeight
              : current.weight,
          leftCompleted: current.leftCompleted,
          clearRecordedOutcome: select,
          rightCompleted: select,
          rightWeight: select || useSideValues ? snapshotWeight : null,
          rightReps: select || useSideValues ? snapshotReps : null,
          rightRir: select || useSideValues ? snapshotRir : null,
          clearRightRir: (select || useSideValues) && snapshotRir == null,
          clearRightPerformance: !select && !useSideValues,
          completed: current.leftCompleted && select,
        );
        break;
    }

    if (select && useSideValues && sameWeightForBothSides && !next.completed) {
      final other = side == WorkoutSide.left ? WorkoutSide.right : WorkoutSide.left;
      next = editSide(next,other,weight:snapshotWeight,reps:next.repsForSide(other),
        rir:next.rirForSide(other),sameWeightForBothSides:true);
    }
    if(useSideValues&&next.completed){
      next=next.copyWith(weight:next.performanceWeight,reps:next.performanceReps,
        rir:next.performanceRir,clearRir:next.performanceRir==null);
    }
    return UnilateralSideToggleResult(
      set: next,
      shouldStartInterSideRest:
          select && !next.resolved && next.sideRestSeconds > 0,
    );
  }

  static WorkoutSide? recommendedFirstSide({
    required WorkoutSide? preferred,
    required WorkoutSet set,
  }) {
    if (set.leftCompleted || set.rightCompleted) return null;
    return preferred;
  }
}
