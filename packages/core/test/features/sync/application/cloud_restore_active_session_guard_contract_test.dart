import 'dart:io';
import 'package:test/test.dart';

void main() {
  test('cloud restore guards active workouts before and after network wait', () {
    final source = File(
      'lib/features/sync/application/cloud_sync_provider.dart',
    ).readAsStringSync();
    final method = source.split('Future<bool> restoreFromCloud(').last
        .split('void _invalidateRestoredState()').first;
    expect(RegExp('activeWorkoutProvider').allMatches(method), hasLength(3));
    final downloading = method.indexOf('CloudSyncOperation.downloading');
    final restoreCall = method.indexOf('await _backupService.restoreBackup(');
    expect(method.indexOf('activeWorkoutProvider'), lessThan(downloading));
    expect(method.indexOf('activeWorkoutProvider', downloading),
        lessThan(restoreCall));
    expect(method.lastIndexOf('activeWorkoutProvider'),
        greaterThan(restoreCall));
  });
  test('metadata refresh cannot release an in-flight cloud operation', () {
    final source = File(
      'lib/features/sync/application/cloud_sync_provider.dart',
    ).readAsStringSync();
    final refresh = source
        .split('Future<void> refreshRemoteMetadata() async {').last
        .split('Future<bool> uploadCurrentDevice() async {').first;
    expect(refresh, contains('if (state.busy) return;'));
    expect(refresh, contains('_sameCloudSession(identity.userId!, token)'));
    expect(refresh, contains('|| state.busy) return;'));
    expect(refresh, isNot(contains('operation: CloudSyncOperation.idle')));
  });

  test('cloud backup binds uploads and restores to the original token', () {
    final source = File(
      'lib/features/sync/application/cloud_sync_provider.dart',
    ).readAsStringSync();
    final upload = source
        .split('Future<bool> uploadCurrentDevice() async {').last
        .split('Future<bool> restoreFromCloud(').first;
    final restore = source
        .split('Future<bool> restoreFromCloud(').last
        .split('void _invalidateRestoredState()').first;
    expect(source, contains('previous?.userId != next.userId'));
    expect(source, contains('clearRemoteUpdatedAt: true'));
    expect(source, contains('_client.auth.currentUser?.id == userId'));
    expect(source, contains('_client.auth.currentSession?.accessToken == token'));
    expect(upload, contains('final token = _client.auth.currentSession?.accessToken;'));
    expect(upload,contains('DeviceDataOwnership.canPublish(userId)'));
    expect(RegExp('_sameCloudSession\\(userId, token\\)').allMatches(upload).length,greaterThanOrEqualTo(3));
    expect(restore, contains('_sameCloudSession(userId, token)'));
    expect(restore, contains('allowCommit: () =>'));
    expect(restore,contains('confirmPreview == null ||'));
    expect(restore.indexOf('DeviceDataOwnership.beginRestore()'),lessThan(restore.indexOf('await _backupService.restoreBackup(')));
    expect(restore.indexOf('DeviceDataOwnership.markRestored(userId,'),greaterThan(restore.indexOf('await _backupService.restoreBackup(')));
    expect(restore, contains('ref.read(activeWorkoutProvider).session == null'));
    expect(restore, contains('ownershipLease: lease'));
    expect(restore, contains('DeviceDataOwnership.releaseRestore(ownershipLease)'));
    expect(upload.indexOf('DeviceDataOwnership.beginPublication('),
        lessThan(upload.indexOf('.upsert(')));
    expect(upload.indexOf('DeviceDataOwnership.releasePublication(publication)'),
        greaterThan(upload.indexOf('.upsert(')));
  });



}
