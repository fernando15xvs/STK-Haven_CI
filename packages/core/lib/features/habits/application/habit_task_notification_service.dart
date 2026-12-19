import 'package:core/domain/models/habit_task.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';

/// Pure Dart contract for on-device habit notifications.
abstract class HabitTaskNotificationBackend {
  Future<void> initialize();
  Future<bool> requestPermission();
  Future<bool> scheduleNext(
    HabitTask task, {
    DateTime? from,
    bool requestPermissionIfNeeded = true,
  });
  Future<void> cancel(String taskId);
}

/// Optional inventory support. Only the habit notification namespace is
/// inspected; other app notifications belong to other feature adapters.
abstract interface class HabitNotificationInventory {
  Future<void> cancelOrphans(Set<String> retainedTaskIds);
}

/// Keep callers independent of Flutter and the notification plugin.
class HabitTaskNotificationService {
  static HabitTaskNotificationBackend? _backend;
  static Future<void> _tail = Future<void>.value();

  static void installBackend(HabitTaskNotificationBackend? backend) {
    _backend = backend;
  }

  static Future<T> _enqueue<T>(Future<T> Function() action) {
    final next = _tail.then((_) => action());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  static Future<T> _current<T>(Future<T> Function() action) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    return _enqueue(() {
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      return action();
    });
  }

  static Future<void> initialize() =>
      _backend?.initialize() ?? Future<void>.value();

  static Future<bool> requestPermission() =>
      _current(() async => await _backend?.requestPermission() ?? false);

  static Future<bool> scheduleNext(
    HabitTask task, {
    DateTime? from,
    bool requestPermissionIfNeeded = true,
  }) =>
      _current(() async =>
          await _backend?.scheduleNext(
            task,
            from: from,
            requestPermissionIfNeeded: requestPermissionIfNeeded,
          ) ?? false);

  static Future<void> cancel(String taskId) =>
      _current(() async { await _backend?.cancel(taskId); });

  /// One ordered native reconciliation; a pre-restore request cannot finish
  /// after this repair. The restore owner calls this only after durable commit.
  /// Routine startup/resume also sweeps orphan IDs left by a terminated app.
  static Future<void> reconcile({
    required Map<HabitTask, DateTime> Function() readScheduled,
    required Set<String> Function() readTaskIds,
    Set<String> previousTaskIds = const {},
    bool committedRestore = false,
  }) {
    Future<void> repair() async {
      final backend = _backend;
      if (backend == null) return;
      final scheduled = readScheduled();
      final retained = scheduled.keys.map((task) => task.id).toSet();
      final cancellationIds = {...previousTaskIds};
      if (backend is HabitNotificationInventory) {
        // These independent interfaces do not promote to an intersection
        // type in Dart. The checked cast retains the optional contract.
        final inventory = backend as HabitNotificationInventory;
        try {
          await inventory.cancelOrphans(retained);
        } catch (_) {
          cancellationIds.addAll(readTaskIds());
        }
      } else {
        cancellationIds.addAll(readTaskIds());
      }
      for (final id in cancellationIds.difference(retained)) {
        try { await backend.cancel(id); } catch (_) {}
      }
      for (final entry in scheduled.entries) {
        try {
          await backend.cancel(entry.key.id);
          await backend.scheduleNext(entry.key, from: entry.value,
              requestPermissionIfNeeded: false);
        } catch (_) { /* keep the persisted opt-in; retry on resume */ }
      }
    }

    if (committedRestore) {
      if (!WorkoutOperationGuard.restoreInProgress) {
        throw StateError('Se requiere la restauración activa.');
      }
      return _enqueue(repair);
    }
    return _current(repair);
  }
}
