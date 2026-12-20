import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/database/hive/models/hive_exercise.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/features/exercises/data/exercise_repository.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/core/constants/preset_exercises.dart';
import 'package:core/domain/models/routine.dart';

final exerciseRepositoryProvider = Provider<ExerciseRepository>((ref) {
  final box = Hive.box<HiveExercise>(HiveBoxes.exercises);
  return ExerciseRepository(box);
});

final exerciseListProvider =
    NotifierProvider<ExerciseListNotifier, List<Exercise>>(
  ExerciseListNotifier.new,
);

class ExerciseListNotifier extends Notifier<List<Exercise>> {
  @override
  List<Exercise> build() {
    final repo = ref.read(exerciseRepositoryProvider);
    final existingIds = repo.getAllExercises().map((e) => e.id).toSet();

    final needsSeed = presetExercises.any((p) => !existingIds.contains(p.id));

    if (needsSeed) {
      Future.microtask(ensureSeeded);
      final list = repo.getAllExercises().toList();
      for (final p in presetExercises) {
        if (!existingIds.contains(p.id)) list.add(p);
      }
      return list;
    }
    return repo.getAllExercises();
  }

  Future<void> addExercise(Exercise exercise) async {
    await ref.read(exerciseRepositoryProvider).addExercise(exercise);
    _refreshFromRepository();
  }

  /// Register or reuse a stable, separately comparable equipment variant.
  Future<Exercise> registerEquipment(String exerciseId,String gym,String machine) async {
    final epoch=WorkoutOperationGuard.captureStorageEpoch();
    final repo=ref.read(exerciseRepositoryProvider);
    final base=state.where((e)=>e.id==EquipmentIdentity.baseId(exerciseId)).firstOrNull;
    if(base==null)throw StateError('El ejercicio base ya no está disponible.');
    final profiles=ref.read(gymProfilesProvider);
    final canonicalGym=profiles.canonicalGym(gym);
    final canonicalMachine=profiles.canonicalMachine(canonicalGym,machine,state);
    final variant=EquipmentIdentity.create(base,canonicalGym,canonicalMachine);
    if(profiles.isArchived(variant.id))throw StateError('La máquina está archivada.');
    final existing=repo.getExerciseById(variant.id);
    if(existing!=null){_refreshFromRepository();return existing;}
    await repo.addExercise(variant);
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    if(!ref.mounted)throw StateError('El catálogo cambió.');
    _refreshFromRepository();
    return variant;
  }

  Future<Exercise> createCustomExercise(CustomExerciseDraft draft) async {
    final error = CustomExerciseService.validateDraft(
      draft,
      existingExercises: state,
    );
    if (error != null) throw ArgumentError(error);

    final exercise = CustomExerciseService.create(
      id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
      draft: draft,
    );
    await ref.read(exerciseRepositoryProvider).addExercise(exercise);
    _refreshFromRepository();
    return exercise;
  }

  Future<Exercise> updateCustomExercise(
    Exercise original,
    CustomExerciseDraft draft,
  ) async {
    final error = CustomExerciseService.validateDraft(
      draft,
      existingExercises: state,
      editingExerciseId: original.id,
    );
    if (error != null) throw ArgumentError(error);

    final updated = CustomExerciseService.update(
      original: original,
      draft: draft,
    );
    await ref.read(exerciseRepositoryProvider).updateExercise(updated);
    _refreshFromRepository();
    return updated;
  }

  Future<bool> deleteCustomExercise(
    Exercise exercise, {
    Iterable<Routine> routines = const [],
  }) async {
    if (!CustomExerciseService.isCustom(exercise)) return false;
    if (EquipmentIdentity.variantsFor(exercise.id,state).isNotEmpty ||
        CustomExerciseService.isReferencedByRoutine(exercise.id, routines)) {
      return false;
    }
    await ref.read(exerciseRepositoryProvider).deleteExercise(exercise.id);
    _refreshFromRepository();
    return true;
  }

  Future<void> ensureSeeded() async {
    final repo = ref.read(exerciseRepositoryProvider);
    final existingIds = repo.getAllExercises().map((e) => e.id).toSet();
    var updated = false;

    for (final preset in presetExercises) {
      if (!existingIds.contains(preset.id)) {
        await repo.addExercise(preset);
        updated = true;
      }
    }

    if (updated) _refreshFromRepository();
  }

  void _refreshFromRepository() {
    state = ref.read(exerciseRepositoryProvider).getAllExercises();
  }
}
