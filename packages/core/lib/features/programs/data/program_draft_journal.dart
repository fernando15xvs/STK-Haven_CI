import 'package:hive/hive.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/database/hive/models/hive_routine.dart';
import 'package:core/database/hive/models/hive_workout_session.dart';
import 'package:core/features/programs/data/training_program_repository.dart';
import 'package:core/features/programs/application/program_routine_order_policy.dart';
import 'package:core/features/workout/data/active_workout_repository.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';

/// Device-only intent. Before any new routine write, record the exact new
/// IDs. On restart the authoritative program shadow determines which writes
/// committed. Never remove existing routines or a recorded workout's source.
class ProgramDraftJournal {
  static const key='pending_program_draft_v1';
  static bool _busy=false;
  final Box<dynamic> _box;
  ProgramDraftJournal._(this._box);

  static void requireIdle(){
    if(_busy || (Hive.isBoxOpen(HiveBoxes.restoreJournal)&&
        Hive.box<dynamic>(HiveBoxes.restoreJournal).containsKey(key))){
      throw StateError('Termina el guardado del programa o reinicia STK Haven antes de crear una copia.');
    }
  }

  static Future<ProgramDraftJournal> begin(Iterable<String> ids) async {
    WorkoutOperationGuard.requireStorageAvailable();
    requireIdle();
    _busy=true;
    try{
      final box=await Hive.openBox<dynamic>(HiveBoxes.restoreJournal);
      if(box.containsKey(key)||box.containsKey('pending_restore_v1'))throw StateError('Hay una recuperación pendiente.');
      final values=ids.toSet().toList();
      if(values.isEmpty||values.any((id)=>id.isEmpty||Hive.box<HiveRoutine>(HiveBoxes.routines).containsKey(id))){
        throw StateError('Identificadores de borrador inválidos.');
      }
      await box.put(key,values);
      await box.flush();
      return ProgramDraftJournal._(box);
    }catch(_){_busy=false;rethrow;}
  }

  static Future<void> flushRoutines()=>Hive.box<HiveRoutine>(HiveBoxes.routines).flush();

  Future<void> finish() async {
    await Hive.box<dynamic>(HiveBoxes.metadata).flush();
    await _box.delete(key);
    await _box.flush();
  }

  void release(){_busy=false;}

  Future<void> recover() async {
    final raw=_box.get(key);
    if(raw==null)return;
    if(raw is! List||raw.any((id)=>id is! String||id.isEmpty)){
      throw StateError('Registro de recuperación de programa inválido.');
    }
    final programs=TrainingProgramRepository.fromHive().getAll();
    final history=Hive.isBoxOpen(HiveBoxes.history)
      ? Hive.box<HiveWorkoutSession>(HiveBoxes.history).values.map((w)=>w.routineId).toSet()
      : <String?>{};
    final active=Hive.isBoxOpen(HiveBoxes.activeWorkout)
      ? ActiveWorkoutRepository(Hive.box(HiveBoxes.activeWorkout)).getDraft()?.routineId:null;
    final routines=Hive.box<HiveRoutine>(HiveBoxes.routines);
    for(final id in raw.cast<String>()){
      if(id==active||history.contains(id)||programs.any((p)=>ProgramRoutineOrderPolicy.referencesRoutine(p,id)))continue;
      await routines.delete(id);
    }
    await routines.flush();
    await finish();
  }

  static Future<void> recoverOnStartup() async {
    final box=Hive.box<dynamic>(HiveBoxes.restoreJournal);
    if(!box.containsKey(key))return;
    final journal=ProgramDraftJournal._(box);
    await journal.recover();
  }
}
