import 'package:uuid/uuid.dart';
import 'package:core/features/workout/data/active_workout_repository.dart';
import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/database/hive/models/hive_routine.dart';
import 'package:core/features/routines/application/routine_schedule_coordinator.dart';
import 'package:core/features/routines/data/routine_repository.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/programs/application/program_routine_order_policy.dart';

final routineRepositoryProvider = Provider<RoutineRepository>((ref) {
  final box = Hive.box<HiveRoutine>(HiveBoxes.routines);
  return RoutineRepository(box);
});

final routineListProvider =
    NotifierProvider<RoutineListNotifier, List<Routine>>(RoutineListNotifier.new);

class RoutineListNotifier extends Notifier<List<Routine>> {
  @override
  List<Routine> build() {
    return ref.read(routineRepositoryProvider).getAllRoutines();
  }

  Future<void> addRoutine(Routine routine) async {
    await ref.read(routineRepositoryProvider).addRoutine(routine);
    state = ref.read(routineRepositoryProvider).getAllRoutines();
  }

  Future<void> updateRoutine(Routine routine) async {
    await ref.read(routineRepositoryProvider).updateRoutine(routine);
    state = ref.read(routineRepositoryProvider).getAllRoutines();
  }

  Future<void> updateRoutineNotes(String routineId,String notes) async {
    final repo=ref.read(routineRepositoryProvider);
    final changed=await repo.updateFields(routineId,(r)=>r.copyWith(notes:notes));
    if(!changed)throw StateError('La rutina ya no existe.');
    state=repo.getAllRoutines();
  }

  Future<Routine> duplicateRoutine(String id) async {
    final repo=ref.read(routineRepositoryProvider);
    final source=repo.getById(id);
    if(source==null)throw StateError('La rutina ya no existe.');
    final copy=Routine(id:const Uuid().v4(),name:'${source.name} (copia)',
      scheduledDays:List<int>.from(source.scheduledDays),
      exercises:source.exercises.map((e)=>e.copyWith()).toList(),
      createdAt:DateTime.now(),notes:source.notes);
    await addRoutine(copy);
    return copy;
  }

  Future<bool> moveRoutineToDay({required String routineId,
    required int fromDay,required int toDay}) async {
    final repo=ref.read(routineRepositoryProvider);
    final changed=await repo.updateFields(routineId,(r)=>RoutineScheduleCoordinator.moveToDay(
      routine:r,fromDay:fromDay,toDay:toDay));
    state=repo.getAllRoutines();
    return changed;
  }

  Future<void> deleteRoutine(String id) async {
    if(Hive.isBoxOpen(HiveBoxes.activeWorkout) && ActiveWorkoutRepository(Hive.box(HiveBoxes.activeWorkout)).getDraft()?.routineId==id){
      throw StateError('Finaliza o descarta el entrenamiento de esta rutina.');
    }
    final linked = ref.read(trainingProgramRepositoryProvider).getAll()
        .where((program) => ProgramRoutineOrderPolicy.referencesRoutine(program,id));
    if (linked.isNotEmpty) {
      throw StateError('La rutina pertenece a un programa o plantilla.');
    }
    await ref.read(routineRepositoryProvider).deleteRoutine(id);
    state = ref.read(routineRepositoryProvider).getAllRoutines();
  }

  void refresh() {
    state = ref.read(routineRepositoryProvider).getAllRoutines();
  }
}
