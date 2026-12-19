import 'package:core/core/services/core_preferences.dart';
import 'package:core/features/identity/application/device_data_ownership.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import '../../support/in_memory_core_preferences.dart';
import 'dart:async';
import 'package:core/domain/models/app_identity_state.dart';
import 'package:core/domain/models/coach_client_progress.dart';
import 'package:core/domain/models/coach_exercise_progress.dart';
import 'package:core/features/coach/application/coach_progress_provider.dart';
import 'package:core/features/coach/data/coach_progress_service.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:riverpod/riverpod.dart';
import 'package:test/test.dart';

class _Identity extends AppIdentityNotifier {
  @override
  AppIdentityState build() => const AppIdentityState(
    sessionKind: AppSessionKind.permanent, userId: 'coach-a');
  void change(String? id) => state = AppIdentityState(
    sessionKind: id == null ? AppSessionKind.none : AppSessionKind.permanent,
    userId: id);
}
class _Service implements CoachProgressService {
  final requests = <Completer<CoachClientProgress>>[];
  final syncRequests = <Completer<void>>[];
  @override
  Never get client => throw UnimplementedError();
  @override
  Future<void> syncOwnProgress(CoachClientProgress progress, {
    List<CoachExerciseProgressSummary> exerciseProgress = const [],
  }) {
    final request = Completer<void>();
    syncRequests.add(request);
    return request.future;
  }
  @override
  Future<CoachClientProgress> getClientProgress(String clientUserId) {
    final request = Completer<CoachClientProgress>();
    requests.add(request);
    return request.future;
  }
}
CoachClientProgress _progress(String id) => CoachClientProgress(
  clientUserId: id, workouts7d: 1, workouts30d: 1,
  trainingMinutes7d: 20, completedWorkingSets7d: 3, volume7d: 20,
  generatedAt: DateTime.utc(2026, 11, 26));

