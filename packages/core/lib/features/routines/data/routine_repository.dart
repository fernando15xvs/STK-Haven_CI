import 'package:core/core/services/local_restore_write_gate.dart';
import 'package:hive/hive.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/database/hive/models/hive_routine.dart';

class RoutineRepository {
  final Box<HiveRoutine> _box;
  RoutineRepository(this._box);

  Future<T> _enqueue<T>(Future<T> Function() action) =>
      LocalRestoreWriteGate.enqueue(_box, action);

  Routine? getById(String id){
    final value=_box.get(id);
    return value==null?null:_fromHive(value);
  }

  Future<void> addRoutine(Routine routine) => _enqueue(()=>_box.put(routine.id,_toHive(routine)));

  Future<void> updateRoutine(Routine routine,{bool preserveExistingNotes=true}) =>
    _enqueue(() async {
      final existing=_box.get(routine.id);
      var value=routine;
      if(preserveExistingNotes&&!routine.notesWereProvided&&existing!=null){
        value=routine.copyWith(notes:existing.notes);
      }
      await _box.put(value.id,_toHive(value));
    });

  /// Field-level mutations read the latest row inside the same write lease.
  Future<bool> updateFields(String id,Routine Function(Routine) change)=>_enqueue(() async {
    final current=getById(id);
    if(current==null)return false;
    final next=change(current);
    if(next.id!=id)throw ArgumentError('Identificador de rutina incorrecto.');
    if(identical(next,current))return false;
    await _box.put(id,_toHive(next));
    return true;
  });

  Future<void> deleteRoutine(String id)=>_enqueue(()=>_box.delete(id));

  List<Routine> getAllRoutines() {
    return _box.values.map(_fromHive).toList();
  }

  HiveRoutine _toHive(Routine model) => HiveRoutine(
        id: model.id,
        name: model.name,
        scheduledDays: model.scheduledDays,
        createdAt: model.createdAt,
        notes: model.notes,
        exercises: model.exercises
            .map(
              (e) => HiveRoutineExercise(
                technicalNotes: e.technicalNotes,
                seriesModes: {for (final entry in e.seriesModes.entries) entry.key: entry.value.name},
                exerciseId: e.exerciseId,
                order: e.order,
                targetSets: e.targetSets,
                targetRepsMin: e.targetRepsMin,
                targetRepsMax: e.targetRepsMax,
                restSeconds: e.restSeconds,
                warmupSets: e.warmupSets,
                approachSets: e.approachSets,
                warmupRestSeconds: e.warmupRestSeconds,
                approachRestSeconds: e.approachRestSeconds,
                unilateral: e.unilateral,
                unilateralTarget: e.unilateralTarget.name,
                preparationUnilateral: e.preparationUnilateral,
                sameWeightForBothSides:e.sameWeightForBothSides,
                unilateralSideRestSeconds: e.unilateralSideRestSeconds,
                preferredUnilateralStartSide:
                    e.preferredUnilateralStartSide?.name,
                supersetGroupId: e.supersetGroupId,
                phase: e.phase.name,
              ),
            )
            .toList(),
      );

  Routine _fromHive(HiveRoutine h) => Routine(
        id: h.id,
        name: h.name,
        scheduledDays: h.scheduledDays,
        createdAt: h.createdAt,
        notes: h.notes,
        exercises: h.exercises
            .map(
              (e) => RoutineExercise(
                technicalNotes: e.technicalNotes,
                seriesModes: {
                  for (final entry in (e.seriesModes ?? const <String,String>{}).entries)
                    if (SeriesRecordingMode.parse(entry.value) != null)
                      entry.key: SeriesRecordingMode.parse(entry.value)!,
                },
                exerciseId: e.exerciseId,
                order: e.order,
                targetSets: e.targetSets,
                targetRepsMin: e.targetRepsMin,
                targetRepsMax: e.targetRepsMax,
                restSeconds: e.restSeconds,
                warmupSets: e.warmupSets,
                approachSets: e.approachSets,
                warmupRestSeconds: e.warmupRestSeconds,
                approachRestSeconds: e.approachRestSeconds,
                unilateral: e.unilateral,
                unilateralTarget: UnilateralTarget.values.firstWhere(
                  (target) => target.name == e.unilateralTarget,
                  orElse: () => UnilateralTarget.other,
                ),
                preparationUnilateral: e.preparationUnilateral,
                sameWeightForBothSides:e.sameWeightForBothSides,
                unilateralSideRestSeconds: e.unilateralSideRestSeconds,
                preferredUnilateralStartSide:
                    e.preferredUnilateralStartSide == null
                        ? null
                        : PreferredWorkoutSide.values.firstWhere(
                            (side) =>
                                side.name == e.preferredUnilateralStartSide,
                            orElse: () => PreferredWorkoutSide.automatic,
                          ),
                supersetGroupId: e.supersetGroupId,
                phase: RoutineExercisePhase.values.firstWhere(
                  (phase) => phase.name == e.phase,
                  orElse: () => RoutineExercisePhase.main,
                ),
              ),
            )
            .toList(),
      );
}
