import 'dart:io';

import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/activity_review_period.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/profile/data/settings_repository.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:hive/hive.dart';
import 'package:riverpod/riverpod.dart';
import 'package:test/test.dart';

void main() {
  late Directory temporary;
  late Box<dynamic> metadata;
  late ProviderContainer container;

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('stk_review_settings_');
    Hive.init(temporary.path);
    metadata = await Hive.openBox<dynamic>(HiveBoxes.metadata);
    container = ProviderContainer();
  });

  tearDown(() async {
    WorkoutOperationGuard.restoreInProgress = false;
    container.dispose();
    await Hive.close();
    await temporary.delete(recursive: true);
  });

  ActivityReviewPeriod review(String name) => ActivityReviewPeriod.create(
    id: 'saved-view', name: name, fromDay: DateTime(2026, 12, 1),
    throughDay: DateTime(2026, 12, 5), now: DateTime(2026, 12, 10),
  )!;

  test('create, edit and delete only the saved view; settings survive reread', () async {
    await metadata.put('unrelated-record', 'unchanged');
    final notifier = container.read(settingsProvider.notifier);
    await notifier.updateSettings(const SettingsState(vibrationEnabled: false));
    await notifier.saveActivityReviewPeriod(review('Diciembre'));
    await notifier.saveActivityReviewPeriod(review('Revisión de diciembre'));

    final persisted = SettingsRepository(metadata).getSettings();
    expect(persisted.activityReviewPeriods.single.name, 'Revisión de diciembre');
    expect(persisted.activityReviewPeriods.single.id, 'saved-view');
    expect(persisted.vibrationEnabled, isFalse);
    expect(metadata.get('unrelated-record'), 'unchanged');

    await notifier.removeActivityReviewPeriod('saved-view');
    final reread = SettingsRepository(metadata).getSettings();
    expect(reread.activityReviewPeriods, isEmpty);
    expect(reread.vibrationEnabled, isFalse);
    expect(metadata.get('unrelated-record'), 'unchanged');
  });

  test('restore gate protects both saved views and persisted settings', () async {
    final notifier = container.read(settingsProvider.notifier);
    await notifier.saveActivityReviewPeriod(review('Original'));
    final before = SettingsRepository(metadata).getSettings().toJson();
    WorkoutOperationGuard.restoreInProgress = true;
    await expectLater(notifier.saveActivityReviewPeriod(review('Cambio')), throwsStateError);
    await expectLater(notifier.removeActivityReviewPeriod('saved-view'), throwsStateError);
    WorkoutOperationGuard.restoreInProgress = false;
    expect(container.read(settingsProvider).toJson(), before);
    expect(SettingsRepository(metadata).getSettings().toJson(), before);
  });
}
