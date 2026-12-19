import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/features/exercises/data/exercise_favorites_repository.dart';

final exerciseFavoritesRepositoryProvider = Provider<ExerciseFavoritesRepository>((ref) {
  final box = Hive.box(HiveBoxes.metadata);
  return ExerciseFavoritesRepository(box);
});

final exerciseFavoriteIdsProvider =
    NotifierProvider<ExerciseFavoriteIdsNotifier, Set<String>>(
  ExerciseFavoriteIdsNotifier.new,
);

class ExerciseFavoriteIdsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    return ref.read(exerciseFavoritesRepositoryProvider).getFavoriteIds();
  }

  bool isFavorite(String exerciseId) => state.contains(exerciseId);

  Future<void> toggleFavorite(String exerciseId) =>
      _mutate((repository) => repository.toggleFavorite(exerciseId));

  Future<void> setFavorite(String exerciseId, bool favorite) =>
      _mutate((repository) => repository.setFavorite(exerciseId, favorite));

  Future<void> _mutate(
    Future<void> Function(ExerciseFavoritesRepository) write,
  ) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final repository = ref.read(exerciseFavoritesRepositoryProvider);
    await write(repository);
    if (!ref.mounted) return;
    // The write was admitted before restore, but its old UI continuation
    // must not reinsert a stale state after provider invalidation.
    try { WorkoutOperationGuard.requireStorageEpoch(epoch); }
    on StateError { return; }
    state = Set<String>.unmodifiable(repository.getFavoriteIds());
  }
}
