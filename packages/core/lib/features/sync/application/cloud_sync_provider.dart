import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/features/sync/application/cloud_backup_allowance_provider.dart';
import 'package:core/features/identity/application/device_data_ownership.dart';
import 'package:core/core/services/supabase_client_gateway.dart';
import 'dart:convert';

import 'package:riverpod/riverpod.dart';
import 'package:supabase/supabase.dart';

import 'package:core/core/services/backup_activity_service.dart';
import 'package:core/core/services/backup_service.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/exercises/application/providers/exercise_favorites_provider.dart';
import 'package:core/features/exercises/application/providers/exercise_personal_settings_provider.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:core/features/faith/application/reflection_journal_provider.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:core/features/habits/application/habit_study_timer_provider.dart';
import 'package:core/features/habits/application/habit_tasks_provider.dart';
import 'package:core/features/habits/application/study_plan_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/profile/application/gamification_provider.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:core/features/programs/data/training_program_repository.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/progress/application/body_measurement_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/workout/application/providers/personal_record_provider.dart';

enum CloudSyncOperation { idle, signingIn, signingUp, uploading, downloading }

class CloudSyncState {
  final bool signedIn;
  final String? email;
  final DateTime? remoteUpdatedAt;
  final CloudSyncOperation operation;
  final String? message;
  final bool isError;

  const CloudSyncState({
    this.signedIn = false,
    this.email,
    this.remoteUpdatedAt,
    this.operation = CloudSyncOperation.idle,
    this.message,
    this.isError = false,
  });

  bool get busy => operation != CloudSyncOperation.idle;

  CloudSyncState copyWith({
    bool? signedIn,
    String? email,
    bool clearEmail = false,
    DateTime? remoteUpdatedAt,
    bool clearRemoteUpdatedAt = false,
    CloudSyncOperation? operation,
    String? message,
    bool clearMessage = false,
    bool? isError,
  }) {
    return CloudSyncState(
      signedIn: signedIn ?? this.signedIn,
      email: clearEmail ? null : (email ?? this.email),
      remoteUpdatedAt: clearRemoteUpdatedAt
          ? null
          : (remoteUpdatedAt ?? this.remoteUpdatedAt),
      operation: operation ?? this.operation,
      message: clearMessage ? null : (message ?? this.message),
      isError: isError ?? this.isError,
    );
  }
}

final cloudSyncProvider = NotifierProvider<CloudSyncNotifier, CloudSyncState>(
  CloudSyncNotifier.new,
);

class CloudSyncNotifier extends Notifier<CloudSyncState> {
  static const _table = 'stk_haven_cloud_backups';
  final BackupService _backupService = BackupService();

  SupabaseClient get _client => CoreSupabaseClient.client;

  // UID alone is insufficient: the same account can sign out and return
  // under a different token while a download or Hive write is in flight.
  bool _sameCloudSession(String userId, String? token) {
    final identity = ref.read(appIdentityProvider);
    return token != null &&
        token.isNotEmpty &&
        identity.signedIn &&
        identity.userId == userId &&
        _client.auth.currentUser?.id == userId &&
        _client.auth.currentSession?.accessToken == token;
  }

  @override
  CloudSyncState build() {
    final identity = ref.read(appIdentityProvider);

    ref.listen(appIdentityProvider, (previous, next) {
      final sessionChanged =
          previous?.signedIn != next.signedIn ||
          previous?.sessionKind != next.sessionKind ||
          previous?.userId != next.userId ||
          previous?.email != next.email;
      if (!sessionChanged) return;

      state = state.copyWith(
        signedIn: next.signedIn,
        email: next.email,
        clearEmail: next.email == null,
        // Metadata fetched for the previous UID cannot remain visible.
        clearRemoteUpdatedAt: true,
        clearMessage:true,
        isError:false,
      );
      if(next.signedIn)Future.microtask(refreshRemoteMetadata);
    });

    Future.microtask(refreshRemoteMetadata);
    return CloudSyncState(
      signedIn: identity.signedIn,
      email: identity.email,
    );
  }

