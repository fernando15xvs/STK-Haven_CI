import 'package:core/core/services/core_preferences.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';

/// Opaque capability for one confirmed device replacement.
final class DeviceDataRestoreLease {
  final int _epoch;
  DeviceDataRestoreLease._(this._epoch);
}

/// Keeps a device snapshot and its ownership stable until upload settles.
final class DeviceDataPublicationLease {
  DeviceDataPublicationLease._();
}

/// Device-local association, never part of a backup or a subscription grant.
/// It prevents accidental publication of retained data under another account.
/// It is not a multi-user storage partition or server ACL.
abstract final class DeviceDataOwnership {
  static const key = 'stk_device_data_owner_v1';
  static const pendingRestore = '!pending_restore';
  static Future<void> _tail = Future.value();
  static DeviceDataRestoreLease? _restore;
  static DeviceDataPublicationLease? _publication;
  static bool _claiming = false;
  static bool _associationUncertain = false;

  static bool _current(bool Function() check) {
    try {
      return check();
    } catch (_) {
      return false;
    }
  }

  static Future<T> _serialize<T>(Future<T> Function() operation) {
    final next = _tail.then((_) => operation());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  static Future<String?> owner() async {
    final value = (await CorePreferences.getInstance()).getString(key);
    return value == null || value.isEmpty ? null : value;
  }

  static bool mayPublish(String? owner, String? userId) =>
      userId != null && userId.isNotEmpty && userId != pendingRestore &&
      owner == userId;

  static Future<bool> canPublish(String? userId) async {
    try {
      if (_restore != null || _claiming || _associationUncertain) return false;
      final epoch = WorkoutOperationGuard.captureStorageEpoch();
      final associated = await owner();
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      return _restore == null && !_claiming && !_associationUncertain &&
          mayPublish(associated, userId);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> confirm(String userId, {required bool Function() stillCurrent}) =>
      _serialize(() async {
        if (_restore != null || _publication != null || _claiming ||
            _associationUncertain) return false;
        WorkoutOperationGuard.requireStorageAvailable();
        _claiming = true;
        try {
          final store = await CorePreferences.getInstance();
          final existing = store.getString(key);
          if (userId.isEmpty || userId == pendingRestore || !_current(stillCurrent) ||
              (existing != null && existing.isNotEmpty && existing != userId)) {
            return false;
          }
          _associationUncertain = true;
          if (!await store.setString(key, userId)) return false;
          if (_current(stillCurrent)) {
            _associationUncertain = false;
            return true;
          }
          if (existing != userId && !await store.setString(key, existing ?? '')) {
            throw StateError('No se pudo revertir la asociación local.');
          }
          _associationUncertain = false;
          return false;
        } finally {
          _claiming = false;
        }
      });

  /// Reserve the device dataset before writing the durable review marker.
  /// A second restore or publication cannot replace this reservation.
  static Future<DeviceDataRestoreLease> beginRestore() => _serialize(() async {
    requireRestoreAccess(null);
    final lease = DeviceDataRestoreLease._(
        WorkoutOperationGuard.captureStorageEpoch());
    _restore = lease;
    try {
      final store = await CorePreferences.getInstance();
      if (!await store.setString(key, pendingRestore)) {
        throw StateError('No se pudo proteger la asociación local.');
      }
      _associationUncertain = false;
      return lease;
    } catch (_) {
      _associationUncertain = true;
      _restore = null;
      rethrow;
    }
  });

  /// Core restore/import calls this immediately before taking the storage
  /// lock. Existing local-only callers remain valid when no lease is held.
  static void requireRestoreAccess(DeviceDataRestoreLease? lease) {
    if (_publication != null || _claiming || !identical(_restore, lease)) {
      throw StateError('Hay otra operación de datos en curso.');
    }
    if (lease != null) WorkoutOperationGuard.requireStorageEpoch(lease._epoch);
  }

  static void _requireCompletedRestore(DeviceDataRestoreLease lease) {
    if (!identical(_restore, lease) ||
        WorkoutOperationGuard.captureStorageEpoch() != lease._epoch + 1) {
      throw StateError('La restauración ya no coincide con los datos locales.');
    }
  }

  /// A replacement or rollback has settled locally and may refresh its
  /// providers, even if the final account association or UI step failed.
  /// This is not permission to publish or to mark the restore successful.
  static bool canRefreshSettledRestore(DeviceDataRestoreLease lease) {
    try {
      _requireCompletedRestore(lease);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// After a successful local replacement/import, require explicit review.
  static Future<void> requireReview(DeviceDataRestoreLease lease) =>
      _serialize(() async {
        _requireCompletedRestore(lease);
        final store = await CorePreferences.getInstance();
        if (store.getString(key) != pendingRestore) {
          throw StateError('No se pudo proteger la asociación local.');
        }
        _associationUncertain = true;
        if (!await store.setString(key, '')) {
          throw StateError('No se pudo proteger la asociación local.');
        }
        _associationUncertain = false;
      });

  /// Associate only the exact completed cloud restore, and recheck the
  /// original session even after the asynchronous preference write.
  static Future<void> markRestored(String userId, {
    required DeviceDataRestoreLease lease,
    required bool Function() stillCurrent,
  }) => _serialize(() async {
    _requireCompletedRestore(lease);
    final store = await CorePreferences.getInstance();
    if (userId.isEmpty || userId == pendingRestore ||
        store.getString(key) != pendingRestore || !_current(stillCurrent)) {
      throw StateError('La cuenta cambió durante la restauración.');
    }
    // A failed or throwing preference write can leave the backend uncertain.
    // Publication stays denied in memory until a fresh durable review marker.
    _associationUncertain = true;
    if (!await store.setString(key, userId)) {
      throw StateError('No se pudo asociar la copia restaurada.');
    }
    if (!_current(stillCurrent)) {
      if (!await store.setString(key, pendingRestore)) {
        throw StateError('No se pudo proteger la asociación local.');
      }
      _associationUncertain = false;
      throw StateError('La cuenta cambió durante la restauración.');
    }
    _associationUncertain = false;
  });

  /// Failure/cancellation releases only this runtime lease. The durable
  /// pending marker intentionally remains until a verified replacement.
  static void releaseRestore(DeviceDataRestoreLease lease) {
    if (identical(_restore, lease)) _restore = null;
  }

  static Future<DeviceDataPublicationLease> beginPublication(String userId, {
    required bool Function() stillCurrent,
  }) => _serialize(() async {
    if (_restore != null || _publication != null || _claiming ||
        _associationUncertain || !_current(stillCurrent)) {
      throw StateError('Hay otra operación de datos en curso.');
    }
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final associated = await owner();
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    if (!mayPublish(associated, userId) || !_current(stillCurrent)) {
      throw StateError('La asociación de datos locales cambió.');
    }
    final lease = DeviceDataPublicationLease._();
    _publication = lease;
    return lease;
  });

  static void releasePublication(DeviceDataPublicationLease lease) {
    if (identical(_publication, lease)) _publication = null;
  }
}
