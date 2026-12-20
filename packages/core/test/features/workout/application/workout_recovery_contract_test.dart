import 'package:core/features/exercises/application/gym_context.dart';
import 'dart:io';

import 'package:core/database/hive/hive_adapters.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/database/hive/models/hive_routine.dart';
import 'package:core/database/hive/models/hive_workout_session.dart';
import 'package:core/database/hive/models/hive_personal_record.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/database/hive/models/hive_exercise.dart';
import 'package:core/features/exercises/data/exercise_repository.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/programs/application/program_rotation_coordinator.dart';
import 'package:core/features/programs/application/program_adaptation_policy.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/programs/data/training_program_repository.dart';
import 'package:core/features/routines/data/routine_repository.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/workout/data/active_workout_repository.dart';
import 'package:core/features/workout/data/workout_repository.dart';
import 'package:core/features/workout/data/workout_operation_journal.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/core/services/backup_service.dart';
import 'package:core/features/workout/application/workout_set_record_status.dart';
import 'package:riverpod/riverpod.dart';
import 'package:test/test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory tempDirectory;
  late Box<dynamic> activeWorkoutBox;
  late Box<HiveWorkoutSession> historyBox;
  late Box<HiveRoutine> routinesBox;

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'stk_haven_workout_recovery_',
    );
    Hive.init(tempDirectory.path);
    registerHiveAdapters();
    await Hive.openBox<dynamic>(HiveBoxes.metadata);
    await Hive.openBox<dynamic>(HiveBoxes.trainingPrograms);
    await Hive.openBox<dynamic>(HiveBoxes.restoreJournal);
    await Hive.openBox<HivePersonalRecord>(HiveBoxes.personalRecords);
    activeWorkoutBox = await Hive.openBox<dynamic>(HiveBoxes.activeWorkout);
    historyBox = await Hive.openBox<HiveWorkoutSession>(
      HiveBoxes.history,
    );
    routinesBox = await Hive.openBox<HiveRoutine>(
      'workout_recovery_routines_test',
    );
  });

  setUp(() async {
    await activeWorkoutBox.clear();
    await historyBox.clear();
    await routinesBox.clear();
    await Hive.box<dynamic>(HiveBoxes.metadata).clear();
    await Hive.box<dynamic>(HiveBoxes.trainingPrograms).clear();
    await Hive.box<dynamic>(HiveBoxes.restoreJournal).clear();
    await Hive.box<HivePersonalRecord>(HiveBoxes.personalRecords).clear();
  });

  tearDownAll(() async {
    await Hive.close();
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test(
    'incomplete workout draft reopens with the same session id and progress',
    () async {
      final incomplete = _session(complete: false);
      await ActiveWorkoutRepository(activeWorkoutBox).saveDraft(incomplete);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final resumed = container.read(activeWorkoutProvider);
      expect(resumed.session, isNotNull);
      expect(resumed.session!.id, incomplete.id);
      expect(resumed.session!.routineId, incomplete.routineId);
      expect(resumed.globalTimerSeconds, greaterThanOrEqualTo(0));
      expect(
        resumed.session!.exercises.single.sets.map((set) => set.completed),
        [true, false],
      );

      final persisted = ActiveWorkoutRepository(activeWorkoutBox).getDraft();
      expect(persisted, isNotNull);
      expect(persisted!.id, incomplete.id);
      expect(persisted.exercises.single.sets.map((set) => set.completed), [
        true,
        false,
      ]);
    },
  );

  test('draft keeps session notes and recorded timing, including after reopen', () async {
    final original = _session(complete: false);
    final session = WorkoutSession(id: original.id, routineId: original.routineId,
      routineNameSnapshot: original.routineNameSnapshot, startedAt: original.startedAt,
      finishedAt: original.finishedAt, durationSeconds: original.durationSeconds,
      notes: 'Registro de la sesión', exercises: original.exercises);
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    await drafts.createDraft(session);
    final restored = drafts.getDraft()!;
    expect(restored.notes, session.notes);
    expect(restored.finishedAt, session.finishedAt);
    expect(restored.durationSeconds, session.durationSeconds);
  });

  test('same-ID summary never overwrites newer recorded sets', () async {
    final historical = _session(complete: false);
    await WorkoutRepository(historyBox).saveWorkoutSession(historical);
    await ActiveWorkoutRepository(activeWorkoutBox).createDraft(_session(complete: true));
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(activeWorkoutProvider.notifier);
    await notifier.resumeSavedWorkout(historical);
    final current = container.read(activeWorkoutProvider).session!;
    expect(current.exercises.single.sets.every((s) => s.completed), isTrue);
    expect(ActiveWorkoutRepository(activeWorkoutBox).getDraft()!
        .exercises.single.sets.every((s) => s.completed), isTrue);
  });

  test('resume reads current history and rejects deleted or completed sessions', () async {
    final historical = _session(complete: false);
    final history = WorkoutRepository(historyBox);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(activeWorkoutProvider.notifier);
    await expectLater(notifier.resumeSavedWorkout(historical), throwsStateError);
    await history.saveWorkoutSession(_session(complete: true));
    await expectLater(notifier.resumeSavedWorkout(historical), throwsStateError);
    expect(ActiveWorkoutRepository(activeWorkoutBox).hasDraft, isFalse);
  });

  test('confirmed discard is replayed by ID and cannot remove another session', () async {
    final historical = _session(complete: false);
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    final history = WorkoutRepository(historyBox);
    await drafts.createDraft(historical);
    await history.saveWorkoutSession(historical);
    final records = Hive.box<HivePersonalRecord>(HiveBoxes.personalRecords);
    for (final id in [historical.id, 'unrelated']) {
      await records.put(id, HivePersonalRecord(id: id, workoutSessionId: id,
        exerciseId: 'bench-press', exerciseNameSnapshot: 'Press banca',
        type: HivePRType.maxWeight, previousValue: 40, newValue: 50,
        achievedAt: historical.finishedAt));
    }
    await WorkoutOperationJournal.beginDiscard(historical.id);
    expect(WorkoutOperationGuard.hasPendingWorkout, isTrue);
    expect(BackupService().createBackup, throwsStateError);
    await WorkoutOperationJournal.recoverOnStartup();
    await WorkoutOperationJournal.recoverOnStartup();
    expect(drafts.hasDraft, isFalse);
    expect(history.getSession(historical.id), isNull);
    expect(records.keys, orderedEquals(['unrelated']));
    expect(WorkoutOperationGuard.hasPendingWorkout, isFalse);
  });

  test('frozen finish blocks edits and preserves exact recorded timing', () async {
    final session = _session(complete: false);
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    await drafts.createDraft(session);
    await WorkoutOperationJournal.beginFinish(session);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(activeWorkoutProvider.notifier);
    notifier.updateExerciseNotes(0, 'No debe sobrescribirse');
    expect(notifier.hasPendingFinalization, isTrue);
    expect(container.read(activeWorkoutProvider).session!.exercises.single.notes, isEmpty);
    expect(WorkoutOperationJournal.pendingFinish!.finishedAt, session.finishedAt);
    await expectLater(notifier.cancelWorkout(), throwsStateError);
    expect(drafts.hasDraft, isTrue);
  });

  test('tentative program update is restored when launch never creates its draft', () async {
    final repo = TrainingProgramRepository.fromHive();
    final original = TrainingProgram(id: 'launch-plan', name: 'Plan anterior',
      routineIds: const ['upper-a'], createdAt: DateTime(2026, 9, 1),
      startedAt: DateTime(2026, 9, 1), durationWeeks: 8);
    final next = TrainingProgram(id: original.id, name: 'Cambio tentativo',
      routineIds: original.routineIds, createdAt: original.createdAt,
      startedAt: original.startedAt, durationWeeks: 8);
    await repo.save(original);
    await WorkoutOperationJournal.beginLaunch('launch-id');
    await repo.update(original.id, (_) => next,
      beforePersist: (before, after) =>
          WorkoutOperationJournal.recordLaunchReservation('launch-id', before, after));
    expect(repo.getById(original.id)!.name, next.name);
    await WorkoutOperationJournal.recoverOnStartup();
    expect(repo.getById(original.id)!.name, original.name);
    expect(WorkoutOperationGuard.hasPendingWorkout, isFalse);
  });

  test('recovery retains an already-created launch draft and removes the intent', () async {
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    final original = _session(complete: false);
    await WorkoutOperationJournal.beginLaunch(original.id);
    await drafts.createDraft(original);
    await WorkoutOperationJournal.recoverOnStartup();
    expect(drafts.getDraft()!.id, original.id);
    expect(WorkoutOperationGuard.hasPendingWorkout, isFalse);
  });

  test('replacement preview and rollback leave the original slot and draft intact', () async {
    final old = _session(complete: false);
    final now = DateTime.now();
    final routine = Routine(id: old.routineId!, name: old.routineNameSnapshot,
      scheduledDays: const [], exercises: const [], createdAt: now);
    final routineRepo = RoutineRepository(routinesBox);
    await routineRepo.addRoutine(routine);
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    final history = WorkoutRepository(historyBox);
    await drafts.createDraft(old);
    await history.saveWorkoutSession(old);
    final programs = TrainingProgramRepository.fromHive();
    final plan = ProgramAdaptationPolicy.bind(
      TrainingProgram(id: 'replace-plan', name: 'Plan', routineIds: [routine.id],
        createdAt: now, startedAt: now, scheduleMode: ProgramScheduleMode.flexible,
        targetSessionsPerWeek: 1, isActive: true),
      [routine], old.id, routine.id, now,
    );
    await programs.save(plan);
    final oldSlot = plan.adaptation!.bindings[old.id]!;
    final container = ProviderContainer(overrides: [
      routineRepositoryProvider.overrideWithValue(routineRepo),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(activeWorkoutProvider.notifier);
    final expected = container.read(activeWorkoutProvider).session!;
    final preview = container.read(replacementProgramSessionProvider(old.id));
    expect(preview?.occurrenceId, oldSlot);
    expect(programs.getActive()!.adaptation!.bindings[old.id], oldSlot);

    await notifier.beginWorkoutReplacement('replacement-rollback', expected);
    await container.read(trainingProgramListProvider.notifier).bindWorkoutStart(
      routine.id, occurrenceId: oldSlot, sessionId: 'replacement-rollback');
    expect(programs.getActive()!.adaptation!.bindings,
      {'replacement-rollback': oldSlot});
    // Simulated cancellation before the single-key draft swap.
    await notifier.settleWorkoutLaunch('replacement-rollback');
    expect(programs.getActive()!.adaptation!.bindings, {old.id: oldSlot});
    expect(drafts.getDraft()!.id, old.id);
    expect(history.getSession(old.id), isNotNull);
    expect(container.read(activeWorkoutProvider).session!.id, old.id);
    expect(WorkoutOperationGuard.hasPendingWorkout, isFalse);
  });

  test('aborted replacement rolls back the tentative calendar advance and rest day', () async {
    final old = _session(complete: false);
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    await drafts.createDraft(old);
    final monday = DateTime(2026, 11, 23);
    final wed = DateTime(2026, 11, 25, 9);
    final thursday = DateTime(2026, 11, 26);
    final base = TrainingProgram(id: 'advance-replacement', name: 'Plan',
      routineIds: const ['upper-a'], createdAt: monday, startedAt: monday,
      scheduleMode: ProgramScheduleMode.continuous,
      trainingWeekdays: const {DateTime.thursday}, targetSessionsPerWeek: 1);
    final original = ProgramAdaptationPolicy.bind(base, const [], old.id, 'upper-a',
      wed, independent: true);
    final repo = TrainingProgramRepository.fromHive();
    await repo.save(original);
    final released = ProgramAdaptationPolicy.releaseWorkoutBinding(original, old.id);
    final slot = ProgramAdaptationPolicy.nextOccurrence(released, const [], wed)!;
    final advanced = ProgramAdaptationPolicy.advance(released, const [], slot.id,
      wed, thursday);
    final reserved = ProgramAdaptationPolicy.bind(advanced, const [], 'new-advance',
      'upper-a', wed, slotId: slot.id);
    await WorkoutOperationJournal.beginReplacement('new-advance', drafts.getDraft()!);
    await repo.update(original.id, (_) => reserved,
      beforePersist: (before, after) =>
          WorkoutOperationJournal.recordLaunchReservation('new-advance', before, after));
    expect(repo.getActive()!.adaptation!.unavailableDays, contains(thursday));
    await WorkoutOperationJournal.recoverOnStartup();
    expect(repo.getActive()!.toJson(), original.toJson());
    expect(drafts.getDraft()!.id, old.id);
    expect(WorkoutOperationGuard.hasPendingWorkout, isFalse);
  });

  test('confirmed replacement transfers the same slot and cleans only the old identity', () async {
    final old = _session(complete: false);
    final now = DateTime.now();
    final routine = Routine(id: old.routineId!, name: old.routineNameSnapshot,
      scheduledDays: const [], exercises: const [], createdAt: now);
    final routineRepo = RoutineRepository(routinesBox);
    await routineRepo.addRoutine(routine);
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    final history = WorkoutRepository(historyBox);
    await drafts.createDraft(old);
    await history.saveWorkoutSession(old);
    final programs = TrainingProgramRepository.fromHive();
    final plan = ProgramAdaptationPolicy.bind(
      TrainingProgram(id: 'replace-plan', name: 'Plan', routineIds: [routine.id],
        createdAt: now, startedAt: now, scheduleMode: ProgramScheduleMode.flexible,
        targetSessionsPerWeek: 1, isActive: true),
      [routine], old.id, routine.id, now,
    );
    await programs.save(plan);
    final slot = plan.adaptation!.bindings[old.id]!;
    final container = ProviderContainer(overrides: [
      routineRepositoryProvider.overrideWithValue(routineRepo),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(activeWorkoutProvider.notifier);
    final expected = container.read(activeWorkoutProvider).session!;
    await notifier.beginWorkoutReplacement('replacement-commit', expected);
    await container.read(trainingProgramListProvider.notifier).bindWorkoutStart(
      routine.id, occurrenceId: slot, sessionId: 'replacement-commit');
    await notifier.replaceWorkoutPersisted(routine, const [], expected: expected,
      sessionId: 'replacement-commit', startedAt: now, prefillFromExerciseMemory: false);
    expect(drafts.getDraft()!.id, 'replacement-commit');
    // History cleanup must not have run before the durable draft swap.
    expect(history.getSession(old.id), isNotNull);
    await notifier.settleWorkoutLaunch('replacement-commit');
    expect(history.getSession(old.id), isNull);
    expect(drafts.getDraft()!.id, 'replacement-commit');
    expect(container.read(activeWorkoutProvider).session!.id, 'replacement-commit');
    expect(programs.getActive()!.adaptation!.bindings, {'replacement-commit': slot});
    expect(WorkoutOperationGuard.hasPendingWorkout, isFalse);
  });

  test('replacement startup recovery preserves new draft and removes only old linked data', () async {
    final old = _session(complete: false);
    final next = WorkoutSession(id: 'new-draft', routineNameSnapshot: 'Nueva',
      startedAt: old.startedAt, finishedAt: old.finishedAt, durationSeconds: 0,
      exercises: const []);
    final other = WorkoutSession(id: 'unrelated-history', routineNameSnapshot: 'Otra',
      startedAt: old.startedAt, finishedAt: old.finishedAt, durationSeconds: 600,
      exercises: _session(complete: true).exercises);
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    final history = WorkoutRepository(historyBox);
    await drafts.createDraft(old);
    await history.saveWorkoutSession(old);
    await history.saveWorkoutSession(other);
    final metadata = Hive.box<dynamic>(HiveBoxes.metadata);
    await metadata.put('recovery_session_v1_${old.id}', {'adapted': true});
    await metadata.put('recovery_session_v1_${next.id}', {'adapted': false});
    final records = Hive.box<HivePersonalRecord>(HiveBoxes.personalRecords);
    for (final id in [old.id, other.id]) {
      await records.put(id, HivePersonalRecord(id: id, workoutSessionId: id,
        exerciseId: 'bench-press', exerciseNameSnapshot: 'Press banca',
        type: HivePRType.maxWeight, previousValue: 40, newValue: 50,
        achievedAt: old.finishedAt));
    }
    await WorkoutOperationJournal.beginReplacement(next.id, drafts.getDraft()!);
    await drafts.replaceDraft(drafts.getDraft()!, next);
    await drafts.flush();
    expect(await drafts.updateDraft(old), isFalse);
    await WorkoutOperationJournal.recoverOnStartup();
    await WorkoutOperationJournal.recoverOnStartup();
    expect(drafts.getDraft()!.id, next.id);
    expect(history.getSession(old.id), isNull);
    expect(history.getSession(other.id), isNotNull);
    expect(records.keys, orderedEquals([other.id]));
    expect(metadata.containsKey('recovery_session_v1_${old.id}'), isFalse);
    expect(metadata.containsKey('recovery_session_v1_${next.id}'), isTrue);
    expect(WorkoutOperationGuard.hasPendingWorkout, isFalse);
  });

  test('stale or completed draft cannot be replaced', () async {
    final old = _session(complete: false);
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    await drafts.createDraft(old);
    final reviewed = drafts.getDraft()!;
    await drafts.updateDraft(_session(complete: true));
    await expectLater(WorkoutOperationJournal.beginReplacement('stale', reviewed),
      throwsStateError);
    expect(drafts.getDraft()!.exercises.single.sets.every((s) => s.completed), isTrue);
    await WorkoutRepository(historyBox).saveWorkoutSession(_session(complete: true));
    await expectLater(WorkoutOperationJournal.beginReplacement('completed', drafts.getDraft()!),
      throwsStateError);
    expect(drafts.getDraft()!.id, old.id);
    expect(WorkoutRepository(historyBox).getSession(old.id), isNotNull);
    expect(WorkoutOperationGuard.hasPendingWorkout, isFalse);
  });

  test('atomic swap requires matching intent and rejects changes after confirmation', () async {
    final old = _session(complete: false);
    final next = WorkoutSession(id: 'new-draft', routineNameSnapshot: 'Nueva',
      startedAt: old.startedAt, finishedAt: old.finishedAt, durationSeconds: 0,
      exercises: const []);
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    await drafts.createDraft(old);
    final reviewed = drafts.getDraft()!;
    await expectLater(drafts.replaceDraft(reviewed, next), throwsStateError);
    await WorkoutOperationJournal.beginReplacement(next.id, reviewed);
    // A low-level write arriving after the dialog cannot be lost.
    await drafts.updateDraft(_session(complete: true));
    await expectLater(drafts.replaceDraft(reviewed, next), throwsStateError);
    await WorkoutOperationJournal.recoverOnStartup();
    expect(drafts.getDraft()!.id, old.id);
    expect(drafts.getDraft()!.exercises.single.sets.every((s) => s.completed), isTrue);
  });

  test('completed history survives process interruption after final draft clear', () async {
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    final session = _session(complete: true);
    await drafts.createDraft(session);
    await WorkoutOperationJournal.beginFinish(session);
    await WorkoutRepository(historyBox).saveWorkoutSession(session);
    await drafts.clearDraftFor(session.id);
    await WorkoutOperationJournal.recoverOnStartup();
    expect(drafts.hasDraft, isFalse);
    expect(WorkoutRepository(historyBox).getSession(session.id), isNotNull);
    expect(WorkoutOperationGuard.hasPendingWorkout, isFalse);
  });

  test('restore and legacy merge reject an active draft without altering it', () async {
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    final session = _session(complete: false);
    await drafts.createDraft(session);
    final backup = BackupService();
    await expectLater(backup.restoreBackup(<String, dynamic>{}), throwsStateError);
    await expectLater(backup.mergeLegacyRecords(), throwsStateError);
    expect(drafts.getDraft()!.id, session.id);
    expect(BackupService.isRestoreInProgress, isFalse);
  });

  test('identity-checked draft transitions share a queue across wrappers', () async {
    final first = ActiveWorkoutRepository(activeWorkoutBox);
    final second = ActiveWorkoutRepository(activeWorkoutBox);
    final original = _session(complete: false);
    final replacement = WorkoutSession(
      id: 'new-session',
      routineNameSnapshot: 'Nueva',
      startedAt: original.startedAt,
      finishedAt: original.finishedAt,
      durationSeconds: 0,
      exercises: const [],
    );
    await first.createDraft(original);
    await expectLater(second.createDraft(replacement), throwsStateError);
    expect(first.getDraft()!.id, original.id);
    final save = first.updateDraft(_session(complete: true));
    final clear = second.clearDraftFor(original.id);
    final stale = first.updateDraft(original);
    expect(await save, isTrue);
    expect(await clear, isTrue);
    expect(await stale, isFalse);
    expect(first.getDraft(), isNull);
    await second.createDraft(replacement);
    expect(await first.updateDraft(original), isFalse);
    expect(await first.clearDraftFor(original.id), isFalse);
    expect(second.getDraft()!.id, replacement.id);
  });

  test('durable launch rejects a second session and stale resume', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(activeWorkoutProvider.notifier);
    final routine = Routine(
      id: 'test-routine',
      name: 'Rutina',
      scheduledDays: const [],
      exercises: const [],
      createdAt: DateTime(2026, 9, 20),
    );
    await notifier.startWorkoutPersisted(routine, const [],
      sessionId: 'durable-start', prefillFromExerciseMemory: false);
    final stored = ActiveWorkoutRepository(activeWorkoutBox).getDraft();
    expect(stored!.id, 'durable-start');
    expect(container.read(activeWorkoutProvider).session!.id, stored.id);
    await expectLater(notifier.startWorkoutPersisted(routine, const [],
      sessionId: 'second-start', prefillFromExerciseMemory: false), throwsStateError);
    await expectLater(notifier.resumeSavedWorkout(_session(complete: false)), throwsStateError);
    expect(ActiveWorkoutRepository(activeWorkoutBox).getDraft()!.id, stored.id);
    expect(container.read(activeWorkoutProvider).session!.id, stored.id);
  });

  test('free launch persists a session without a phantom routine or reservation', () async {
    final container=ProviderContainer();
    addTearDown(container.dispose);
    final notifier=container.read(activeWorkoutProvider.notifier);
    final now=DateTime(2026,12,19,12);
    final routine=Routine.freeSession(now);
    await WorkoutOperationJournal.beginLaunch('free-session');
    await notifier.startWorkoutPersisted(routine,const [],sessionId:'free-session',
      startedAt:now,prefillFromExerciseMemory:false,gymContext:const GymSessionSelection(gymName:'Visita'));
    await notifier.settleWorkoutLaunch('free-session');
    final persisted=ActiveWorkoutRepository(activeWorkoutBox).getDraft()!;
    expect(persisted.routineId,isNull);
    expect(persisted.gymNameSnapshot,'Visita');
    expect(persisted.exercises,isEmpty);
    expect(persisted.id,'free-session');
    expect(routinesBox.isEmpty,isTrue);
    expect(WorkoutOperationGuard.hasPendingWorkout,isFalse);
  });

  test('failed initial draft write does not publish a phantom session', () async {
    final container = ProviderContainer(overrides: [
      activeWorkoutRepositoryProvider.overrideWithValue(
        _FailingCreateRepository(activeWorkoutBox)),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(activeWorkoutProvider.notifier);
    final routine = Routine(
      id: 'test-routine',
      name: 'Rutina',
      scheduledDays: const [],
      exercises: const [],
      createdAt: DateTime(2026, 9, 20),
    );
    await expectLater(notifier.startWorkoutPersisted(routine, const [],
      prefillFromExerciseMemory: false), throwsStateError);
    expect(container.read(activeWorkoutProvider).isActive, isFalse);
    expect(ActiveWorkoutRepository(activeWorkoutBox).hasDraft, isFalse);
  });

  test('expired restored rest is cleared in state and the matching draft', () async {
    final original = _session(complete: false);
    final expired = WorkoutSession(
      id: original.id,
      routineId: original.routineId,
      routineNameSnapshot: original.routineNameSnapshot,
      startedAt: original.startedAt,
      finishedAt: original.finishedAt,
      durationSeconds: original.durationSeconds,
      exercises: original.exercises,
      currentRestEndsAt: DateTime(2000, 1, 1),
    );
    final repository = ActiveWorkoutRepository(activeWorkoutBox);
    await repository.createDraft(expired);
    final activity = repository.lastActivityAt;
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final restored = container.read(activeWorkoutProvider);
    expect(restored.isResting, isFalse);
    expect(restored.restTimerSeconds, 0);
    expect(restored.session!.currentRestEndsAt, isNull);
    await repository.waitForWrites();
    expect(repository.getDraft()!.currentRestEndsAt, isNull);
    expect(repository.lastActivityAt, activity);
  });

  test(
    'completing a resumed session replaces history and advances once',
    () async {
      final repository = WorkoutRepository(historyBox);
      final partial = _session(complete: false);
      final completed = _session(complete: true);
      final program = TrainingProgram(
        id: 'program',
        name: 'Upper / Lower',
        routineIds: const ['upper-a', 'lower-a'],
        createdAt: DateTime(2026, 9, 1),
        startedAt: DateTime(2026, 9, 1),
        durationWeeks: 8,
      );

      await repository.saveWorkoutSession(partial);
      final beforeCompletion = repository.getAllSessions();
      expect(beforeCompletion, hasLength(1));
      expect(
        ProgramRotationCoordinator.reconcile(
          program,
          beforeCompletion,
        ).completions,
        isEmpty,
      );

      await repository.saveWorkoutSession(completed);
      final afterCompletion = repository.getAllSessions();
      expect(afterCompletion, hasLength(1));
      expect(afterCompletion.single.id, partial.id);
      expect(
        afterCompletion.single.exercises.single.sets.every(
          (set) => set.completed,
        ),
        isTrue,
      );

      final reconciled = ProgramRotationCoordinator.reconcile(
        program,
        afterCompletion,
      );
      expect(reconciled.completions, hasLength(1));
      expect(reconciled.completions.single.workoutSessionId, partial.id);
      expect(reconciled.nextRoutineId, 'lower-a');

      final replayed = ProgramRotationCoordinator.reconcile(
        reconciled,
        afterCompletion,
      );
      expect(replayed.completions, hasLength(1));
      expect(replayed.nextRoutineId, 'lower-a');
    },
  );

  test('nonmass and original movement survive draft and history serialization',()async{
    final original=_session(complete:true);
    final base=Exercise(id:'bench-press',name:'Press banca',muscleGroup:'Pecho');
    final machine=EquipmentIdentity.nonMass(EquipmentIdentity.create(base,'Habitual','A'),levels:true);
    final exercise=original.exercises.single.copyWith(exerciseId:machine.id,plannedExerciseId:'planned',
      exerciseNameSnapshot:machine.name,unilateral:true,sets:const [
        WorkoutSet(weight:0,reps:7,completed:true,leftCompleted:true,rightCompleted:true,
          leftWeight:0,rightWeight:0,leftReps:8,rightReps:7,leftResistanceLabel:'4',rightResistanceLabel:'3'),
        WorkoutSet(weight:0,reps:0,completed:false,recordedOutcome:'skipped'),
      ]);
    final session=WorkoutSession(id:original.id,routineId:original.routineId,
      routineNameSnapshot:original.routineNameSnapshot,gymNameSnapshot:'Habitual',
      startedAt:original.startedAt,finishedAt:original.finishedAt,durationSeconds:original.durationSeconds,exercises:[exercise]);
    await ActiveWorkoutRepository(activeWorkoutBox).saveDraft(session);
    final draft=ActiveWorkoutRepository(activeWorkoutBox).getDraft()!;
    expect(draft.exercises.single.plannedExerciseId,'planned');
    expect(draft.exercises.single.sets.first.leftResistanceLabel,'4');
    await WorkoutRepository(historyBox).saveWorkoutSession(draft);
    final restored=WorkoutRepository(historyBox).getAllSessions().single;
    expect(restored.exercises.single.plannedExerciseId,'planned');
    expect(restored.exercises.single.sets.first.rightResistanceLabel,'3');
    expect(restored.exercises.single.sets.first.performedVolume,0);
    expect(restored.exercises.single.sets.last.recordedOutcome,'skipped');
    expect(restored.gymNameSnapshot,'Habitual');
  });

  test('gym profiles persist independently of session-only visits',()async{
    final container=ProviderContainer();
    addTearDown(container.dispose);
    final notifier=container.read(gymProfilesProvider.notifier);
    await notifier.add('Habitual',habitual:true);
    await notifier.add('Alternativo');
    await notifier.add(' habitual ');
    expect(container.read(gymProfilesProvider).names,['Habitual','Alternativo']);
    expect(container.read(gymProfilesProvider).habitual,'Habitual');
    final stored=GymProfiles.fromJson(Hive.box<dynamic>(HiveBoxes.metadata).get(GymProfiles.key));
    expect(stored.habitual,'Habitual');
    final base=Exercise(id:'press',name:'Press',muscleGroup:'Pecho');
    final machine=EquipmentIdentity.create(base,'Habitual','A');
    await notifier.remember('Habitual',{base.id:machine.id},[base,machine]);
    expect(container.read(gymProfilesProvider).confirmedPreferences('Habitual',[base,machine]),{base.id:machine.id});
    await notifier.remove('Alternativo');
    expect(container.read(gymProfilesProvider).names,['Habitual']);
    expect(container.read(gymProfilesProvider).confirmedPreferences('Habitual',[base,machine]),{base.id:machine.id});
  });

  test('equipment context survives catalog, draft and history round trip',()async{
    final box=await Hive.openBox<HiveExercise>('equipment_identity_roundtrip');
    final catalog=ExerciseRepository(box);
    final base=Exercise(id:'bench-press',name:'Press banca',muscleGroup:'Pecho');
    final variant=EquipmentIdentity.create(base,'Gimnasio alternativo','Máquina 2');
    await catalog.addExercise(base);
    await catalog.addExercise(variant);
    expect(catalog.getExerciseById(variant.id)!.name,variant.name);
    final original=_session(complete:false);
    final pending=original.exercises.single.copyWith(sets:[
      const WorkoutSet(weight:60,reps:10,completed:false),
    ]);
    final changed=EquipmentIdentity.changePending(pending,variant);
    final draft=WorkoutSession(id:original.id,routineId:original.routineId,
      routineNameSnapshot:original.routineNameSnapshot,startedAt:original.startedAt,
      finishedAt:original.finishedAt,durationSeconds:original.durationSeconds,exercises:[changed],gymNameSnapshot:'Gimnasio alternativo');
    await ActiveWorkoutRepository(activeWorkoutBox).saveDraft(draft);
    final restored=ActiveWorkoutRepository(activeWorkoutBox).getDraft()!;
    expect(restored.exercises.single.exerciseId,variant.id);
    expect(restored.exercises.single.exerciseNameSnapshot,variant.name);
    expect(restored.routineId,original.routineId);
    expect(restored.gymNameSnapshot,'Gimnasio alternativo');
    await WorkoutRepository(historyBox).saveWorkoutSession(restored);
    final saved=WorkoutRepository(historyBox).getAllSessions().single;
    expect(saved.exercises.single.exerciseId,variant.id);
    expect(saved.exercises.single.exerciseNameSnapshot,variant.name);
    expect(saved.routineId,original.routineId);
    expect(saved.gymNameSnapshot,'Gimnasio alternativo');
    await WorkoutRepository(historyBox).updateSessionNote(saved.id,'Nota');
    expect(WorkoutRepository(historyBox).getSession(saved.id)!.gymNameSnapshot,'Gimnasio alternativo');
    await box.close();
  });

  test('timing correction preserves history identity and program credit across weeks',()async{
    final original=_session(complete:true);
    final history=WorkoutRepository(historyBox);
    await history.saveWorkoutSession(original);
    final programs=TrainingProgramRepository.fromHive();
    final base=TrainingProgram(id:'p',name:'Plan',routineIds:['upper-a','lower-a'],
      createdAt:DateTime(2026,9,1),startedAt:DateTime(2026,9,1));
    final plan=ProgramRotationCoordinator.reconcile(base,[original]);
    await programs.save(plan);
    final start=DateTime(2026,9,21,18), now=DateTime(2026,9,22,9);
    final corrected=await WorkoutTimingJournal.correct(original,start,75,now);
    expect(corrected.id,original.id);
    expect(corrected.finishedAt,DateTime(2026,9,21,19,15));
    expect(corrected.exercises.single.sets.map((s)=>s.weight),original.exercises.single.sets.map((s)=>s.weight));
    expect(history.getAllSessions(),hasLength(1));
    final saved=programs.getById('p')!;
    expect(saved.completions.single.completedAt,corrected.finishedAt);
    expect(saved.completionsInLocalWeek(original.finishedAt),hasLength(1));
    expect(saved.completionsInLocalWeek(corrected.finishedAt),isEmpty);
    expect(saved.nextRotationIndex,plan.nextRotationIndex);
    expect(ProgramRotationCoordinator.reconcile(saved,[corrected]).completions,hasLength(1));
    expect(Hive.box<dynamic>(HiveBoxes.restoreJournal).containsKey(WorkoutTimingJournal.key),isFalse);
    await expectLater(WorkoutTimingJournal.correct(original,start,75,now),throwsStateError);
    expect((await WorkoutTimingJournal.correct(corrected,start,75,now)).id,original.id);
  });

  test('startup rolls forward a persisted timing journal idempotently',()async{
    final original=_session(complete:true);
    final history=WorkoutRepository(historyBox);
    await history.saveWorkoutSession(original);
    final journal=Hive.box<dynamic>(HiveBoxes.restoreJournal);
    final start=DateTime(2026,9,19,18),finish=DateTime(2026,9,19,19);
    await journal.put(WorkoutTimingJournal.key,{'id':original.id,
      'oldStart':original.startedAt.toIso8601String(),'oldFinish':original.finishedAt.toIso8601String(),
      'oldSeconds':original.durationSeconds,'start':start.toIso8601String(),
      'finish':finish.toIso8601String(),'seconds':3600});
    expect(WorkoutTimingJournal.requireIdle,throwsStateError);
    await WorkoutTimingJournal.recoverOnStartup();
    await WorkoutTimingJournal.recoverOnStartup();
    expect(history.getAllSessions().single.finishedAt,finish);
    expect(history.getAllSessions().single.id,original.id);
    expect(journal.containsKey(WorkoutTimingJournal.key),isFalse);
  });

  test('discard cleanup failure preserves the actual draft and recorded sets', () async {
    final original = _session(complete: false);
    final drafts = ActiveWorkoutRepository(activeWorkoutBox);
    await drafts.createDraft(original);
    final container = ProviderContainer(overrides: [
      workoutRepositoryProvider.overrideWithValue(
        _FailingDiscardHistoryRepository(historyBox)),
    ]);
    addTearDown(container.dispose);
    final notifier = container.read(activeWorkoutProvider.notifier);
    await expectLater(notifier.cancelWorkout(), throwsStateError);
    expect(container.read(activeWorkoutProvider).session!.id, original.id);
    final saved = drafts.getDraft()!;
    expect(saved.id, original.id);
    expect(saved.exercises.single.sets.map((set) => set.completed), [true, false]);
    expect(WorkoutOperationJournal.discardId, original.id);
  });

  test('discard removes only its own incomplete history snapshot', () async {
    final partial = _session(complete: false);
    final completed = WorkoutSession(
      id: 'previous-completed-workout',
      routineId: 'upper-a',
      routineNameSnapshot: 'Upper A',
      startedAt: DateTime(2026, 9, 18, 8),
      finishedAt: DateTime(2026, 9, 18, 9),
      durationSeconds: 3600,
      exercises: _session(complete: true).exercises,
    );
    final repository = WorkoutRepository(historyBox);
    await repository.saveWorkoutSession(partial);
    await repository.saveWorkoutSession(completed);
    await ActiveWorkoutRepository(activeWorkoutBox).saveDraft(partial);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(activeWorkoutProvider).session?.id, partial.id);

    await container.read(activeWorkoutProvider.notifier).cancelWorkout();

    expect(ActiveWorkoutRepository(activeWorkoutBox).getDraft(), isNull);
    expect(container.read(activeWorkoutProvider).isActive, isFalse);
    expect(
      repository.getAllSessions().map((session) => session.id).toList(),
      ['previous-completed-workout'],
    );
    // A completed historical workout is never deleted by this cleanup API.
    expect(
      await repository.deleteIncompleteWorkoutSession(
        'previous-completed-workout',
      ),
      isFalse,
    );
    expect(repository.getAllSessions(), hasLength(1));
  });

  test('legacy routine exercise without phase loads as main', () async {
    final legacyExercise = HiveRoutineExercise(
      exerciseId: 'bench-press',
      order: 0,
      targetSets: 3,
      targetRepsMin: 8,
      targetRepsMax: 12,
      restSeconds: 120,
    );
    expect(legacyExercise.phase, 'main');

    await routinesBox.put(
      'legacy-routine',
      HiveRoutine(
        id: 'legacy-routine',
        name: 'Legacy',
        scheduledDays: const [],
        exercises: [legacyExercise],
        createdAt: DateTime(2026, 1, 1),
      ),
    );

    final routine = RoutineRepository(routinesBox).getAllRoutines().single;
    expect(routine.exercises.single.phase, RoutineExercisePhase.main);
  });
  test('DATA-09: statuses survive draft, history and new Hive adapter', () async {
    final base = _session(complete: false);
    final pending = base.exercises.single.sets[1];
    final explicit = WorkoutSession(
      id: base.id,
      routineId: base.routineId,
      routineNameSnapshot: base.routineNameSnapshot,
      startedAt: base.startedAt,
      finishedAt: base.finishedAt,
      durationSeconds: base.durationSeconds,
      exercises: [
        base.exercises.single.copyWith(sets: [
          base.exercises.single.sets.first,
          pending.copyWith(recordedOutcome: 'skipped'),
          pending.copyWith(recordedOutcome: 'failed'),
          pending,
        ]),
      ],
    );
    await ActiveWorkoutRepository(activeWorkoutBox).saveDraft(explicit);
    final draft = ActiveWorkoutRepository(activeWorkoutBox).getDraft()!;
    expect(draft.exercises.single.sets.map((s) => s.recordedOutcome),
        [null, 'skipped', 'failed', null]);
    await WorkoutRepository(historyBox).saveWorkoutSession(draft);
    final saved = WorkoutRepository(historyBox).getAllSessions().single;
    expect(saved.exercises.single.sets
        .map(WorkoutSetRecordStatusPolicy.fromSet).toList(), [
      WorkoutSetRecordStatus.completed,
      WorkoutSetRecordStatus.skipped,
      WorkoutSetRecordStatus.failed,
      WorkoutSetRecordStatus.pending,
    ]);
    expect(saved.id, base.id);
    expect(saved.exercises.single.sets[1].completed, isFalse);
    expect(saved.exercises.single.sets[2].completed, isFalse);
    final corrected = saved.exercises.single.sets[1]
        .copyWith(completed: true);
    expect(corrected.recordedOutcome, isNull);
    expect(WorkoutSetRecordStatusPolicy.fromSet(corrected),
        WorkoutSetRecordStatus.completed);
  });

}

WorkoutSession _session({required bool complete}) {
  final startedAt = DateTime(2026, 9, 20, 8);
  return WorkoutSession(
    id: 'resumable-session',
    routineId: 'upper-a',
    routineNameSnapshot: 'Upper A',
    startedAt: startedAt,
    finishedAt: startedAt.add(const Duration(minutes: 10)),
    durationSeconds: 600,
    exercises: [
      WorkoutExercise(
        exerciseId: 'bench-press',
        exerciseNameSnapshot: 'Press banca',
        muscleGroupSnapshot: 'Pecho',
        sets: [
          const WorkoutSet(
            weight: 60,
            reps: 10,
            completed: true,
            setType: WorkoutSetType.working,
          ),
          WorkoutSet(
            weight: 60,
            reps: complete ? 10 : 0,
            completed: complete,
            setType: WorkoutSetType.working,
          ),
        ],
      ),
    ],
  );
}

class _FailingCreateRepository extends ActiveWorkoutRepository {
  _FailingCreateRepository(Box<dynamic> box) : super(box);

  @override
  Future<void> createDraft(WorkoutSession session) async {
    throw StateError('Simulated write failure');
  }
}

class _FailingDiscardHistoryRepository extends WorkoutRepository {
  _FailingDiscardHistoryRepository(Box<HiveWorkoutSession> box) : super(box);

  @override
  Future<bool> deleteIncompleteWorkoutSession(String id) async {
    throw StateError('Simulated cleanup failure');
  }
}