  Future<void> signIn({required String email, required String password}) async {
    if (state.busy) return;
    state = state.copyWith(
      operation: CloudSyncOperation.signingIn,
      clearMessage: true,
      isError: false,
    );

    final ok = await ref.read(appIdentityProvider.notifier).signIn(
          email: email,
          password: password,
        );
    final identity = ref.read(appIdentityProvider);
    if (!ok || !identity.signedIn) {
      _fail(identity.message ?? 'No se pudo iniciar sesión.');
      return;
    }

    state = CloudSyncState(
      signedIn: true,
      email: identity.email,
      message: 'Sesión de STK Haven iniciada.',
    );
    await refreshRemoteMetadata();
  }

  Future<void> signUp({required String email, required String password}) async {
    if (state.busy) return;
    state = state.copyWith(
      operation: CloudSyncOperation.signingUp,
      clearMessage: true,
      isError: false,
    );

    final ok = await ref.read(appIdentityProvider.notifier).signUp(
          email: email,
          password: password,
        );
    final identity = ref.read(appIdentityProvider);
    if (!ok) {
      _fail(identity.message ?? 'No se pudo crear la cuenta.');
      return;
    }

    state = CloudSyncState(
      signedIn: identity.signedIn,
      email: identity.email,
      message: identity.message,
    );
    if (identity.signedIn) {
      await refreshRemoteMetadata();
    }
  }

  Future<void> signOut() async {
    if (state.busy) return;
    await ref.read(appIdentityProvider.notifier).signOut();
    if (ref.read(appIdentityProvider).signedIn) {
      _fail('No se pudo cerrar la sesión. Vuelve a intentarlo.');
      return;
    }
    ref.read(settingsProvider.notifier).setCloudSyncEnabled(false);
    state = const CloudSyncState(message: 'Sesión cerrada.');
  }

  Future<void> refreshRemoteMetadata() async {
    // A background refresh must never unlock the upload/restore UI.
    if (state.busy) return;
    final identity = ref.read(appIdentityProvider);
    final token = _client.auth.currentSession?.accessToken;
    if (identity.userId == null ||
        !_sameCloudSession(identity.userId!, token)) return;
    try {
      final row = await _client
          .from(_table)
          .select('updated_at')
          .eq('user_id', identity.userId!)
          .maybeSingle();
      // A sign-out, another UID, or a competing operation may have started
      // while the query awaited the network. Drop the stale result entirely.
      if (!_sameCloudSession(identity.userId!, token) || state.busy) return;
      final updatedRaw = row?['updated_at']?.toString();
      state = state.copyWith(
        signedIn: true,
        email: identity.email,
        remoteUpdatedAt:
            updatedRaw == null ? null : DateTime.tryParse(updatedRaw)?.toLocal(),
        clearRemoteUpdatedAt: updatedRaw == null,
      );
    } catch (_) {
      // Metadata refresh is best-effort. Explicit upload/download surfaces errors.
    }
  }