void main() {
  late ProviderContainer container;
  late _Service service;
  setUp(() {
    installMemoryPreferences({DeviceDataOwnership.key:'coach-a'});
    service = _Service();
    container = ProviderContainer(overrides: [
      appIdentityProvider.overrideWith(_Identity.new),
      coachProgressServiceProvider.overrideWithValue(service),
    ]);
    container.listen(coachProgressProvider, (_, _) {});
  });
  tearDown(() {container.dispose();CorePreferences.installFactory(null);});
  test('refresh denial removes previously shared information', () async {
    final notifier = container.read(coachProgressProvider.notifier);
    final first = notifier.loadClientProgress('client');
    service.requests.last.complete(_progress('client'));
    await first;
    expect(container.read(coachProgressProvider).byClientId, contains('client'));
    final retry = notifier.loadClientProgress('client');
    expect(container.read(coachProgressProvider).byClientId, isEmpty);
    service.requests.last.completeError(StateError('denied'));
    expect(await retry, isNull);
    expect(container.read(coachProgressProvider).byClientId, isEmpty);
    expect(container.read(coachProgressProvider).isError, isTrue);
  });
  test('account switch discards an outstanding response', () async {
    final notifier = container.read(coachProgressProvider.notifier);
    final old = notifier.loadClientProgress('client');
    container.read(appIdentityProvider.notifier);
    (container.read(appIdentityProvider.notifier) as _Identity).change('coach-b');
    container.read(coachProgressProvider);
    service.requests.last.complete(_progress('client'));
    expect(await old, isNull);
    expect(container.read(coachProgressProvider).byClientId, isEmpty);
  });
  test('revocation prevents a late response restoring data', () async {
    final notifier = container.read(coachProgressProvider.notifier);
    final old = notifier.loadClientProgress('client');
    notifier.clearClient('client');
    service.requests.last.complete(_progress('client'));
    expect(await old, isNull);
    expect(container.read(coachProgressProvider).byClientId, isEmpty);
  });
  test('publication coalesces overlapping requests and retries only explicitly after failure', () async {
    final notifier = container.read(coachProgressProvider.notifier);
    final first = notifier.syncOwnProgress([]);
    await Future<void>.delayed(Duration.zero);
    expect(await notifier.syncOwnProgress([]), isFalse);
    expect(container.read(coachProgressProvider).syncPending, isTrue);
    service.syncRequests.first.complete();
    expect(await first, isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(service.syncRequests, hasLength(2));
    service.syncRequests.last.completeError(StateError('offline'));
    await Future<void>.delayed(Duration.zero);
    expect(container.read(coachProgressProvider).syncPending, isTrue);
    expect(service.syncRequests, hasLength(2));
    final retry = notifier.syncOwnProgress([]);
    await Future<void>.delayed(Duration.zero);
    service.syncRequests.last.complete();
    expect(await retry, isTrue);
    expect(container.read(coachProgressProvider).syncPending, isFalse);
    expect(container.read(coachProgressProvider).lastSuccessfulSync, isNotNull);
  });
  test('another account cannot publish retained local history',()async{
    (container.read(appIdentityProvider.notifier) as _Identity).change('coach-b');
    expect(await container.read(coachProgressProvider.notifier).syncOwnProgress([]),isFalse);
    expect(service.syncRequests,isEmpty);
  });
  test('in-flight own publication excludes restore until RPC settles', () async {
    final notifier = container.read(coachProgressProvider.notifier);
    final first = notifier.syncOwnProgress([]);
    await Future<void>.delayed(Duration.zero);
    expect(service.syncRequests, hasLength(1));
    try {
      expect(() => DeviceDataOwnership.requireRestoreAccess(null),
          throwsStateError);
      await expectLater(DeviceDataOwnership.beginRestore(), throwsStateError);
      await expectLater(DeviceDataOwnership.beginPublication(
          'coach-a', stillCurrent: () => true), throwsStateError);
    } finally {
      service.syncRequests.single.completeError(StateError('offline'));
      expect(await first, isFalse);
    }
    expect(() => DeviceDataOwnership.requireRestoreAccess(null), returnsNormally);
    expect(container.read(coachProgressProvider).syncPending, isTrue);
    final retry = notifier.syncOwnProgress([]);
    await Future<void>.delayed(Duration.zero);
    service.syncRequests.last.complete();
    expect(await retry, isTrue);
    expect(() => DeviceDataOwnership.requireRestoreAccess(null), returnsNormally);
  });

  test('queued publication cannot adopt a restored same-owner dataset', () async {
    final notifier = container.read(coachProgressProvider.notifier);
    final reading = notifier.loadClientProgress('client');
    expect(await notifier.syncOwnProgress([]), isFalse);
    expect(container.read(coachProgressProvider).syncPending, isTrue);

    // Exercise the real ownership reservation and association contract,
    // with the storage epoch change made by a completed Core restore.
    final lease = await DeviceDataOwnership.beginRestore();
    try {
      DeviceDataOwnership.requireRestoreAccess(lease);
      WorkoutOperationGuard.restoreInProgress = true;
      WorkoutOperationGuard.restoreInProgress = false;
      await DeviceDataOwnership.markRestored(
        'coach-a', lease: lease, stillCurrent: () => true,
      );
    } finally {
      WorkoutOperationGuard.restoreInProgress = false;
      DeviceDataOwnership.releaseRestore(lease);
    }
    expect(await DeviceDataOwnership.canPublish('coach-a'), isTrue);
    service.requests.single.complete(_progress('client'));
    await reading;
    await Future<void>.delayed(Duration.zero);
    expect(service.syncRequests, isEmpty);
    expect(container.read(coachProgressProvider).syncPending, isFalse);

    final fresh = notifier.syncOwnProgress([]);
    await Future<void>.delayed(Duration.zero);
    expect(service.syncRequests, hasLength(1));
    service.syncRequests.single.complete();
    expect(await fresh, isTrue);
  });

  test('account switch drops queued publication but retains lease until settle', () async {
    final notifier = container.read(coachProgressProvider.notifier);
    final first = notifier.syncOwnProgress([]);
    await Future<void>.delayed(Duration.zero);
    expect(service.syncRequests, hasLength(1));
    expect(await notifier.syncOwnProgress([]), isFalse);
    try {
      (container.read(appIdentityProvider.notifier) as _Identity).change('coach-b');
      container.read(coachProgressProvider);
      expect(container.read(coachProgressProvider).syncPending, isFalse);
      expect(() => DeviceDataOwnership.requireRestoreAccess(null), throwsStateError);
    } finally {
      service.syncRequests.single.complete();
      expect(await first, isFalse);
    }
    await Future<void>.delayed(Duration.zero);
    expect(service.syncRequests, hasLength(1));
    expect(container.read(coachProgressProvider).lastSuccessfulSync, isNull);
    expect(() => DeviceDataOwnership.requireRestoreAccess(null), returnsNormally);
  });

  test('restore during publication admission prevents an old RPC', () async {
    final preferences = InMemoryCorePreferenceStore({DeviceDataOwnership.key: 'coach-a'});
    final entered = Completer<void>();
    final release = Completer<CorePreferenceStore>();
    var reads = 0;
    CorePreferences.installFactory(() {
      if (++reads == 2) {
        entered.complete();
        return release.future;
      }
      return Future<CorePreferenceStore>.value(preferences);
    });
    final notifier = container.read(coachProgressProvider.notifier);
    final pending = notifier.syncOwnProgress([]);
    await entered.future;
    try {
      DeviceDataOwnership.requireRestoreAccess(null);
      WorkoutOperationGuard.restoreInProgress = true;
      WorkoutOperationGuard.restoreInProgress = false;
    } finally {
      WorkoutOperationGuard.restoreInProgress = false;
      release.complete(preferences);
    }
    expect(await pending, isFalse);
    expect(service.syncRequests, isEmpty);
    expect(container.read(coachProgressProvider).busy, isFalse);
    expect(() => DeviceDataOwnership.requireRestoreAccess(null), returnsNormally);
  });

  test('a separate publication lease prevents coach RPC dispatch', () async {
    final lease = await DeviceDataOwnership.beginPublication(
      'coach-a', stillCurrent: () => true,
    );
    try {
      final notifier = container.read(coachProgressProvider.notifier);
      expect(await notifier.syncOwnProgress([]), isFalse);
      expect(service.syncRequests, isEmpty);
      expect(container.read(coachProgressProvider).busy, isFalse);
    } finally {
      DeviceDataOwnership.releasePublication(lease);
    }
  });

  test('mismatched client payload fails closed', () async {
    final request = container.read(coachProgressProvider.notifier).loadClientProgress('client');
    service.requests.last.complete(_progress('other'));
    expect(await request, isNull);
    expect(container.read(coachProgressProvider).byClientId, isEmpty);
  });
}
