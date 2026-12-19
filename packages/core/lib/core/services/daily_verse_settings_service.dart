import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/features/profile/data/settings_repository.dart';
import 'package:core/features/profile/data/user_experience_profile_repository.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:hive/hive.dart';

/// The stored user preference remains in Core; platform effects belong to Mobile.
abstract class DailyVerseSettingsBackend {
  Future<bool> configure(bool enable);
}

/// Optional non-interactive native repair, separate from permission requests.
abstract interface class DailyVerseReconciliationBackend {
  Future<void> reconcile(bool enabled);
}

abstract final class DailyVerseSettingsService {
  static DailyVerseSettingsBackend? _backend;
  static Future<void> _tail = Future<void>.value();

  static void installBackend(DailyVerseSettingsBackend? backend) {
    _backend = backend;
  }

  static Future<T> _enqueue<T>(Future<T> Function() action) {
    final next = _tail.then((_) => action());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  static Future<bool> configure(bool enabled, {
    Future<void> Function(bool effective)? persist,
  }) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    return _enqueue(() async {
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      final backend = _backend;
      try {
        final effective = await backend?.configure(enabled) ?? false;
        WorkoutOperationGuard.requireStorageEpoch(epoch);
        // Keep the native choice and its Hive write ordered before repair.
        if (persist != null) await persist(effective);
        return effective;
      } catch (_) {
        // Repair partial native effects or a failed local save, unless a
        // restore has taken over and will reconcile from its settled data.
        try {
          WorkoutOperationGuard.requireStorageEpoch(epoch);
          if (backend is DailyVerseReconciliationBackend) {
            await (backend as DailyVerseReconciliationBackend)
                .reconcile(_desiredFromStorage());
          }
        } catch (_) { /* startup/resume will retry */ }
        rethrow;
      }
    });
  }

  static bool _desiredFromStorage() {
    if (!Hive.isBoxOpen(HiveBoxes.metadata)) return false;
    try {
      final box = Hive.box<dynamic>(HiveBoxes.metadata);
      final raw = box.get(SettingsRepository.storageKey);
      // Missing or malformed consent must not schedule a native alert.
      if (raw is! Map || raw['dailyVerseNotifications'] != true) return false;
      // An old backup without a separate experience profile uses the
      // existing legacy migration rule: a saved reminder is an opt-in.
      final profile = UserExperienceProfileRepository(box).getStoredProfile();
      return profile?.faithEnabled ?? true;
    } catch (_) {
      return false;
    }
  }

  /// Repair only committed local consent. No new permission prompt or
  /// modification of Hive preferences during restore/startup/resume.
  static Future<void> reconcileStored({bool committedRestore = false}) async {
    final backend = _backend;
    if (backend is! DailyVerseReconciliationBackend) return;
    // Independent optional interfaces require an explicit checked cast.
    final inventory = backend as DailyVerseReconciliationBackend;
    Future<void> repair() => inventory.reconcile(_desiredFromStorage());
    if (committedRestore) {
      if (!WorkoutOperationGuard.restoreInProgress) {
        throw StateError('Se requiere la restauración activa.');
      }
      await _enqueue(repair);
      return;
    }
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    await _enqueue(() {
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      return repair();
    });
  }
}

/// Legacy Core API used by Settings, retaining the effective bool contract.
Future<bool> configureDailyVerseNotifications(bool enable, {
  Future<void> Function(bool effective)? persist,
}) => DailyVerseSettingsService.configure(enable, persist: persist);
