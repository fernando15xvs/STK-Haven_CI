import 'package:core/database/hive/hive_boxes.dart';
import 'package:hive/hive.dart';

/// Shared, device-local coordination. Backups exclude the active draft, so
/// a restore and a workout lifecycle operation must never overlap.
class WorkoutOperationGuard {
  static const discardKey = 'pending_workout_discard_v1';
  static const finishKey = 'pending_workout_finish_v1';
  static const launchKey = 'pending_workout_launch_v1';

  static bool _restoreInProgress = false;
  static int _restoreEpoch = 0;
  static bool get restoreInProgress => _restoreInProgress;
  static set restoreInProgress(bool value) {
    if (value && !_restoreInProgress) _restoreEpoch++;
    _restoreInProgress = value;
  }

  static int captureStorageEpoch() {
    requireStorageAvailable();
    return _restoreEpoch;
  }

  /// An asynchronous decision made before a restore must not be replayed
  /// against the replacement dataset, even after the lock was released.
  static void requireStorageEpoch(int expected) {
    requireStorageAvailable();
    if (_restoreEpoch != expected) {
      throw StateError('Los datos cambiaron durante la operación. Vuelve a intentarlo.');
    }
  }
  static bool launchInProgress = false;

  static bool hasIntent(String key) =>
      Hive.isBoxOpen(HiveBoxes.restoreJournal) &&
      Hive.box<dynamic>(HiveBoxes.restoreJournal).containsKey(key);

  static bool get hasPendingWorkout =>
      hasIntent(discardKey) || hasIntent(finishKey) || hasIntent(launchKey);

  static void requireStorageAvailable() {
    if (restoreInProgress || hasIntent('pending_restore_v1')) {
      throw StateError('Hay una restauración de datos en curso.');
    }
  }

  static void requireDraftCreation(String id) {
    if (hasIntent(discardKey) || hasIntent(finishKey)) {
      throw StateError('Hay un entrenamiento pendiente de recuperación.');
    }
    if (launchInProgress || hasIntent(launchKey)) {
      final record = Hive.isBoxOpen(HiveBoxes.restoreJournal)
          ? Hive.box<dynamic>(HiveBoxes.restoreJournal).get(launchKey) : null;
      if (record is! Map || record['id'] != id) {
        throw StateError('Hay otro inicio de entrenamiento en curso.');
      }
    }
  }

  /// A different draft may be installed only by its confirmed replacement
  /// intent. Ordinary create/update/delete APIs keep their old semantics.
  static void requireReplacement(String oldId, String newId) {
    requireStorageAvailable();
    requireDraftCreation(newId);
    final record = Hive.isBoxOpen(HiveBoxes.restoreJournal)
        ? Hive.box<dynamic>(HiveBoxes.restoreJournal).get(launchKey) : null;
    if (record is! Map || record['id'] != newId ||
        record['replacesId'] != oldId || oldId == newId) {
      throw StateError('No existe un reemplazo confirmado para esta sesión.');
    }
  }

  static void requireNoPendingWorkout() {
    if (hasPendingWorkout || launchInProgress) {
      throw StateError('Hay una operación de entrenamiento pendiente.');
    }
  }
}
