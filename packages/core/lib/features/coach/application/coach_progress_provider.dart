import 'package:core/features/identity/application/device_data_ownership.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'dart:async';
import 'package:core/core/services/supabase_client_gateway.dart';
import 'package:core/domain/models/coach_client_progress.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/coach/application/coach_progress_snapshot_builder.dart';
import 'package:core/features/coach/application/coach_exercise_progress_snapshot_builder.dart';
import 'package:core/features/coach/data/coach_progress_service.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:riverpod/riverpod.dart';
import 'package:supabase/supabase.dart';

enum CoachProgressOperation {
  idle,
  syncingOwn,
  loadingClient,
}

class CoachProgressState {
  final Map<String, CoachClientProgress> byClientId;
  final CoachProgressOperation operation;
  final String? message;
  final bool isError;
  final bool syncPending;
  final DateTime? lastSuccessfulSync;

  const CoachProgressState({
    this.byClientId = const <String, CoachClientProgress>{},
    this.operation = CoachProgressOperation.idle,
    this.message,
    this.isError = false,
    this.syncPending = false,
    this.lastSuccessfulSync,
  });

  bool get busy => operation != CoachProgressOperation.idle;

  CoachProgressState copyWith({
    Map<String, CoachClientProgress>? byClientId,
    CoachProgressOperation? operation,
    String? message,
    bool clearMessage = false,
    bool? isError,
    bool? syncPending,
    DateTime? lastSuccessfulSync,
  }) {
    return CoachProgressState(
      byClientId: byClientId ?? this.byClientId,
      operation: operation ?? this.operation,
      message: clearMessage ? null : (message ?? this.message),
      isError: isError ?? this.isError,
      syncPending: syncPending ?? this.syncPending,
      lastSuccessfulSync: lastSuccessfulSync ?? this.lastSuccessfulSync,
    );
  }
}

final coachProgressServiceProvider = Provider<CoachProgressService>((ref) {
  return CoachProgressService(CoreSupabaseClient.client);
});

final coachProgressProvider =
    NotifierProvider<CoachProgressNotifier, CoachProgressState>(
  CoachProgressNotifier.new,
);

/// An accepted local snapshot is bound to its original account and dataset.
/// Retrying it later must never recapture authority from a replacement dataset.
class _OwnProgressRequest {
  final String userId;
  final int storageEpoch;
  final int identityRevision;
  final int serial;
  final List<WorkoutSession> history;

  const _OwnProgressRequest({
    required this.userId,
    required this.storageEpoch,
    required this.identityRevision,
    required this.serial,
    required this.history,
  });
}

class CoachProgressNotifier extends Notifier<CoachProgressState> {
  late CoachProgressService _service;
  int _generation = 0;
  int _identityRevision = 0;
  int _requestSerial = 0;
  _OwnProgressRequest? _queuedRequest;
  bool _current(int generation) => ref.mounted && generation == _generation;

  bool _hasAuthority(_OwnProgressRequest request) {
    if (!ref.mounted || request.identityRevision != _identityRevision) {
      return false;
    }
    try {
      WorkoutOperationGuard.requireStorageEpoch(request.storageEpoch);
      final identity = ref.read(appIdentityProvider);
      return ref.mounted && request.identityRevision == _identityRevision &&
          identity.signedIn && identity.userId == request.userId;
    } catch (_) {
      return false;
    }
  }

  @override
  CoachProgressState build() {
    ref.watch(appIdentityProvider.select((value) => (value.signedIn, value.userId)));
    _generation++;
    _identityRevision++;
    _queuedRequest = null;
    ref.onDispose(() {
      _generation++;
      _identityRevision++;
      _queuedRequest = null;
    });
    _service = ref.watch(coachProgressServiceProvider);
    return const CoachProgressState();
  }

  Future<bool> syncOwnProgress(
    Iterable<WorkoutSession> history, {
    bool silent = false,
  }) async {
    if (!ref.mounted) return false;
    try {
      final identity = ref.read(appIdentityProvider);
      final userId = identity.userId;
      if (!identity.signedIn || userId == null || userId.isEmpty) return false;
      final epoch = WorkoutOperationGuard.captureStorageEpoch();
      final frozenHistory = List<WorkoutSession>.unmodifiable(history);
      final request = _OwnProgressRequest(
        userId: userId,
        storageEpoch: epoch,
        identityRevision: _identityRevision,
        serial: ++_requestSerial,
        history: frozenHistory,
      );
      return await _publish(request, silent: silent);
    } catch (_) {
      // Publication is optional; a pending restore or revoked association
      // must never turn a committed local record into a failed save.
      return false;
    }
  }

