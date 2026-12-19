import 'dart:async';

import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:hive/hive.dart';

/// Admission and drain for repositories whose boxes participate in backup.
/// A restore takes the shared storage lock before draining admitted writes.
/// Do not call [run] or [enqueue] recursively from a queued action: each
/// action must contain its own complete storage mutation.
class LocalRestoreWriteGate {
  static final _pending = <Future<void>>{};
  static final _tails = Expando<Future<void>>('local restore write queues');

  /// Immediate single or multi-key storage operation, tracked until completion.
  static Future<T> run<T>(Future<T> Function() write) async {
    WorkoutOperationGuard.requireStorageAvailable();
    final lease = Completer<void>();
    final done = lease.future;
    _pending.add(done);
    try {
      return await write();
    } finally {
      _pending.remove(done);
      lease.complete();
    }
  }

  /// Serialize read-modify-write operations across wrappers of the same box.
  /// Admission happens now, not when an already accepted queue entry starts.
  static Future<T> enqueue<T>(Box box, Future<T> Function() write) =>
      run(() {
        final previous = _tails[box] ?? Future<void>.value();
        final next = previous.then((_) => write());
        _tails[box] = next.then<void>((_) {},
            onError: (Object _, StackTrace __) {});
        return next;
      });

  /// The caller owns the restore lock, so no new writes can be admitted.
  static Future<void> waitForWrites() async {
    await Future.wait<void>(_pending.toList());
  }

  /// Synchronous export must not capture a partly applied admitted mutation.
  static void requireIdle() {
    if (_pending.isNotEmpty) {
      throw StateError('Espera a que terminen los cambios locales antes de exportar.');
    }
  }
}
