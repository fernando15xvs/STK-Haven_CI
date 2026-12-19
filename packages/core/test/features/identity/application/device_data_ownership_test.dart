import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:core/core/services/core_preferences.dart';
import 'package:core/features/identity/application/device_data_ownership.dart';
import 'package:test/test.dart';
import '../../../support/in_memory_core_preferences.dart';

void main(){
  setUp(()=>installMemoryPreferences());
  tearDown(()=>CorePreferences.installFactory(null));
  void completedRestore() {
    WorkoutOperationGuard.restoreInProgress = true;
    WorkoutOperationGuard.restoreInProgress = false;
  }
  test('no auto-binding, explicit claim, cross-account denial and restored association',()async{
    expect(await DeviceDataOwnership.canPublish('a'),isFalse);
    expect(await DeviceDataOwnership.confirm('a',stillCurrent:()=>false),isFalse);
    expect(await DeviceDataOwnership.owner(),isNull);
    expect(await DeviceDataOwnership.confirm('a',stillCurrent:()=>true),isTrue);
    expect(await DeviceDataOwnership.canPublish('a'),isTrue);
    expect(await DeviceDataOwnership.canPublish('b'),isFalse);
    expect(await DeviceDataOwnership.confirm('b',stillCurrent:()=>true),isFalse);
    expect(await DeviceDataOwnership.owner(),'a');
    final local = await DeviceDataOwnership.beginRestore();
    try {
      expect(await DeviceDataOwnership.canPublish('a'),isFalse);
      expect(await DeviceDataOwnership.confirm('b',stillCurrent:()=>true),isFalse);
      completedRestore();
      await DeviceDataOwnership.requireReview(local);
    } finally {
      DeviceDataOwnership.releaseRestore(local);
    }
    expect(await DeviceDataOwnership.canPublish('a'),isFalse);
    expect(await DeviceDataOwnership.canPublish('b'),isFalse);
    final cloud = await DeviceDataOwnership.beginRestore();
    try {
      completedRestore();
      await DeviceDataOwnership.markRestored('b', lease: cloud, stillCurrent:()=>true);
      expect(await DeviceDataOwnership.canPublish('b'),isFalse);
    } finally {
      DeviceDataOwnership.releaseRestore(cloud);
    }
    expect(await DeviceDataOwnership.canPublish('b'),isTrue);
    expect(await DeviceDataOwnership.canPublish('a'),isFalse);
  });
  test('concurrent claims cannot overwrite a previously confirmed owner', () async {
    final results = await Future.wait([
      DeviceDataOwnership.confirm('a', stillCurrent: () => true),
      DeviceDataOwnership.confirm('b', stillCurrent: () => true),
    ]);
    expect(results, [true, false]);
    expect(await DeviceDataOwnership.owner(), 'a');
  });
  test('a session change during claim does not leave a new association', () async {
    var checks = 0;
    expect(await DeviceDataOwnership.confirm('a', stillCurrent: () => ++checks == 1), isFalse);
    expect(await DeviceDataOwnership.owner(), isNull);
  });
  test('a stale restore lease cannot finalize or release a newer replacement', () async {
    final first = await DeviceDataOwnership.beginRestore();
    try {
      expect(await DeviceDataOwnership.owner(), DeviceDataOwnership.pendingRestore);
      await expectLater(DeviceDataOwnership.beginRestore(), throwsStateError);
      expect(() => DeviceDataOwnership.requireRestoreAccess(null), throwsStateError);
      await expectLater(DeviceDataOwnership.markRestored('a',
          lease: first, stillCurrent: () => true), throwsStateError);
    } finally {
      DeviceDataOwnership.releaseRestore(first);
    }
    final second = await DeviceDataOwnership.beginRestore();
    try {
      DeviceDataOwnership.releaseRestore(first);
      await expectLater(DeviceDataOwnership.requireReview(first), throwsStateError);
      expect(() => DeviceDataOwnership.requireRestoreAccess(null), throwsStateError);
      completedRestore();
      await DeviceDataOwnership.markRestored('b',
          lease: second, stillCurrent: () => true);
    } finally {
      DeviceDataOwnership.releaseRestore(second);
    }
    expect(await DeviceDataOwnership.canPublish('b'), isTrue);
  });

  test('publication excludes replacement until its exact permit releases', () async {
    expect(await DeviceDataOwnership.confirm('a', stillCurrent: () => true), isTrue);
    final upload = await DeviceDataOwnership.beginPublication('a', stillCurrent: () => true);
    try {
      await expectLater(DeviceDataOwnership.beginRestore(), throwsStateError);
      expect(() => DeviceDataOwnership.requireRestoreAccess(null), throwsStateError);
    } finally {
      DeviceDataOwnership.releasePublication(upload);
    }
    final next = await DeviceDataOwnership.beginRestore();
    DeviceDataOwnership.releasePublication(upload);
    expect(await DeviceDataOwnership.canPublish('a'), isFalse);
    DeviceDataOwnership.releaseRestore(next);
    expect(await DeviceDataOwnership.owner(), DeviceDataOwnership.pendingRestore);
  });

  test('account change during final association restores the pending marker', () async {
    final lease = await DeviceDataOwnership.beginRestore();
    try {
      completedRestore();
      var checks = 0;
      await expectLater(DeviceDataOwnership.markRestored('a',
          lease: lease, stillCurrent: () => ++checks == 1), throwsStateError);
      expect(await DeviceDataOwnership.owner(), DeviceDataOwnership.pendingRestore);
    } finally {
      DeviceDataOwnership.releaseRestore(lease);
    }
    expect(await DeviceDataOwnership.canPublish('a'), isFalse);
  });

  test('only a settled current restore may refresh providers, not publish', () async {
    final lease = await DeviceDataOwnership.beginRestore();
    try {
      expect(DeviceDataOwnership.canRefreshSettledRestore(lease), isFalse);
      WorkoutOperationGuard.restoreInProgress = true;
      expect(DeviceDataOwnership.canRefreshSettledRestore(lease), isFalse);
      WorkoutOperationGuard.restoreInProgress = false;
      expect(DeviceDataOwnership.canRefreshSettledRestore(lease), isTrue);
      expect(await DeviceDataOwnership.canPublish('a'), isFalse);
      expect(await DeviceDataOwnership.owner(), DeviceDataOwnership.pendingRestore);
    } finally {
      WorkoutOperationGuard.restoreInProgress = false;
      DeviceDataOwnership.releaseRestore(lease);
    }
    expect(DeviceDataOwnership.canRefreshSettledRestore(lease), isFalse);
  });

  test('recovery marker persists until password change or signout',()async{
    expect(await AuthRecoveryStore.read(),isNull);
    await AuthRecoveryStore.record('a');
    expect(await AuthRecoveryStore.read(),'a');
    await AuthRecoveryStore.record(null);
    expect(await AuthRecoveryStore.read(),isNull);
  });
  test('missing storage backend denies publication',()async{
    CorePreferences.installFactory(null);
    expect(await DeviceDataOwnership.canPublish('a'),isFalse);
  });
}
