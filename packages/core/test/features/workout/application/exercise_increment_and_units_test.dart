import 'package:core/domain/models/exercise.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:core/core/utils/weight_converter.dart';
import 'package:core/domain/models/progression_suggestion.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/progression_engine.dart';
import 'package:test/test.dart';

void main() {
  const target = RoutineExercise(
    exerciseId: 'pulley',
    order: 0,
    targetSets: 2,
    targetRepsMin: 8,
    targetRepsMax: 10,
    restSeconds: 90,
  );

  WorkoutSession performed(String id, int day, {int reps = 12}) =>
      WorkoutSession(
        id: id,
        routineId: 'a',
        routineNameSnapshot: 'Rutina A',
        startedAt: DateTime(2026, 1, day),
        finishedAt: DateTime(2026, 1, day, 1),
        durationSeconds: 3600,
        exercises: [
          WorkoutExercise(
            exerciseId: 'pulley',
            exerciseNameSnapshot: 'Polea',
            muscleGroupSnapshot: 'Espalda',
            sets: [
              for (var i = 0; i < 2; i++)
                WorkoutSet(weight: 120, reps: reps, rir: 3, completed: true),
            ],
          ),
        ],
      );

  ProgressionSuggestion analyze(WorkoutSession current,
      {Iterable<WorkoutSession> recent = const [],
       Map<String, double> steps = const {}}) =>
      ProgressionEngine.analyze(
        session: current,
        routineTargets: const [target],
        isRirEnabled: true,
        defaultIncrementKg: 2.5,
        exerciseIncrementsKg: steps,
        recentSessions: recent,
      ).single;

  test('12 reps with an 8–10 target surfaces a contextual prompt', () {
    final suggestion = analyze(performed('current', 2));
    expect(suggestion.reason, ProgressionReason.exceededRepRange);
    expect(suggestion.type, ProgressionType.maintain);
  });

  test('per-exercise machine jump is respected after confirmation', () {
    final current = performed('current', 2);
    final previous = performed('previous', 1);
    final s = analyze(current, recent: [previous],
        steps: const {'pulley': 5});
    expect(s.type, ProgressionType.increase);
    expect(s.suggestedWeightKg, 125);
  });

  test('unsafe next stack jump is never fractionalized', () {
    final s = ProgressionEngine.analyze(
      session: performed('current', 2),
      routineTargets: const [target],
      isRirEnabled: false,
      defaultIncrementKg: 2.5,
      exerciseIncrementsKg: const {'pulley': 10},
      recentSessions: [performed('previous', 1)],
    ).single;
    expect(s.reason, ProgressionReason.incrementExceedsSafeStep);
    expect(s.suggestedWeightKg, 120);
  });

  test('canonical kg increments survive kg to lb and back', () {
    const initial = SettingsState(
      defaultIncrement: 2.5,
      exerciseIncrementsKg: {'pulley': 5},
    );
    final saved = SettingsState.fromJson(initial.toJson());
    expect(saved.incrementForExercise('pulley'), 5);
    expect(saved.incrementForExercise('other'), 2.5);

    final lb = saved.copyWith(weightUnit: WeightUnit.lb);
    final displayed = WeightConverter.displayWeight(
      lb.incrementForExercise('pulley'), lb.weightUnit);
    expect(displayed, closeTo(11.0231, 0.001));

    final roundTrip = WeightConverter.toCanonicalKg(displayed, lb.weightUnit);
    expect(roundTrip, closeTo(5, 1e-8));
    final kg = lb.copyWith(weightUnit: WeightUnit.kg);
    expect(kg.incrementForExercise('pulley'), 5);
    expect(kg.defaultIncrement, 2.5);
  });

  test('five pounds is neither stored nor suggested as five kilograms', () {
    final kg = WeightConverter.toCanonicalKg(5, WeightUnit.lb);
    expect(kg, closeTo(2.26796, 0.0001));
    expect(WeightConverter.displayWeight(kg, WeightUnit.lb), closeTo(5, 1e-6));
  });

  test('machine units and preferred choices are isolated and round trip',(){
    final base=Exercise(id:'press',name:'Press',muscleGroup:'Pecho');
    final a=EquipmentIdentity.create(base,'Habitual','A');
    final b=EquipmentIdentity.create(base,'Visita','B');
    final catalog=[base,a,b];
    final original=const GymProfiles().add('Habitual',habitual:true).add('Visita')
      .withMachineUnit(a.id,WeightUnit.lb)
      .withMachineUnit(b.id,WeightUnit.kg)
      .remember('Habitual',{base.id:a.id},catalog)
      .remember('Visita',{base.id:b.id},catalog);
    final restored=GymProfiles.fromJson(original.toJson());
    const settings=SettingsState(weightUnit:WeightUnit.kg);
    expect(restored.settingsFor(a.id,settings).weightUnit,WeightUnit.lb);
    expect(restored.settingsFor(b.id,settings).weightUnit,WeightUnit.kg);
    expect(settings.weightUnit,WeightUnit.kg);
    final canonical=WeightConverter.toCanonicalKg(50,restored.unitFor(a.id,settings.weightUnit));
    expect(WeightConverter.displayWeight(canonical,WeightUnit.lb),closeTo(50,1e-6));
    expect(restored.confirmedPreferences(' habitual ',catalog),{base.id:a.id});
    expect(restored.confirmedPreferences('Visita',catalog),{base.id:b.id});
    expect(restored.confirmedPreferences('Habitual',[base,b]),isEmpty);
    expect(restored.remember('Habitual',{base.id:b.id},catalog).confirmedPreferences('Habitual',catalog),isEmpty);
    final cleared=restored.remember('Habitual',{base.id:''},catalog);
    expect(cleared.confirmedPreferences('Habitual',catalog),isEmpty);
    expect(cleared.confirmedPreferences('Visita',catalog),{base.id:b.id});
    expect(cleared.habitual,'Habitual');
    expect(restored.remove('Visita').machineUnits[b.id],WeightUnit.kg);
    expect(restored.withMachineUnit(a.id,null).unitFor(a.id,WeightUnit.kg),WeightUnit.kg);
    expect(GymProfiles.fromJson({'names':['Habitual'],'habitual':'Habitual'}).machineUnits,isEmpty);
    expect(GymProfiles.fromJson({'machineUnits':{'equipment_v1:bad':'lb',a.id:'invalid'}}).machineUnits,isEmpty);
  });

  test('archiving an identified machine preserves identity, configuration and other preferences',(){
    final base=Exercise(id:'base',name:'Movimiento',muscleGroup:'Pecho');
    final a=EquipmentIdentity.create(base,'A','1');
    final b=EquipmentIdentity.create(base,'B','2');
    final catalog=[base,a,b];
    final original=const GymProfiles().add('A',habitual:true).add('B')
      .withMachineSpec(a.id,const MachineSpec(model:'Original'))
      .withMachineUnit(a.id,WeightUnit.lb)
      .remember('A',{base.id:a.id},catalog).remember('B',{base.id:b.id},catalog);
    final archived=GymProfiles.fromJson(original.withMachineArchived(a.id,true).toJson());
    expect(archived.isArchived(a.id),isTrue);
    expect(archived.isArchived(EquipmentIdentity.nonMass(a,levels:true).id),isTrue);
    expect(archived.isArchived(b.id),isFalse);
    expect(archived.confirmedPreferences('A',catalog),isEmpty);
    expect(archived.confirmedPreferences('B',catalog),{base.id:b.id});
    expect(archived.withMachineUnit(a.id,WeightUnit.kg).isArchived(a.id),isTrue);
    expect(archived.withMachineSpec(a.id,const MachineSpec(model:'Editado')).isArchived(a.id),isTrue);
    expect(archived.add('C').prefer('B').remove('C').isArchived(a.id),isTrue);
    expect(archived.specFor(a.id).model,'Original');
    expect(archived.unitFor(a.id,WeightUnit.kg),WeightUnit.lb);
    expect(archived.withMachineArchived(a.id,false).confirmedPreferences('A',catalog),{base.id:a.id});
    expect(()=>archived.withMachineArchived(base.id,true),throwsArgumentError);
    expect(GymProfiles.fromJson({'names':['A']}).archivedMachineIds,isEmpty);
  });

  test('machine classification has a distinct nonmass identity and reviewed slot choices',(){
    final base=Exercise(id:'press',name:'Press',muscleGroup:'Pecho');
    final alternate=Exercise(id:'fly',name:'Aperturas',muscleGroup:'Pecho');
    final a=EquipmentIdentity.create(base,'Habitual','A'),b=EquipmentIdentity.create(base,'Habitual','B');
    final c=EquipmentIdentity.create(alternate,'Habitual','C');
    final catalog=[base,alternate,a,b,c];
    final profiles=GymProfiles.fromJson(const GymProfiles().withMachineSpec(a.id,
      const MachineSpec(kind:ResistanceKind.hydraulic,measurement:MachineMeasurement.levels,pattern:'Empuje horizontal',notes:'Asiento 2')).toJson());
    final level=profiles.recordingExercise(a);
    expect(EquipmentIdentity.isNonMass(level.id),isTrue);
    expect(EquipmentIdentity.machineId(level.id),a.id);
    expect(EquipmentIdentity.baseId(level.id),base.id);
    expect(level.id,isNot(a.id));
    expect(profiles.specFor(level.id).pattern,'Empuje horizontal');
    expect(profiles.recordingExercise(b).id,b.id);
    final selection=GymSessionSelection(gymName:'Habitual',equipmentBySlot:{0:a.id,1:b.id,2:c.id},
      replacementBySlot:{2:alternate.id},omittedSlots:{3});
    expect(selection.resolve(base,catalog,'slot-0',slot:0).id,a.id);
    expect(selection.resolve(base,catalog,'slot-1',slot:1).id,b.id);
    final substitute=selection.movementFor(base,catalog,2);
    expect(substitute.id,alternate.id);
    expect(selection.resolve(substitute,catalog,'slot-2',slot:2).id,c.id);
    expect(selection.omittedSlots,{3});
    expect(()=>selection.resolve(base,catalog,'invalid',slot:2),throwsStateError);
    expect(profiles.withMachineUnit(a.id,WeightUnit.lb).specFor(a.id).measurement,MachineMeasurement.levels);
  });

  test('old and malformed settings fall back without losing unit', () {
    final old = SettingsState.fromJson(
        {'weightUnit': 'lb', 'defaultIncrement': 2.5});
    expect(old.exerciseIncrementsKg, isEmpty);
    expect(old.weightUnit, WeightUnit.lb);
    final malformed = SettingsState.fromJson({
      'exerciseIncrementsKg': {'a': -3, 'b': '10', 'c': 5.0},
    });
    expect(malformed.exerciseIncrementsKg, {'c': 5});
  });
}
