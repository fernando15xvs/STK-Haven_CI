import 'package:core/core/services/local_restore_write_gate.dart';
import 'package:hive/hive.dart';

class ExerciseFavoritesRepository {
  static const String storageKey = 'favorite_exercise_ids';

  final Box<dynamic> _box;

  ExerciseFavoritesRepository(this._box);

  Set<String> getFavoriteIds() {
    final raw = _box.get(storageKey);
    if (raw is! Iterable) return <String>{};

    return raw
        .whereType<String>()
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  List<String> _normalized(Set<String> ids) => ids
      .map((id) => id.trim())
      .where((id) => id.isNotEmpty)
      .toSet()
      .toList(growable: false)..sort();

  Future<void> saveFavoriteIds(Set<String> ids) {
    final normalized = _normalized(ids);
    return LocalRestoreWriteGate.enqueue(_box,
        () => _box.put(storageKey, normalized));
  }

  /// Read and mutate within the same per-box admission queue. Independent
  /// callers adding different IDs cannot overwrite each other's changes.
  Future<void> toggleFavorite(String exerciseId) => _mutate(exerciseId, null);

  Future<void> setFavorite(String exerciseId, bool favorite) =>
      _mutate(exerciseId, favorite);

  Future<void> _mutate(String exerciseId, bool? favorite) async {
    final id = exerciseId.trim();
    if (id.isEmpty) return;
    await LocalRestoreWriteGate.enqueue(_box, () async {
      final ids = getFavoriteIds();
      if (favorite ?? !ids.contains(id)) {
        ids.add(id);
      } else {
        ids.remove(id);
      }
      await _box.put(storageKey, _normalized(ids));
    });
  }
}
