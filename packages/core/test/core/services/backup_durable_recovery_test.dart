import 'package:core/core/services/core_preferences.dart';
import 'package:core/core/services/daily_verse_settings_service.dart';
import 'package:core/features/exercises/data/exercise_favorites_repository.dart';
import 'package:core/features/exercises/application/providers/exercise_favorites_provider.dart';
import 'package:core/features/exercises/application/providers/exercise_personal_settings_provider.dart';
import 'package:core/features/sync/application/cloud_sync_provider.dart';
import 'package:core/features/identity/application/device_data_ownership.dart';
import 'package:core/features/faith/data/reflection_journal_repository.dart';
import 'package:core/domain/models/verse.dart';
import '../../support/in_memory_core_preferences.dart';
import 'dart:async';
import 'package:core/core/services/local_restore_write_gate.dart';
import 'package:core/domain/models/habit_task.dart';
import 'package:core/features/habits/application/habit_notification_reconciliation.dart';
import 'package:core/features/habits/application/habit_task_notification_service.dart';
import 'package:core/features/habits/application/focus_timer_notification_service.dart';
import 'package:core/domain/models/habit_study_timer.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/features/exercises/data/exercise_repository.dart';
import 'package:core/features/exercises/data/exercise_personal_settings_repository.dart';
import 'package:core/features/habits/data/habit_task_repository.dart';
import 'package:core/features/habits/data/study_plan_repository.dart';
import 'package:core/features/routines/data/routine_repository.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:core/features/progress/application/body_measurement_provider.dart';
import 'package:core/features/progress/application/progress_analytics_cache.dart';
import 'package:core/features/workout/application/providers/personal_record_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'dart:io';

import 'package:core/core/services/backup_service.dart';
import 'package:core/features/programs/data/program_draft_journal.dart';
import 'package:core/features/workout/data/workout_repository.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:core/database/hive/hive_adapters.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/database/hive/models/hive_body_measurement.dart';
import 'package:core/database/hive/models/hive_exercise.dart';
import 'package:core/database/hive/models/hive_personal_record.dart';
import 'package:core/database/hive/models/hive_routine.dart';
import 'package:core/database/hive/models/hive_workout_session.dart';
import 'package:core/domain/models/hive_favorite_verse.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/programs/application/program_adaptation_policy.dart';
import 'package:core/features/programs/data/training_program_repository.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/profile/data/settings_repository.dart';
import 'package:core/features/profile/data/user_experience_profile_repository.dart';
import 'package:riverpod/riverpod.dart';
import 'package:test/test.dart';
import 'package:hive/hive.dart';

Future<void> openRestoreBoxes() async {
  await Hive.openBox<dynamic>(HiveBoxes.metadata);
  await Hive.openBox<HiveExercise>(HiveBoxes.exercises);
  await Hive.openBox<HiveRoutine>(HiveBoxes.routines);
  await Hive.openBox<HiveWorkoutSession>(HiveBoxes.history);
  await Hive.openBox<HivePersonalRecord>(HiveBoxes.personalRecords);
  await Hive.openBox<HiveBodyMeasurement>(HiveBoxes.bodyMeasurements);
  await Hive.openBox<HiveFavoriteVerse>(HiveBoxes.favoriteVerses);
  await Hive.openBox<dynamic>(HiveBoxes.gamification);
  await Hive.openBox<dynamic>(HiveBoxes.hydration);
  await Hive.openBox<dynamic>(HiveBoxes.recovery);
  await Hive.openBox<dynamic>(HiveBoxes.habitTasks);
  await Hive.openBox<dynamic>(HiveBoxes.restoreJournal);
}

HiveWorkoutSession originalWorkout(String id) => HiveWorkoutSession(
  id: id,
  routineNameSnapshot: 'Full body sin conexión',
  startedAt: DateTime.utc(2026, 11, 16, 9),
  finishedAt: DateTime.utc(2026, 11, 16, 10),
  durationSeconds: 3600,
  exercises: [
    HiveWorkoutExercise(exerciseId: 'press', sets: [
      HiveWorkoutSet(weight: 50, reps: 8, completed: true),
      HiveWorkoutSet(
        weight: 52.5, reps: 0, completed: false,
        recordedOutcome: 'skipped',
      ),
    ]),
  ],
);

class _NativeHabits implements HabitTaskNotificationBackend, HabitNotificationInventory {
  final active = <String>{};
  final permissionFlags = <bool>[];
  final calls = <String>[];
  Completer<void>? entered;
  Completer<void>? release;
  bool failRepair = false;

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> requestPermission() async {
    calls.add('permission');
    return true;
  }
  @override
  Future<bool> scheduleNext(HabitTask task, {DateTime? from,
      bool requestPermissionIfNeeded = true}) async {
    permissionFlags.add(requestPermissionIfNeeded);
    if (task.id == 'old' && entered != null) {
      entered!.complete();
      await release!.future;
    }
    calls.add('schedule:${task.id}');
    if (failRepair) throw StateError('native schedule failed');
    active.add(task.id);
    return true;
  }
  @override
  Future<void> cancel(String taskId) async {
    calls.add('cancel:$taskId');
    if (failRepair) throw StateError('native cancel failed');
    active.remove(taskId);
  }
  @override
  Future<void> cancelOrphans(Set<String> retainedTaskIds) async {
    if (failRepair) throw StateError('native inventory failed');
    active.removeWhere((id) => !retainedTaskIds.contains(id));
  }
}

class _NativeFocus implements FocusTimerNotificationBackend {
  DateTime? deadline;
  int cancellations = 0;

  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> cancel() async { cancellations++; deadline = null; }
  @override
  Future<void> schedule(DateTime value) async { deadline = value; }
}

HabitTask _reminderTask(String id, {bool enabled = true}) {
  final now = DateTime.now();
  return HabitTask(id: id, title: 'Study $id',
    createdAt: now, updatedAt: now, recurrence: HabitRecurrenceType.daily,
    reminderEnabled: enabled);
}

class _NativeDailyVerse implements DailyVerseSettingsBackend,
    DailyVerseReconciliationBackend {
  final calls = <String>[];
  bool active = false;
  Completer<void>? entered;
  Completer<void>? release;

  @override
  Future<bool> configure(bool enable) async {
    calls.add('configure:$enable');
    entered?.complete();
    if (release != null) await release!.future;
    active = enable;
    return enable;
  }

  @override
  Future<void> reconcile(bool enabled) async {
    calls.add('repair:$enabled');
    active = enabled;
  }
}

