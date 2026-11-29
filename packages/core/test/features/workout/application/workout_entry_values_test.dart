import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/workout_entry_values.dart';
import 'package:core/features/workout/application/unilateral_set_coordinator.dart';
import 'package:test/test.dart';

void main(){
  const old=WorkoutEntryValues(weight:45.123456,reps:10,rir:2);
  WorkoutEntryValues draft(String w,String r,String rir,{bool enabled=true})=>WorkoutEntryValues.draft(
    previous:old,weightText:w,repsText:r,rirText:rir,displayedPreviousWeight:'99.48',unit:WeightUnit.lb,rirEnabled:enabled);
  WorkoutEntryValues? complete(String w,String r,String rir,{bool enabled=true})=>WorkoutEntryValues.completion(
    previous:old,weightText:w,repsText:r,rirText:rir,displayedPreviousWeight:'99.48',unit:WeightUnit.lb,rirEnabled:enabled);
  test('draft preserves invalid fields independently; no conversion to zero',(){
    final value=draft('', '12','bad');
    expect(value.weight,old.weight);
    expect(value.reps,12);
    expect(value.rir,2);
    expect(draft('99.48','10','').weight,old.weight);
    expect(draft('99.48','10','').rir,isNull);
    expect(draft('99.48','10','',enabled:false).rir,2);
  });
  test('completion accepts bodyweight and optional RIR; rejects invalid text and zero reps',(){
    expect(complete('0','12','0')!.weight,0);
    expect(complete('0','12','')!.rir,isNull);
    expect(complete('99.48','12','',enabled:false)!.rir,2);
    for(final values in [('', '12','0'),('10','0','0'),('10','12','-1'),('10','12','bad'),('NaN','12','0')]){
      expect(complete(values.$1,values.$2,values.$3),isNull);
    }
  });
  test('atomic unilateral confirmation rejects invalid values and locks same load',(){
    const initial=WorkoutSet(weight:0,reps:8,completed:false,sideRestSeconds:60);
    const invalid=WorkoutEntryValues(weight:5,reps:0,rir:0);
    expect(UnilateralSetCoordinator.completeEntry(initial,WorkoutSide.left,invalid),isNull);
    final right=UnilateralSetCoordinator.completeEntry(initial,WorkoutSide.right,
      const WorkoutEntryValues(weight:0,reps:10,rir:1),sameWeightForBothSides:true)!;
    expect(right.shouldStartInterSideRest,isTrue);
    expect(right.set.completed,isFalse);
    final left=UnilateralSetCoordinator.completeEntry(right.set,WorkoutSide.left,
      const WorkoutEntryValues(weight:5,reps:12,rir:0),sameWeightForBothSides:true)!;
    expect(left.set.completed,isTrue);
    expect(left.set.leftWeight,0);
    expect(left.set.rightWeight,0);
    expect(left.set.leftReps,12);
    expect(left.set.rightReps,10);
    expect(left.shouldStartInterSideRest,isFalse);
  });
}
