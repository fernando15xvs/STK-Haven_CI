import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/features/exercises/data/exercise_personal_settings_repository.dart';

final exercisePersonalSettingsRepositoryProvider =
    Provider<ExercisePersonalSettingsRepository>((ref) {
  final box = Hive.box(HiveBoxes.metadata);
  return ExercisePersonalSettingsRepository(box);
});

final exercisePersonalSettingsProvider = NotifierProvider<
    ExercisePersonalSettingsNotifier,
    Map<String, ExercisePersonalSettings>>(
  ExercisePersonalSettingsNotifier.new,
);

class ExercisePersonalSettingsNotifier
    extends Notifier<Map<String, ExercisePersonalSettings>> {
  @override
  Map<String, ExercisePersonalSettings> build() {
    return ref.read(exercisePersonalSettingsRepositoryProvider).getAll();
  }

  ExercisePersonalSettings settingsFor(String exerciseId) {
    return state[exerciseId.trim()] ?? const ExercisePersonalSettings();
  }

  Future<void> save({
    required String exerciseId,
    required int warmupSets,
    required int approachSets,
    required String technicalNotes,
  }) async {
    final id = exerciseId.trim();
    if (id.isEmpty) return;

    final settings = ExercisePersonalSettings(
      warmupSets: warmupSets.clamp(0, 5),
      approachSets: approachSets.clamp(0, 5),
      technicalNotes: technicalNotes.trim(),
    );
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final repository = ref.read(exercisePersonalSettingsRepositoryProvider);
    await repository.save(id, settings);
    _refreshIfCurrent(repository, epoch);
  }

  Future<void> remove(String exerciseId) async {
    final id = exerciseId.trim();
    if (id.isEmpty) return;
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final repository = ref.read(exercisePersonalSettingsRepositoryProvider);
    await repository.remove(id);
    _refreshIfCurrent(repository, epoch);
  }

  void _refreshIfCurrent(
      ExercisePersonalSettingsRepository repository, int epoch) {
    if (!ref.mounted) return;
    try { WorkoutOperationGuard.requireStorageEpoch(epoch); }
    on StateError { return; }
    state = repository.getAll();
  }

  void refresh() {
    state = ref.read(exercisePersonalSettingsRepositoryProvider).getAll();
  }
}
