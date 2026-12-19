import 'package:core/features/workout/data/workout_operation_guard.dart';

/// Platform adapter for the optional end-of-focus notification. Core owns
/// the deadline, while the mobile platform owns permissions and delivery.
abstract interface class FocusTimerNotificationBackend {
  Future<bool> requestPermission();
  Future<void> schedule(DateTime deadline);
  Future<void> cancel();
}

abstract final class FocusTimerNotificationService {
  static FocusTimerNotificationBackend? _backend;
  static Future<void> _tail = Future<void>.value();

  static void installBackend(FocusTimerNotificationBackend? backend) =>
      _backend = backend;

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

  static Future<bool> requestPermission() async {
    try { return await _current(() async => await _backend?.requestPermission() ?? false); }
    catch (_) { return false; }
  }

  static Future<void> schedule(DateTime deadline) async {
    try { await _current(() async { await _backend?.schedule(deadline); }); }
    catch (_) { /* optional native alert */ }
  }

  static Future<void> cancel() async {
    try { await _current(() async { await _backend?.cancel(); }); }
    catch (_) { /* optional native alert */ }
  }

  /// Cancel and replace as a single native operation, not two independent
  /// requests which could straddle a restore. Null means no active deadline.
  static Future<void> reconcile(DateTime? Function() readDeadline, {bool committedRestore = false}) async {
    Future<void> repair() async {
      final backend = _backend;
      if (backend == null) return;
      final deadline = readDeadline();
      await backend.cancel();
      if (deadline != null && deadline.isAfter(DateTime.now())) {
        await backend.schedule(deadline);
      }
    }
    try {
      if (committedRestore) {
        if (!WorkoutOperationGuard.restoreInProgress) return;
        await _enqueue(repair);
      } else {
        await _current(repair);
      }
    } catch (_) { /* timer stays usable; retry native repair on resume */ }
  }
}