  Future<bool> uploadCurrentDevice() async {
    final identity = ref.read(appIdentityProvider);
    if (!identity.signedIn || identity.userId == null) {
      _fail('Inicia sesión antes de subir una copia.');
      return false;
    }
    if (state.busy) return false;
    final userId = identity.userId!;
    final token = _client.auth.currentSession?.accessToken;
    if (!_sameCloudSession(userId, token)) {
      _fail('La sesión cambió. Inicia sesión de nuevo para subir la copia.');
      return false;
    }

    state = state.copyWith(
      operation: CloudSyncOperation.uploading,
      clearMessage: true,
      isError: false,
    );
    DeviceDataPublicationLease? publication;
    try {
      if(!await DeviceDataOwnership.canPublish(userId)){
        _fail('Revisa la asociación de los datos locales desde Cuenta STK Haven antes de subirlos.');return false;
      }
      publication = await DeviceDataOwnership.beginPublication(
        userId, stillCurrent: () => _sameCloudSession(userId, token),
      );
      await ref.read(settingsProvider.notifier).flushPendingWrites();
      final backupString = _backupService.createBackup();
      final decoded = jsonDecode(backupString);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Backup local inválido.');
      }

      if (!await DeviceDataOwnership.canPublish(userId) || !_sameCloudSession(userId, token)) {
        _fail('La cuenta cambió antes de subir la copia.');
        return false;
      }
      final now = DateTime.now().toUtc();
      await _client.from(_table).upsert({
        'user_id': userId,
        'backup_payload': decoded,
        'schema_version': BackupService.currentBackupSchemaVersion,
        'updated_at': now.toIso8601String(),
      });
      if (!_sameCloudSession(userId, token)) {
        _fail('La cuenta cambió durante la subida. Comprueba la copia antes de continuar.');
        return false;
      }
      ref.read(settingsProvider.notifier).setCloudSyncEnabled(true);
      ref.invalidate(cloudBackupAllowanceProvider);
      state = state.copyWith(
        signedIn: true,
        email: identity.email,
        remoteUpdatedAt: now.toLocal(),
        operation: CloudSyncOperation.idle,
        message: 'Copia de este dispositivo guardada en la nube.',
        isError: false,
      );
      return true;
    } on PostgrestException catch(error){
      ref.invalidate(cloudBackupAllowanceProvider);
      _fail(switch(error.message){
        'STK_BACKUP_QUOTA_EXCEEDED'=>'Alcanzaste el límite de subidas de tu cuenta. Puedes descargar tu última copia.',
        'STK_BACKUP_SIZE_EXCEEDED'=>'La copia supera el tamaño permitido. Tus datos siguen en el dispositivo.',
        'STK_BACKUP_ACCESS_REQUIRED'=>'Tu cuenta no tiene una autorización activa para subir copias.',
        _=>'No se pudo subir la copia. Verifica tu conexión.',
      });
      return false;
    } catch (_) {
      _fail('No se pudo subir la copia. Verifica internet y configuración de Supabase.');
      return false;
    } finally {
      if (publication != null) DeviceDataOwnership.releasePublication(publication);
    }
  }

  Future<bool> restoreFromCloud({Future<bool> Function(Map<String, dynamic> data)? confirmPreview}) async {
    // Guard the service as well as its UI: no caller may restore over a workout.
    if (ref.read(activeWorkoutProvider).session != null) {
      _fail('Finaliza o descarta el entrenamiento actual antes de restaurar.');
      return false;
    }
    final identity = ref.read(appIdentityProvider);
    if (!identity.signedIn || identity.userId == null) {
      _fail('Inicia sesión antes de restaurar desde la nube.');
      return false;
    }
    if (state.busy) return false;
    final userId = identity.userId!;
    final token = _client.auth.currentSession?.accessToken;
    if (!_sameCloudSession(userId, token)) {
      _fail('La sesión cambió. Inicia sesión de nuevo para restaurar.');
      return false;
    }

    state = state.copyWith(
      operation: CloudSyncOperation.downloading,
      clearMessage: true,
      isError: false,
    );
    DeviceDataRestoreLease? ownershipLease;
    var refreshed = false;
    try {
      final previewEpoch = WorkoutOperationGuard.captureStorageEpoch();
      final row = await _client
          .from(_table)
          .select('backup_payload, updated_at')
          .eq('user_id', userId)
          .maybeSingle();
      if (!_sameCloudSession(userId, token)) {
        _fail('La sesión cambió durante la descarga. No se restauró la copia.');
        return false;
      }
      if (row == null || row['backup_payload'] == null) {
        _fail('Todavía no existe una copia en la nube para esta cuenta.');
        return false;
      }

      final backupString = jsonEncode(row['backup_payload']);
      final validation = _backupService.validateBackup(backupString);
      if (!validation.isValid || validation.parsedData == null) {
        _fail(validation.errorMessage ?? 'La copia remota no es válida.');
        return false;
      }

      // Preview the exact validated payload, never re-download after approval.
      if (confirmPreview == null || !await confirmPreview(validation.parsedData!)) {
        state = state.copyWith(operation: CloudSyncOperation.idle);
        return false;
      }

      // Network downloads can take time. A sign-out or account switch must
      // never restore the previous account's backup into a new session.
      final currentIdentity = ref.read(appIdentityProvider);
      if (!currentIdentity.signedIn ||
          currentIdentity.userId != userId ||
          !_sameCloudSession(userId, token)) {
        _fail('La cuenta cambió durante la descarga. No se restauró la copia.');
        return false;
      }
      if (ref.read(activeWorkoutProvider).session != null) {
        _fail('Hay un entrenamiento en curso. No se restauró la copia.');
        return false;
      }
      await ref.read(settingsProvider.notifier).flushPendingWrites();
      WorkoutOperationGuard.requireStorageEpoch(previewEpoch);
      final lease = await DeviceDataOwnership.beginRestore();
      ownershipLease = lease;
      await _backupService.restoreBackup(
        validation.parsedData!,
        schemaVersion:
            validation.schemaVersion ?? BackupService.currentBackupSchemaVersion,
        ownershipLease: lease,
        allowCommit: () =>
            _sameCloudSession(userId, token) &&
            ref.read(activeWorkoutProvider).session == null,
      );
      if (!_sameCloudSession(userId, token)) {
        _fail('La cuenta cambió durante la restauración. Revisa los datos locales antes de compartirlos.');
        return false;
      }
      await TrainingProgramRepository.fromHive().hydrateFromBackupMetadata();
      await BackupActivityService.markRestored(source: 'nube');
      _invalidateRestoredState();
      refreshed = true;
      if(!_sameCloudSession(userId,token))throw StateError('La cuenta cambió.');
      await DeviceDataOwnership.markRestored(userId,
        lease: lease, stillCurrent: () => _sameCloudSession(userId, token),
      );
      if(!_sameCloudSession(userId,token))throw StateError('La cuenta cambió.');

      final updatedRaw = row['updated_at']?.toString();
      ref.read(settingsProvider.notifier).setCloudSyncEnabled(true);
      state = state.copyWith(
        signedIn: true,
        email: identity.email,
        remoteUpdatedAt:
            updatedRaw == null ? null : DateTime.tryParse(updatedRaw)?.toLocal(),
        operation: CloudSyncOperation.idle,
        message: 'Copia de la nube restaurada en este dispositivo.',
        isError: false,
      );
      return true;
    } catch (_) {
      _fail('No se pudo completar la restauración. Comprueba tus datos locales antes de reintentarlo.');
      return false;
    } finally {
      if (ownershipLease != null) {
        if (!refreshed && ref.mounted &&
            DeviceDataOwnership.canRefreshSettledRestore(ownershipLease)) {
          try { _invalidateRestoredState(); } catch (_) {}
        }
        DeviceDataOwnership.releaseRestore(ownershipLease);
      }
    }
  }

  void _invalidateRestoredState() => ref.read(restoredDataInvalidatorProvider)();

  void _fail(String message) {
    state = state.copyWith(
      operation: CloudSyncOperation.idle,
      message: message,
      isError: true,
    );
  }

}

/// One invalidation contract for local, legacy and cloud restores.
final restoredDataInvalidatorProvider = Provider<void Function()>((ref) => () {
  ref.invalidate(settingsProvider);
  ref.invalidate(reflectionJournalProvider);
  ref.invalidate(userExperienceProfileProvider);
  ref.invalidate(habitTasksProvider);
  ref.invalidate(habitStudyTimerProvider);
  ref.invalidate(studyPlanEnrollmentsProvider);
  ref.invalidate(routineListProvider);
  ref.invalidate(exerciseListProvider);
  ref.invalidate(exerciseFavoriteIdsProvider);
  ref.invalidate(exercisePersonalSettingsProvider);
  ref.invalidate(gymProfilesProvider);
  ref.invalidate(workoutHistoryProvider);
  ref.invalidate(cardioHistoryProvider);
  ref.invalidate(personalRecordRepositoryProvider);
  ref.invalidate(bodyMeasurementProvider);
  ref.invalidate(gamificationProvider);
  ref.invalidate(trainingProgramListProvider);
});