void main() {
  late Directory tempDir;
  var adaptersRegistered = false;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('stk_haven_restore_journal_');
    Hive.init(tempDir.path);
    // Hive.close() closes boxes but preserves registered TypeAdapters.
    if (!adaptersRegistered) {
      registerHiveAdapters();
      adaptersRegistered = true;
    }
    await openRestoreBoxes();
  });

  tearDown(() async {
    HabitTaskNotificationService.installBackend(null);
    FocusTimerNotificationService.installBackend(null);
    DailyVerseSettingsService.installBackend(null);
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('gym metadata and session place round trip through existing backup',()async{
    final metadata=Hive.box<dynamic>(HiveBoxes.metadata);
    final history=Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    final base=Exercise(id:'press',name:'Press',muscleGroup:'Pecho');
    final machine=EquipmentIdentity.create(base,'Habitual','A');
    final profiles=const GymProfiles(names:['Habitual'],habitual:'Habitual')
      .withMachineUnit(machine.id,WeightUnit.lb)
      .withMachineSpec(machine.id,const MachineSpec(kind:ResistanceKind.elastic,measurement:MachineMeasurement.levels,pattern:'Empuje'))
      .remember('Habitual',{base.id:machine.id},[base,machine]);
    final group=profiles.inventory('Habitual',[base,machine]).single;
    final renamed=profiles.renameGym('Habitual','Actual',[base,machine])
      .renameMachine('Actual',group.id,'Equipo renombrado',[base,machine]);
    await metadata.put(GymProfiles.key,renamed.withMachineArchived(machine.id,true).toJson());
    final workout=originalWorkout('gym-session')..gymNameSnapshot='Visita';
    final level=profiles.recordingExercise(machine);
    workout.exercises.add(HiveWorkoutExercise(exerciseId:level.id,plannedExerciseId:base.id,sets:[HiveWorkoutSet(weight:0,reps:8,completed:true,resistanceLabel:'Nivel 3')]));
    await history.put(workout.id,workout);
    final service=BackupService();
    final parsed=service.validateBackup(service.createBackup());
    expect(parsed.isValid,isTrue);
    await metadata.delete(GymProfiles.key);
    await history.clear();
    await service.restoreBackup(parsed.parsedData!,schemaVersion:parsed.schemaVersion!);
    final restored=GymProfiles.fromJson(metadata.get(GymProfiles.key));
    expect(restored.habitual,'Habitual');
    expect(restored.displayGym('Habitual'),'Actual');
    expect(restored.displayMachine(restored.inventory('Actual',[base,machine]).single),'Equipo renombrado');
    expect(restored.unitFor(machine.id,WeightUnit.kg),WeightUnit.lb);
    expect(restored.isArchived(machine.id),isTrue);
    expect(restored.confirmedPreferences('Habitual',[base,machine]),isEmpty);
    expect(restored.withMachineArchived(machine.id,false).confirmedPreferences('Habitual',[base,machine]),{base.id:machine.id});
    expect(history.get(workout.id)!.gymNameSnapshot,'Visita');
    expect(restored.specFor(machine.id).measurement,MachineMeasurement.levels);
    expect(history.get(workout.id)!.exercises.last.plannedExerciseId,base.id);
    expect(history.get(workout.id)!.exercises.last.sets.single.resistanceLabel,'Nivel 3');
  });

  test('progress providers refresh independent writes and restored records', () async {
    final body=Hive.box<HiveBodyMeasurement>(HiveBoxes.bodyMeasurements);
    final history=Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    final prs=Hive.box<HivePersonalRecord>(HiveBoxes.personalRecords);
    final date=DateTime(2025,10,1);
    await body.put('original',HiveBodyMeasurement(id:'original',date:date,weightKg:74,heightCm:175));
    await history.put('original',originalWorkout('original'));
    final service=BackupService();
    final backup=service.validateBackup(service.createBackup());
    final container=ProviderContainer();
    addTearDown(container.dispose);
    final bodySub=container.listen(bodyMeasurementProvider,(_,__) {});
    final prSub=container.listen(personalRecordRepositoryProvider,(_,__) {});
    final trendSub=container.listen(progressAnalyticsCacheProvider,(_,__) {});
    addTearDown(bodySub.close);
    addTearDown(prSub.close);
    addTearDown(trendSub.close);
    const request=ExerciseAnalyticsRequest('press');
    expect(container.read(bodyMeasurementProvider).single.weightKg,74);
    expect(container.read(progressAnalyticsCacheProvider).trend(request).sessionCount,1);
    final oldPr=container.read(personalRecordRepositoryProvider);
    await prs.put('record',HivePersonalRecord(id:'record',workoutSessionId:'original',
      exerciseId:'press',exerciseNameSnapshot:'Press',type:HivePRType.maxWeight,
      previousValue:0,newValue:50,achievedAt:date));
    await body.put('original',HiveBodyMeasurement(id:'original',date:date,weightKg:76,heightCm:175));
    await history.put('extra',originalWorkout('extra'));
    await Future<void>.delayed(Duration.zero);
    await container.pump();
    expect(container.read(bodyMeasurementProvider).single.weightKg,76);
    expect(container.read(personalRecordRepositoryProvider),isNot(same(oldPr)));
    expect(container.read(personalRecordRepositoryProvider).getAllPRs(),hasLength(1));
    expect(container.read(progressAnalyticsCacheProvider).trend(request).sessionCount,2);
    await service.restoreBackup(backup.parsedData!,schemaVersion:backup.schemaVersion!);
    // Production local/cloud restore invalidates these same dependencies.
    container.invalidate(bodyMeasurementProvider);
    container.invalidate(workoutHistoryProvider);
    container.invalidate(personalRecordRepositoryProvider);
    await container.pump();
    expect(container.read(bodyMeasurementProvider).single.weightKg,74);
    expect(container.read(personalRecordRepositoryProvider).getAllPRs(),isEmpty);
    expect(container.read(progressAnalyticsCacheProvider).trend(request).sessionCount,1);
  });

  test('F: appearance survives real Hive restart and backup restore without data loss', () async {
    final meta = Hive.box<dynamic>(HiveBoxes.metadata);
    await meta.put(SettingsRepository.storageKey, {
      'hasCompletedOnboarding': true,
      'weightUnit': 'lb',
      'defaultIncrement': 5.0,
      'unilateralSideRestSeconds': 75,
      'timerSoundEnabled': false,
      'appearance': {'mode': 'light', 'accent': 'violet'},
    });
    const profile = UserExperienceProfile(
      displayName: 'Fixture offline',
      trainingDaysPerWeek: 4,
      trainingGoal: TrainingGoal.hypertrophy,
      onboardingVersion: 2,
      optionalDemographicsConsented: false,
    );
    await UserExperienceProfileRepository(meta).saveProfile(profile);
    await Hive.box<HiveWorkoutSession>(HiveBoxes.history)
        .put('original', originalWorkout('original'));
    final container = ProviderContainer();
    const appearance = AppearanceSettings(
      mode: AppThemeMode.system,
      accent: AppAccent.emerald,
      oledBlack: true,
      uiStyle: AppUiStyle.compact,
      fontFamily: AppFontFamily.manrope,
      textSize: AppTextSize.custom,
      customTextScale: 1.45,
    );
    final before = container.read(settingsProvider);
    expect(before.appearance.fontFamily, AppFontFamily.outfit);
    expect(before.hasCompletedOnboarding, isTrue);
    await container.read(settingsProvider.notifier).setAppearance(appearance);
    final expected = before.copyWith(appearance: appearance).toJson();
    expect(container.read(settingsProvider).toJson(), expected);
    container.dispose();

    await Hive.close();
    Hive.init(tempDir.path);
    await openRestoreBoxes();
    final reopened = Hive.box<dynamic>(HiveBoxes.metadata);
    expect(SettingsRepository(reopened).getSettings().toJson(), expected);
    expect(UserExperienceProfileRepository(reopened).getStoredProfile()?.toJson(),
        profile.toJson());
    final service = BackupService();
    final backup = service.validateBackup(service.createBackup());
    expect(backup.isValid, isTrue, reason: backup.errorMessage);
    // Simulated replacement only in these disposable test boxes.
    await SettingsRepository(reopened).saveSettings(const SettingsState());
    await service.restoreBackup(
      backup.parsedData!, schemaVersion: backup.schemaVersion!,
    );
    expect(SettingsRepository(reopened).getSettings().toJson(), expected);
    expect(UserExperienceProfileRepository(reopened).getStoredProfile()?.toJson(),
        profile.toJson());
    final restored = Hive.box<HiveWorkoutSession>(HiveBoxes.history)
        .get('original')!;
    expect(restored.exercises.single.sets.first.weight, 50);
    expect(restored.exercises.single.sets.first.reps, 8);
    expect(restored.exercises.single.sets.last.recordedOutcome, 'skipped');
  });

  test('A: legacy and weekly programs survive Hive restart and actual backup restore', () async {
    final box = await Hive.openBox<dynamic>(HiveBoxes.trainingPrograms);
    final repository = TrainingProgramRepository(box);
    final start = DateTime(2026, 11, 23);
    final legacy = TrainingProgram(id: 'old', name: 'Stoker', routineIds: ['A','B','C','D'],
      createdAt: start, startedAt: start, targetSessionsPerWeek: 5,
      scheduleMode: ProgramScheduleMode.flexible, nextRotationIndex: 1,
      completions: [ProgramCompletion(workoutSessionId: 'old-a', routineId: 'A',
        completedAt: DateTime(2026,11,23,12), rotationIndex: 0, programWeek: 1)]);
    final raw = legacy.toJson()..remove('sequencePolicy')..remove('weeklySequenceRoutineIds');
    await Hive.box<dynamic>(HiveBoxes.metadata).put(TrainingProgramRepository.backupMetadataKey, [raw]);
    expect(repository.getById('old')!.nextRoutineId, 'B');
    final weekly = legacy.copyWith(id: 'weekly', isActive: false,
      sequencePolicy: ProgramSequencePolicy.weekly,
      weeklySequenceRoutineIds: ['A','B','C','D','A'],
      sequenceEffectiveAt: DateTime(2026,11,24));
    final adapted = ProgramAdaptationPolicy.pause(weekly, const [], DateTime(2026,11,25),
        routineIds: {'B'}, until: DateTime(2026,11,27));
    await repository.save(adapted);
    await Hive.close();
    Hive.init(tempDir.path);
    await openRestoreBoxes();
    final reopened = TrainingProgramRepository(await Hive.openBox<dynamic>(HiveBoxes.trainingPrograms));
    expect(reopened.getById('old')!.sequencePolicy, ProgramSequencePolicy.rolling);
    expect(reopened.getById('weekly')!.toJson(), adapted.toJson());
    final backup = BackupService().validateBackup(BackupService().createBackup());
    expect(backup.isValid, isTrue, reason: backup.errorMessage);
    // Only disposable fixture boxes are overwritten.
    await reopened.delete('weekly');
    await BackupService().restoreBackup(backup.parsedData!, schemaVersion: backup.schemaVersion!);
    await reopened.hydrateFromBackupMetadata();
    expect(reopened.getById('weekly')!.toJson(), adapted.toJson());
    expect(reopened.getById('old')!.nextRoutineId, 'B');
    expect(reopened.getById('old')!.completions.single.workoutSessionId, 'old-a');
  });

  test('Home sleep duration and personal goal survive restart and real backup restore', () async {
    final now = DateTime(2026,11,25);
    final repository = SleepDiaryRepository(Hive.box<dynamic>(HiveBoxes.metadata));
    await repository.save(SleepDiary.empty().withEntry(now, 450).withGoal(510));
    await Hive.close();
    Hive.init(tempDir.path);
    await openRestoreBoxes();
    final reopened = SleepDiaryRepository(Hive.box<dynamic>(HiveBoxes.metadata));
    expect(reopened.read().minutesFor(now), 450);
    expect(reopened.read().goalMinutes, 510);
    final service = BackupService();
    final backup = service.validateBackup(service.createBackup());
    expect(backup.isValid, isTrue, reason: backup.errorMessage);
    await reopened.save(SleepDiary.empty());
    await service.restoreBackup(backup.parsedData!, schemaVersion: backup.schemaVersion!);
    expect(reopened.read().minutesFor(now), 450);
    expect(reopened.read().goalMinutes, 510);
  });

  test('B1.8: interrupted Hive restore survives process restart', () async {
    final oldHistory = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    final oldMeta = Hive.box<dynamic>(HiveBoxes.metadata);
    await oldHistory.put('original', originalWorkout('original'));
    await oldMeta.put('db_version', 2);
    await oldMeta.put('user_experience_profile_v1', {
      'onboardingVersion': 2,
      'trainingDaysPerWeek': 4,
    });
    await Hive.box<dynamic>(HiveBoxes.hydration)
        .put('2026-11-16', {'waterMl': 1700});
    final snapshot = BackupService().createBackup();
    final journal = Hive.box<dynamic>(HiveBoxes.restoreJournal);
    await journal.put(BackupService.pendingRestoreJournalKey, {
      'format': 'stk_haven_restore_journal_v1',
      'backup': snapshot,
      'db_version': 2,
    });
    await journal.flush();

    // Simulate a process being killed halfway through destructive box writes.
    await oldHistory.clear();
    await oldMeta.clear();
    await Hive.box<dynamic>(HiveBoxes.hydration).clear();
    await Hive.close();

    Hive.init(tempDir.path);
    await openRestoreBoxes();
    expect(Hive.box<HiveWorkoutSession>(HiveBoxes.history).isEmpty, isTrue);

    expect(await BackupService.recoverInterruptedRestore(), isTrue);
    final restored = Hive.box<HiveWorkoutSession>(HiveBoxes.history)
        .get('original')!;
    expect(restored.exercises.single.sets.first.weight, 50);
    expect(restored.exercises.single.sets.first.reps, 8);
    expect(restored.exercises.single.sets.last.recordedOutcome, 'skipped');
    expect(Hive.box(HiveBoxes.metadata).get('db_version'), 2);
    expect(
      (Hive.box(HiveBoxes.metadata).get('user_experience_profile_v1') as Map)
          ['trainingDaysPerWeek'],
      4,
    );
    expect(
      (Hive.box(HiveBoxes.hydration).get('2026-11-16') as Map)['waterMl'],
      1700,
    );
    expect(
      Hive.box<dynamic>(HiveBoxes.restoreJournal)
          .containsKey(BackupService.pendingRestoreJournalKey),
      isFalse,
    );
    expect(await BackupService.recoverInterruptedRestore(), isFalse);
  });

  test('B1.8: malformed journal fails closed and is not deleted', () async {
    final history = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    await history.put('original', originalWorkout('original'));
    final journal = Hive.box<dynamic>(HiveBoxes.restoreJournal);
    await journal.put(BackupService.pendingRestoreJournalKey, {
      'format': 'invalid',
      'backup': 'private/corrupt.json',
    });
    await expectLater(
      BackupService.recoverInterruptedRestore(),
      throwsA(isA<StateError>()),
    );
    expect(history.containsKey('original'), isTrue);
    expect(journal.containsKey(BackupService.pendingRestoreJournalKey), isTrue);
    await expectLater(
      BackupService().restoreBackup({'settings': {}}),
      throwsA(isA<StateError>()),
    );
    expect(history.containsKey('original'), isTrue);
  });

  test('B1.8: successful restore clears journal before success', () async {
    final history = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    await history.put('previous', originalWorkout('previous'));
    await BackupService().restoreBackup({'settings': {}});
    expect(history.isEmpty, isTrue);
    expect(
      Hive.box<dynamic>(HiveBoxes.restoreJournal)
          .containsKey(BackupService.pendingRestoreJournalKey),
      isFalse,
    );
    expect(await BackupService.recoverInterruptedRestore(), isFalse);
  });

  test('B1.8: malformed import is rejected before writing journal', () async {
    final history = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    await history.put('previous', originalWorkout('previous'));
    await expectLater(
      BackupService().restoreBackup({
        'settings': {},
        'workouts': [
          {'id': 'duplicate'},
          {'id': 'duplicate'},
        ],
      }),
      throwsA(isA<FormatException>()),
    );
    expect(history.containsKey('previous'), isTrue);
    expect(
      Hive.box<dynamic>(HiveBoxes.restoreJournal)
          .containsKey(BackupService.pendingRestoreJournalKey),
      isFalse,
    );
  });

  test('cloud restoration refuses to start after the session changes', () async {
    final history = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    await history.put('original', originalWorkout('original'));
    await expectLater(
      BackupService().restoreBackup(
        {'settings': {}},
        allowCommit: () => false,
      ),
      throwsA(isA<StateError>()),
    );
    expect(history.containsKey('original'), isTrue);
    expect(Hive.box<dynamic>(HiveBoxes.restoreJournal)
        .containsKey(BackupService.pendingRestoreJournalKey), isFalse);
  });

  test('cloud restoration rolls back if account changes during disk writes',
      () async {
    final history = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    await history.put('original', originalWorkout('original'));
    var checks = 0;
    await expectLater(
      BackupService().restoreBackup(
        {'settings': {}},
        // The first two checks allow journaling and the destructive restore.
        // The third denies committing it after the account switches.
        allowCommit: () => ++checks < 3,
      ),
      throwsA(isA<StateError>()),
    );
    expect(checks, 3);
    expect(history.get('original')?.exercises.single.sets.first.weight, 50);
    expect(Hive.box<dynamic>(HiveBoxes.restoreJournal)
        .containsKey(BackupService.pendingRestoreJournalKey), isFalse);
    expect(await BackupService.recoverInterruptedRestore(), isFalse);
  });

  test('exports and new recovery writers are blocked while a restore owns the lock', () async {
    final service = BackupService();
    final history = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    await history.put('original', originalWorkout('original'));
    final expected = WorkoutRepository(history).getSession('original')!;
    final restore = service.restoreBackup({'settings': {}});
    expect(BackupService.isRestoreInProgress, isTrue);
    expect(service.createBackup, throwsStateError);
    final programBlocked = expectLater(
      ProgramDraftJournal.begin(['new-routine']), throwsStateError,
    );
    final timingBlocked = expectLater(
      WorkoutTimingJournal.correct(expected, expected.startedAt, 60, DateTime.now()),
      throwsStateError,
    );
    final historyBlocked = expectLater(
      WorkoutRepository(history).saveWorkoutSession(expected), throwsStateError,
    );
    final deletionBlocked = expectLater(
      WorkoutRepository(history).deleteIncompleteWorkoutSession(expected.id),
      throwsStateError,
    );
    await Future.wait([
      programBlocked, timingBlocked, historyBlocked, deletionBlocked, restore,
    ]);
    expect(BackupService.isRestoreInProgress, isFalse);
    expect(service.validateBackup(service.createBackup()).isValid, isTrue);
    expect(history.isEmpty, isTrue);
  });

  test('restore drains prior program writes and rejects new ones', () async {
    final programsBox = await Hive.openBox<dynamic>(HiveBoxes.trainingPrograms);
    final programs = TrainingProgramRepository(programsBox);
    final now = DateTime(2026, 12, 17);
    final program = TrainingProgram(
      id: 'before', name: 'Before', routineIds: ['routine'],
      createdAt: now, startedAt: now, targetSessionsPerWeek: 1,
      scheduleMode: ProgramScheduleMode.flexible,
    );
    final accepted = programs.save(program);
    // The accepted write must reach canonical metadata before the restore
    // snapshots it, even when restore takes the lock in the same turn.
    var checks = 0;
    final restore = BackupService().restoreBackup(
      {'settings': {}}, allowCommit: () => ++checks < 3,
    );
    final rejected = expectLater(
      programs.save(program.copyWith(id: 'late')), throwsStateError,
    );
    final rolledBack = expectLater(restore, throwsStateError);
    await Future.wait([accepted, rejected, rolledBack]);
    expect(programs.getById('before')?.toJson(), program.toJson());
    expect(programs.getById('late'), isNull);
  });

  test('pending restore blocks export and no-op legacy merge until recovered', () async {
    final service = BackupService();
    final journal = Hive.box<dynamic>(HiveBoxes.restoreJournal);
    final snapshot = service.createBackup();
    await journal.put(BackupService.pendingRestoreJournalKey, {
      'format': 'stk_haven_restore_journal_v1',
      'backup': snapshot,
    });
    expect(service.createBackup, throwsStateError);
    await expectLater(SettingsRepository(Hive.box<dynamic>(HiveBoxes.metadata))
        .saveSettings(const SettingsState()), throwsStateError);
    await expectLater(service.mergeLegacyRecords(), throwsStateError);
    expect(journal.containsKey(BackupService.pendingRestoreJournalKey), isTrue);
    expect(await BackupService.recoverInterruptedRestore(), isTrue);
    expect(service.validateBackup(service.createBackup()).isValid, isTrue);
  });

  test('private habit data remains local and survives rollback and restart', () async {
    final service = BackupService();
    final habits = Hive.box<dynamic>(HiveBoxes.habitTasks);
    final journal = Hive.box<dynamic>(HiveBoxes.restoreJournal);
    final local = <String, dynamic>{
      'task::local': {'id': 'local', 'visibility': 'private', 'notes': 'private task'},
      'completion::local': {'taskId': 'local', 'note': 'private completion'},
      'runtime::flag': {'value': DateTime.utc(2026, 12, 17)},
    };
    await habits.putAll(local);
    final exported = service.createBackup();
    expect(exported, isNot(contains('private task')));
    expect(exported, isNot(contains('private completion')));
    expect(exported, isNot(contains('runtime::flag')));

    Map<dynamic, dynamic>? interrupted;
    var checks = 0;
    await expectLater(service.restoreBackup({'settings': {}}, allowCommit: () {
      checks++;
      if (checks == 2) {
        final raw = journal.get(BackupService.pendingRestoreJournalKey) as Map;
        interrupted = Map<dynamic, dynamic>.from(raw);
        expect(raw['backup'], isNot(contains('private task')));
        expect(raw['local_habit_tasks'], local);
        expect(service.createBackup, throwsStateError);
      }
      // Reject after all destination writes, forcing real rollback.
      return checks < 3;
    }), throwsStateError);
    expect(checks, 3);
    expect(habits.toMap(), local);
    expect(journal.containsKey(BackupService.pendingRestoreJournalKey), isFalse);

    // Reintroduce the exact new journal written by the restore above and
    // simulate termination before rollback could run.
    await journal.put(BackupService.pendingRestoreJournalKey, interrupted!);
    await journal.flush();
    await habits.clear();
    await Hive.close();
    Hive.init(tempDir.path);
    await openRestoreBoxes();
    expect(await BackupService.recoverInterruptedRestore(), isTrue);
    expect(Hive.box<dynamic>(HiveBoxes.habitTasks).toMap(), local);
    expect(service.createBackup(), isNot(contains('private completion')));
  });

  test('malformed local-only rollback data fails closed', () async {
    final service = BackupService();
    final journal = Hive.box<dynamic>(HiveBoxes.restoreJournal);
    final history = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    final snapshot = service.createBackup();
    await history.put('keep', originalWorkout('keep'));
    await journal.put(BackupService.pendingRestoreJournalKey, {
      'format': 'stk_haven_restore_journal_v1',
      'backup': snapshot,
      'local_habit_tasks': 'invalid',
    });
    await expectLater(BackupService.recoverInterruptedRestore(), throwsStateError);
    expect(history.containsKey('keep'), isTrue);
    expect(journal.containsKey(BackupService.pendingRestoreJournalKey), isTrue);
  });

  test('successful external restore does not carry private notes to the new dataset', () async {
    final service = BackupService();
    final habits = Hive.box<dynamic>(HiveBoxes.habitTasks);
    await habits.put('task::old', {'id': 'old', 'notes': 'old local note'});
    await service.restoreBackup({
      'settings': {},
      'habitTasksStore': {'task::new': {'id': 'new', 'notes': ''}},
    });
    expect(habits.containsKey('task::old'), isFalse);
    expect(habits.containsKey('task::new'), isTrue);
    expect(service.createBackup(), isNot(contains('old local note')));
  });

  test('restore drains accepted settings, routine and private habit writes before rollback', () async {
    final service = BackupService();
    final metadata = Hive.box<dynamic>(HiveBoxes.metadata);
    final routines = RoutineRepository(Hive.box<HiveRoutine>(HiveBoxes.routines));
    final habitsBox = Hive.box<dynamic>(HiveBoxes.habitTasks);
    final habits = HabitTaskRepository(habitsBox);
    final exerciseSettings = ExercisePersonalSettingsRepository(metadata);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final settings = container.read(settingsProvider.notifier);
    final base = container.read(settingsProvider);
    final first = base.copyWith(timerSoundEnabled: false);
    final latest = first.copyWith(vibrationEnabled: false);
    final date = DateTime.utc(2026, 12, 19);
    final routine = Routine(id: 'record', name: 'Original', scheduledDays: [],
        exercises: [], createdAt: date);
    final task = HabitTask(id: 'reading', title: 'Lectura',
        createdAt: date, updatedAt: date, notes: 'local note');

    final accepted = [
      settings.updateSettings(first),
      settings.updateSettings(latest),
      routines.addRoutine(routine),
      routines.updateRoutine(routine.copyWith(name: 'Edited')),
      habits.saveTask(task),
      StudyPlanRepository(habitsBox).saveDraft('plan', 0, seconds: 12, read: true),
      exerciseSettings.save('one', const ExercisePersonalSettings(technicalNotes: 'one')),
      ExercisePersonalSettingsRepository(metadata).save('two',
          const ExercisePersonalSettings(technicalNotes: 'two')),
    ];
    expect(service.createBackup, throwsStateError);
    var checks = 0;
    final rollback = expectLater(service.restoreBackup({'settings': {}},
        allowCommit: () => ++checks < 3), throwsStateError);
    await Future.wait([...accepted, rollback]);
    expect(SettingsRepository(metadata).getSettings().toJson(), latest.toJson());
    expect(routines.getById('record')?.name, 'Edited');
    expect(habits.getTask(task.id)?.notes, 'local note');
    expect(StudyPlanRepository(habitsBox).loadDraft('plan', 0).seconds, 12);
    expect(exerciseSettings.getFor('one').technicalNotes, 'one');
    expect(exerciseSettings.getFor('two').technicalNotes, 'two');
    expect(service.validateBackup(service.createBackup()).isValid, isTrue);
  });

  test('restore refuses new repository writes while an accepted write drains', () async {
    final service = BackupService();
    final release = Completer<void>();
    final admitted = LocalRestoreWriteGate.run(() => release.future);
    final restore = service.restoreBackup({'settings': {}});
    final metadata = Hive.box<dynamic>(HiveBoxes.metadata);
    final habitsBox = Hive.box<dynamic>(HiveBoxes.habitTasks);
    final date = DateTime.utc(2026, 12, 19);
    final habits = HabitTaskRepository(habitsBox);
    try {
      expect(BackupService.isRestoreInProgress, isTrue);
      expect(service.createBackup, throwsStateError);
      await Future.wait([
        expectLater(SettingsRepository(metadata).saveSettings(const SettingsState()), throwsStateError),
        expectLater(UserExperienceProfileRepository(metadata).saveProfile(
            const UserExperienceProfile()), throwsStateError),
        expectLater(RoutineRepository(Hive.box<HiveRoutine>(HiveBoxes.routines))
            .deleteRoutine('old'), throwsStateError),
        expectLater(ExerciseRepository(Hive.box<HiveExercise>(HiveBoxes.exercises))
            .addExercise(Exercise(id: 'late', name: 'Late', muscleGroup: 'Other')), throwsStateError),
        expectLater(ExercisePersonalSettingsRepository(metadata).remove('old'), throwsStateError),
        expectLater(habits.saveTask(HabitTask(id: 'late', title: 'Late',
            createdAt: date, updatedAt: date)), throwsStateError),
        expectLater(habits.saveActiveStudyTimer(HabitStudyTimerState(
            taskId: 'late', targetSeconds: 60, updatedAt: date)), throwsStateError),
        expectLater(habits.deleteCompletion('old'), throwsStateError),
        expectLater(StudyPlanRepository(habitsBox).clearDraft('old', 0), throwsStateError),
      ]);
    } finally {
      release.complete();
      await Future.wait([admitted, restore]);
    }
    expect(habitsBox.isEmpty, isTrue);
    expect(Hive.box<HiveExercise>(HiveBoxes.exercises).isEmpty, isTrue);
    await SettingsRepository(metadata).saveSettings(const SettingsState());
    expect(service.validateBackup(service.createBackup()).isValid, isTrue);
  });

  test('a failed admitted write releases its lease and does not poison the next write', () async {
    final meta = Hive.box<dynamic>(HiveBoxes.metadata);
    final failure = expectLater(LocalRestoreWriteGate.enqueue<void>(meta, () async {
      throw StateError('synthetic write failure');
    }), throwsStateError);
    final saved = SettingsRepository(meta).saveSettings(const SettingsState(timerSoundEnabled: false));
    await Future.wait([failure, saved]);
    expect(SettingsRepository(meta).getSettings().timerSoundEnabled, isFalse);
    expect(BackupService().validateBackup(BackupService().createBackup()).isValid, isTrue);
  });

  test('exclusive ownership lease authorizes only its real Hive replacement', () async {
    installMemoryPreferences({DeviceDataOwnership.key: 'old-account'});
    addTearDown(() => CorePreferences.installFactory(null));
    final service = BackupService();
    final history = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    await history.put('old', originalWorkout('old'));
    final lease = await DeviceDataOwnership.beginRestore();
    try {
      await expectLater(service.restoreBackup({'settings': {}}), throwsStateError);
      expect(history.containsKey('old'), isTrue);
      await service.restoreBackup({'settings': {}}, ownershipLease: lease);
      expect(history.isEmpty, isTrue);
      await DeviceDataOwnership.markRestored('new-account', lease: lease,
          stillCurrent: () => true);
      expect(await DeviceDataOwnership.canPublish('new-account'), isFalse);
    } finally {
      DeviceDataOwnership.releaseRestore(lease);
    }
    expect(await DeviceDataOwnership.canPublish('new-account'), isTrue);
    expect(await DeviceDataOwnership.canPublish('old-account'), isFalse);
  });

  test('publication permit prevents direct storage replacement and legacy import', () async {
    installMemoryPreferences({DeviceDataOwnership.key: 'owner'});
    addTearDown(() => CorePreferences.installFactory(null));
    final service = BackupService();
    final history = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    await history.put('old', originalWorkout('old'));
    final permit = await DeviceDataOwnership.beginPublication('owner',
        stillCurrent: () => true);
    try {
      await expectLater(service.restoreBackup({'settings': {}}), throwsStateError);
      await expectLater(service.mergeLegacyRecords(workouts: [originalWorkout('new')]),
          throwsStateError);
      expect(history.keys, ['old']);
    } finally {
      DeviceDataOwnership.releasePublication(permit);
    }
    await service.restoreBackup({'settings': {}});
    expect(history.isEmpty, isTrue);
  });

  test('legacy import rolls back after the confirmed authority changes', () async {
    installMemoryPreferences({DeviceDataOwnership.key: 'old-account'});
    addTearDown(() => CorePreferences.installFactory(null));
    final history = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
    await history.put('old', originalWorkout('old'));
    final lease = await DeviceDataOwnership.beginRestore();
    try {
      var checks = 0;
      await expectLater(BackupService().mergeLegacyRecords(
        workouts: [originalWorkout('new')], ownershipLease: lease,
        allowCommit: () => ++checks < 3,
      ), throwsStateError);
      expect(checks, 3);
      expect(history.keys, ['old']);
      expect(await DeviceDataOwnership.owner(), DeviceDataOwnership.pendingRestore);
    } finally {
      DeviceDataOwnership.releaseRestore(lease);
    }
    expect(await DeviceDataOwnership.canPublish('old-account'), isFalse);
  });

  test('reflection migration and queued note finish before restore rollback', () async {
    final service = BackupService();
    final meta = Hive.box<dynamic>(HiveBoxes.metadata);
    final favorites = Hive.box<HiveFavoriteVerse>(HiveBoxes.favoriteVerses);
    const verse = Verse(book: 'Test', chapter: 1, verse: 1, text: 'Fixture');
    final date = DateTime.utc(2026, 12, 19);
    await favorites.put('old', HiveFavoriteVerse(id: verse.id, book: verse.book,
        chapter: verse.chapter, verse: verse.verse, text: verse.text, savedAt: date));
    final repository = ReflectionJournalRepository(meta, favorites: favorites);
    final id = repository.getEntries().single.id;
    final save = repository.saveVerse(verse: verse, mood: 'General', createdAt: date);
    final edit = ReflectionJournalRepository(meta, favorites: favorites)
        .updateNote(id, 'local fixture');
    expect(service.createBackup, throwsStateError);
    var checks = 0;
    final rollback = expectLater(service.restoreBackup({'settings': {}},
        allowCommit: () => ++checks < 3), throwsStateError);
    final rejected = expectLater(repository.delete(id), throwsStateError);
    await Future.wait([save, edit, rollback, rejected]);
    expect(repository.getEntries().single.note, 'local fixture');
    expect(favorites.isEmpty, isTrue);
  });

  test('restore repairs native habit and timer alerts after a late old schedule', () async {
    final habits = Hive.box<dynamic>(HiveBoxes.habitTasks);
    final old = _reminderTask('old');
    final kept = _reminderTask('new');
    final disabled = _reminderTask('disabled', enabled: false);
    await habits.put('task::old', old.toJson());
    final native = _NativeHabits()
      ..entered = Completer<void>()
      ..release = Completer<void>()
      ..active.add('orphan');
    final focus = _NativeFocus()
      ..deadline = DateTime.now().add(const Duration(minutes: 15));
    HabitTaskNotificationService.installBackend(native);
    FocusTimerNotificationService.installBackend(focus);
    final pending = HabitTaskNotificationService.scheduleNext(old);
    await native.entered!.future;
    final committing = Completer<void>();
    var checks = 0;
    final restoring = BackupService().restoreBackup({
      'settings': {},
      'habitTasksStore': {
        'task::new': kept.toJson(),
        'task::disabled': disabled.toJson(),
      },
    }, allowCommit: () {
      if (++checks == 3) committing.complete();
      return true;
    });
    await committing.future;
    expect(BackupService.isRestoreInProgress, isTrue);
    native.release!.complete();
    await pending;
    await restoring;
    expect(native.active, {'new'});
    expect(native.permissionFlags, [true, false]);
    expect(native.calls, isNot(contains('permission')));
    expect(native.calls.indexOf('schedule:old'),
        lessThan(native.calls.indexOf('cancel:old')));
    expect(focus.deadline, isNull);
    expect(focus.cancellations, 1);
    expect(habits.containsKey('task::old'), isFalse);
    expect(habits.containsKey('task::disabled'), isTrue);
    expect(Hive.box<dynamic>(HiveBoxes.restoreJournal)
        .containsKey(BackupService.pendingRestoreJournalKey), isFalse);
  });

  test('rollback reconciles against the original study timer and task data', () async {
    final repository = HabitTaskRepository(Hive.box<dynamic>(HiveBoxes.habitTasks));
    final original = _reminderTask('original');
    await repository.saveTask(original);
    final started = DateTime.now();
    await repository.saveActiveStudyTimer(HabitStudyTimerState(
      taskId: original.id, sessionId: 'local-study',
      targetSeconds: 600, runningSince: started, updatedAt: started,
      notifyOnEnd: true,
    ));
    final native = _NativeHabits()..active.add('wrong-dataset');
    final focus = _NativeFocus();
    HabitTaskNotificationService.installBackend(native);
    FocusTimerNotificationService.installBackend(focus);
    var checks = 0;
    await expectLater(BackupService().restoreBackup({
      'settings': {},
      'habitTasksStore': {'task::new': _reminderTask('new').toJson()},
    }, allowCommit: () => ++checks < 3), throwsStateError);
    expect(repository.getTask('original'), isNotNull);
    expect(repository.getTask('new'), isNull);
    expect(repository.getActiveStudyTimer()?.sessionId, 'local-study');
    expect(native.active, {'original'});
    expect(focus.deadline, isNotNull);
    expect(focus.deadline!.difference(started.add(const Duration(seconds: 600)))
        .inSeconds.abs(), lessThanOrEqualTo(1));
  });

  test('failed native repair does not rollback committed data; resume retries', () async {
    final repository = HabitTaskRepository(Hive.box<dynamic>(HiveBoxes.habitTasks));
    final native = _NativeHabits()
      ..active.add('old')
      ..failRepair = true;
    HabitTaskNotificationService.installBackend(native);
    await BackupService().restoreBackup({
      'settings': {},
      'habitTasksStore': {'task::new': _reminderTask('new').toJson()},
    });
    expect(repository.getTask('new'), isNotNull);
    expect(native.active, {'old'});
    native.failRepair = false;
    await HabitNotificationReconciliation.reconcile(repository, faithEnabled: false);
    expect(native.active, {'new'});
    expect(native.permissionFlags.every((value) => !value), isTrue);
  });

  test('restore drains favorite and location preference writes before rollback', () async {
    final metadata = Hive.box<dynamic>(HiveBoxes.metadata);
    final repository = ExerciseFavoritesRepository(metadata);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final gyms = container.read(gymProfilesProvider.notifier);
    final accepted = [
      repository.toggleFavorite('one'),
      ExerciseFavoritesRepository(metadata).toggleFavorite('two'),
      gyms.add('Local A'),
      gyms.add('Local B'),
    ];
    final service = BackupService();
    expect(service.createBackup, throwsStateError);
    var checks = 0;
    final rollback = expectLater(service.restoreBackup({'settings': {}},
        allowCommit: () => ++checks < 3), throwsStateError);
    final denied = expectLater(repository.toggleFavorite('late'), throwsStateError);
    await Future.wait([...accepted, rollback, denied]);
    expect(repository.getFavoriteIds(), {'one', 'two'});
    expect(GymProfiles.fromJson(metadata.get(GymProfiles.key)).names,
        containsAll(['Local A', 'Local B']));
    container.read(restoredDataInvalidatorProvider)();
    expect(container.read(gymProfilesProvider).names, containsAll(['Local A', 'Local B']));
  });

  test('restored invalidation clears cached favorites, notes and location preferences', () async {
    final metadata = Hive.box<dynamic>(HiveBoxes.metadata);
    await ExerciseFavoritesRepository(metadata).saveFavoriteIds({'old'});
    await ExercisePersonalSettingsRepository(metadata).save('old',
        const ExercisePersonalSettings(technicalNotes: 'local fixture'));
    await metadata.put(GymProfiles.key, const GymProfiles(names: ['Old place']).toJson());
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(exerciseFavoriteIdsProvider), {'old'});
    expect(container.read(exercisePersonalSettingsProvider), contains('old'));
    expect(container.read(gymProfilesProvider).names, contains('Old place'));

    await BackupService().restoreBackup({'settings': {
      ExerciseFavoritesRepository.storageKey: ['new'],
      GymProfiles.key: const GymProfiles(names: ['New place']).toJson(),
    }});
    container.read(restoredDataInvalidatorProvider)();
    expect(container.read(exerciseFavoriteIdsProvider), {'new'});
    expect(container.read(exercisePersonalSettingsProvider), isEmpty);
    expect(container.read(gymProfilesProvider).names, ['New place']);
  });

  test('profile migration does not overwrite a profile admitted first', () async {
    final metadata = Hive.box<dynamic>(HiveBoxes.metadata);
    final repo = UserExperienceProfileRepository(metadata);
    const explicit = UserExperienceProfile(faithPreference: FaithContentPreference.disabled);
    final saved = repo.saveProfile(explicit);
    final migrated = UserExperienceProfileRepository(metadata)
        .getOrMigrate(const SettingsState());
    await saved;
    expect((await migrated).faithEnabled, isFalse);
    expect(repo.getStoredProfile()?.faithEnabled, isFalse);
  });

  test('late verse configuration cannot survive a committed opt-out restore', () async {
    final metadata = Hive.box<dynamic>(HiveBoxes.metadata);
    await SettingsRepository(metadata).saveSettings(
        const SettingsState(dailyVerseNotifications: true));
    final native = _NativeDailyVerse()
      ..entered = Completer<void>()
      ..release = Completer<void>();
    DailyVerseSettingsService.installBackend(native);
    var persisted = false;
    final pending = expectLater(
      DailyVerseSettingsService.configure(true, persist: (_) async { persisted = true; }),
      throwsStateError,
    );
    await native.entered!.future;
    final committing = Completer<void>();
    var checks = 0;
    final restore = BackupService().restoreBackup({
      'settings': {
        SettingsRepository.storageKey:
            const SettingsState(dailyVerseNotifications: false).toJson(),
      },
    }, allowCommit: () {
      if (++checks == 3) committing.complete();
      return true;
    });
    await committing.future;
    native.release!.complete();
    await Future.wait([pending, restore]);
    expect(native.calls, ['configure:true', 'repair:false']);
    expect(native.active, isFalse);
    expect(persisted, isFalse);
    expect(SettingsRepository(metadata).getSettings().dailyVerseNotifications, isFalse);
  });

  test('verse preference write failure repairs native effect without another prompt', () async {
    final metadata = Hive.box<dynamic>(HiveBoxes.metadata);
    await SettingsRepository(metadata).saveSettings(
        const SettingsState(dailyVerseNotifications: false));
    final native = _NativeDailyVerse();
    DailyVerseSettingsService.installBackend(native);
    await expectLater(DailyVerseSettingsService.configure(true, persist: (_) async {
      throw StateError('simulated storage failure');
    }), throwsStateError);
    expect(native.calls, ['configure:true', 'repair:false']);
    expect(native.active, isFalse);
  });

  test('verse repair respects original consent on rollback and explicit faith opt-out', () async {
    final metadata = Hive.box<dynamic>(HiveBoxes.metadata);
    await SettingsRepository(metadata).saveSettings(
        const SettingsState(dailyVerseNotifications: true));
    final native = _NativeDailyVerse();
    DailyVerseSettingsService.installBackend(native);
    var checks = 0;
    await expectLater(BackupService().restoreBackup({'settings': {}},
        allowCommit: () => ++checks < 3), throwsStateError);
    expect(native.calls, ['repair:true']);
    expect(native.active, isTrue);
    await UserExperienceProfileRepository(metadata).saveProfile(
        const UserExperienceProfile(faithPreference: FaithContentPreference.disabled));
    await DailyVerseSettingsService.reconcileStored();
    expect(native.calls.last, 'repair:false');
    expect(native.active, isFalse);
    await metadata.delete(SettingsRepository.storageKey);
    await metadata.delete(UserExperienceProfileRepository.storageKey);
    await DailyVerseSettingsService.reconcileStored();
    expect(native.calls.last, 'repair:false');
    expect(native.active, isFalse);
  });

  test('B1.8: database startup recovery runs after opening typed boxes', () {
    final source = File('lib/database/hive/hive_database.dart')
        .readAsStringSync();
    final open = source.indexOf('Hive.openBox(HiveBoxes.restoreJournal)');
    final finished = source.indexOf('    ]);', open);
    final recovered = source.indexOf(
      'await BackupService.recoverInterruptedRestore();');
    expect(open, greaterThanOrEqualTo(0));
    expect(finished, greaterThan(open));
    expect(recovered, greaterThan(finished));
  });
}