  Future<bool> _publish(_OwnProgressRequest request, {
    required bool silent,
  }) async {
    if (!_hasAuthority(request) ||
        !await DeviceDataOwnership.canPublish(request.userId) ||
        !_hasAuthority(request) || request.serial != _requestSerial) {
      return false;
    }
    if (state.busy) {
      _queuedRequest = request;
      state = state.copyWith(syncPending: true);
      return false;
    }
    final generation = ++_generation;
    _queuedRequest = null;

    state = state.copyWith(
      operation: CoachProgressOperation.syncingOwn,
      syncPending: false,
      clearMessage: true,
      isError: false,
    );

    DeviceDataPublicationLease? lease;
    try {
      // Keep restore/import and another publication out until the RPC
      // settles, even if the UI/provider has switched accounts meanwhile.
      lease = await DeviceDataOwnership.beginPublication(
        request.userId,
        stillCurrent: () => _current(generation) && _hasAuthority(request),
      );
      if (!_current(generation) || !_hasAuthority(request)) {
        throw StateError('La asociación de datos locales cambió.');
      }
      final snapshot = CoachProgressSnapshotBuilder.fromHistory(request.history);
      final exerciseProgress =
          CoachExerciseProgressSnapshotBuilder.fromHistory(request.history);
      if (!_current(generation) || !_hasAuthority(request)) {
        throw StateError('La asociación de datos locales cambió.');
      }
      await _service.syncOwnProgress(
        snapshot,
        exerciseProgress: exerciseProgress,
      );
      if (!_current(generation) || !_hasAuthority(request)) {
        _publicationFailed(generation, request, silent: silent);
        return false;
      }
      state = state.copyWith(
        operation: CoachProgressOperation.idle,
        lastSuccessfulSync: DateTime.now(),
        syncPending: _queuedRequest != null,
        message: silent ? null : 'Progreso compartido actualizado.',
        clearMessage: silent,
        isError: false,
      );
      return true;
    } on PostgrestException catch (error) {
      _publicationFailed(generation, request,
          silent: silent, message: _databaseMessage(error));
      return false;
    } catch (_) {
      _publicationFailed(generation, request, silent: silent);
      return false;
    } finally {
      if (lease != null) DeviceDataOwnership.releasePublication(lease);
      if (_current(generation)) _scheduleQueued();
    }
  }

  void _publicationFailed(int generation, _OwnProgressRequest request, {
    required bool silent,
    String message = 'No se pudo actualizar el progreso compartido.',
  }) {
    if (!_current(generation)) return;
    final valid = _hasAuthority(request);
    if (!_current(generation)) return;
    state = state.copyWith(
      operation: CoachProgressOperation.idle,
      message: valid && !silent ? message : null,
      clearMessage: silent || !valid,
      isError: valid && !silent,
      syncPending: valid || _queuedRequest != null,
    );
  }

  Future<CoachClientProgress?> loadClientProgress(String clientUserId) async {
    if (clientUserId.trim().isEmpty) return null;
    if (!ref.read(appIdentityProvider).signedIn) return null;
    if (state.busy) return null;
    final generation = ++_generation;
    final remaining = Map<String, CoachClientProgress>.from(state.byClientId)
      ..remove(clientUserId);
    state = state.copyWith(
      byClientId: Map.unmodifiable(remaining),
      operation: CoachProgressOperation.loadingClient,
      clearMessage: true,
      isError: false,
    );

    try {
      final progress = await _service.getClientProgress(clientUserId);
      if (!_current(generation)) return null;
      if (progress.clientUserId != null && progress.clientUserId != clientUserId) {
        throw const FormatException('Client progress identity mismatch');
      }
      final next = Map<String, CoachClientProgress>.from(state.byClientId)
        ..[clientUserId] = progress;
      state = state.copyWith(
        byClientId: Map.unmodifiable(next),
        operation: CoachProgressOperation.idle,
        isError: false,
      );
      return progress;
    } on PostgrestException catch (error) {
      if (!_current(generation)) return null;
      _fail(_databaseMessage(error));
      return null;
    } catch (_) {
      if (!_current(generation)) return null;
      _fail('No se pudo cargar el progreso compartido.');
      return null;
    } finally {
      if (_current(generation)) _scheduleQueued();
    }
  }

  void clearClient(String clientUserId) {
    // Revocation must also discard any in-flight protected response.
    final cancelRead = state.operation == CoachProgressOperation.loadingClient;
    if (cancelRead) _generation++;
    final next = Map<String, CoachClientProgress>.from(state.byClientId)
      ..remove(clientUserId);
    state = state.copyWith(
      byClientId: Map.unmodifiable(next),
      operation: cancelRead ? CoachProgressOperation.idle : state.operation,
    );
    if (cancelRead) _scheduleQueued();
  }

  void _scheduleQueued() {
    if (_queuedRequest == null) return;
    final generation = _generation;
    scheduleMicrotask(() {
      if (!_current(generation) || state.busy) return;
      final latest = _queuedRequest;
      if (latest == null) return;
      _queuedRequest = null;
      // Do not call the public entry point: that would acquire a new epoch
      // for old history and could disclose data from a previous restore.
      state = state.copyWith(syncPending: false);
      if (!_hasAuthority(latest) || latest.serial != _requestSerial) return;
      unawaited(_publish(latest, silent: true));
    });
  }

  void _fail(String message) {
    state = state.copyWith(
      operation: CoachProgressOperation.idle,
      message: message,
      isError: true,
    );
  }

  String _databaseMessage(PostgrestException error) {
    final raw = error.message.toLowerCase();
    if (raw.contains('progress permission required')) {
      return 'El cliente no concedió permiso para ver su progreso.';
    }
    if (raw.contains('permanent authenticated account required')) {
      return 'Se necesita una cuenta permanente.';
    }
    return 'Progreso compartido aún no está disponible en el backend activo.';
  }
}
