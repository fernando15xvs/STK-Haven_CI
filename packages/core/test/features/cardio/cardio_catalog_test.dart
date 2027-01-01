import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/cardio/application/cardio_history_filter.dart';
import 'package:core/features/cardio/domain/cardio_record.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:test/test.dart';

void main() {
  CardioEquipment item(String id,String gym,String name)=>CardioEquipment(
    id:id,gymId:gym,displayName:name,type:CardioMachineType.treadmill);

  test('gym metadata round trips catalog and preserves snapshots when renamed', () {
    final machine=item('a','gym a','Machine A');
    final profiles=const GymProfiles().add('Gym A').add('Gym B')
      .withCardioEquipment('Gym A',machine)
      .withCardioEquipment('Gym B',item('b','gym b','Machine A'));
    final snapshot=machine.snapshot('Gym A');
    final changed=profiles.renameGym('Gym A','New gym',const [])
      .withCardioEquipment('New gym',machine.copyWith(displayName:'Console',archived:true))
      .prefer('Gym B');
    final restored=GymProfiles.fromJson(changed.toJson());
    expect(restored.cardioInventory('New gym'),isEmpty);
    expect(restored.cardioInventory('New gym',includeArchived:true).single.id,'a');
    expect(restored.cardioInventory('Gym B').single.id,'b');
    expect(snapshot.displayName,'Machine A');
    expect(snapshot.gymNameSnapshot,'Gym A');
    expect(restored.remove('Gym A').add('New gym')
      .cardioInventory('New gym',includeArchived:true).single.id,'a');
    expect(GymProfiles.fromJson({'names':['Gym A']}).cardioEquipment,isEmpty);
    expect(()=>CardioEquipment.decodeInventory([machine.toJson(),machine.toJson()]),throwsFormatException);
  });

  test('catalog rejects duplicate labels, cross-gym transfer and type changes', () {
    final original=item('a','gym a','Machine A');
    final profiles=const GymProfiles().add('Gym A').add('Gym B')
      .withCardioEquipment('Gym A',original);
    expect(()=>profiles.withCardioEquipment('Gym A',item('b','gym a','machine a')),throwsArgumentError);
    expect(()=>profiles.withCardioEquipment('Gym B',item('a','gym b','Machine A')),throwsArgumentError);
    expect(()=>profiles.withCardioEquipment('Gym A',CardioEquipment(id:'a',
      gymId:'gym a',displayName:'Machine A',type:CardioMachineType.elliptical)),throwsArgumentError);
  });

  test('history filters original individual observations, not whole workouts', () {
    final date=DateTime(2026,11,12,23,59);
    final one=CardioRecord(id:'one',machine:item('a','gym a','Machine').snapshot('Gym A'),
      summaryDurationSeconds:10);
    final two=CardioRecord(id:'two',machine:item('b','gym b','Machine').snapshot('Gym B'),
      summaryDurationSeconds:15);
    final unknown=CardioRecord(id:'three',machine:CardioMachineSnapshot(type:CardioMachineType.other),
      summaryDurationSeconds:20);
    final session=WorkoutSession(id:'mixed',routineId:'routine',routineNameSnapshot:'Test',
      startedAt:date,finishedAt:date,durationSeconds:0,exercises:const [],cardioRecords:[one,two,unknown]);
    expect(const CardioHistoryFilter(gymId:'gym b').recordsIn(session),[two]);
    expect(const CardioHistoryFilter(withoutGym:true).recordsIn(session),[unknown]);
    expect(const CardioHistoryFilter(machineId:'a').recordsIn(session),[one]);
    expect(CardioHistoryFilter(throughDay:DateTime(2026,11,12)).recordsIn(session).length,3);
    expect(CardioHistoryFilter(fromDay:DateTime(2026,11,13)).recordsIn(session),isEmpty);
  });
}
