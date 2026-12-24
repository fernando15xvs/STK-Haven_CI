import 'package:core/features/programs/data/program_draft_journal.dart';
import 'package:core/features/programs/application/program_copy_policy.dart';
import 'package:core/core/services/backup_service.dart';
import 'package:core/domain/models/active_program_state.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/domain/models/program_adaptation.dart';
import 'package:core/features/programs/application/program_rotation_coordinator.dart';
import 'package:core/features/programs/application/program_routine_order_policy.dart';
import 'package:core/features/programs/application/program_week_plan.dart';
import 'package:core/features/programs/application/program_adaptation_policy.dart';
import 'package:core/features/programs/application/program_schedule_projector.dart';
import 'package:core/features/programs/application/training_program_legacy_policy.dart';
import 'package:core/features/programs/data/training_program_repository.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/workout/application/todays_workout_status.dart';
import 'package:core/features/workout/data/active_workout_repository.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/features/workout/data/workout_operation_journal.dart';
import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

final trainingProgramRepositoryProvider = Provider<TrainingProgramRepository>(
  (ref) => TrainingProgramRepository(Hive.box(HiveBoxes.trainingPrograms)),
);

final trainingProgramListProvider =
    NotifierProvider<TrainingProgramListNotifier, List<TrainingProgram>>(
  TrainingProgramListNotifier.new,
);

class TrainingProgramListNotifier extends Notifier<List<TrainingProgram>> {
  TrainingProgramRepository get _repository =>
      ref.read(trainingProgramRepositoryProvider);

  @override
  List<TrainingProgram> build() {
    final metadata = Hive.box(HiveBoxes.metadata);
    final subscription = metadata
        .watch(key: TrainingProgramRepository.backupMetadataKey)
        .listen((_) {
      state = _repository.getAll();
    });
    ref.onDispose(() {
      subscription.cancel();
    });
    return _repository.getAll();
  }

  void refresh() => state = _repository.getAll();

  /// Match provenance, not names. Legacy installations can be identified
  /// only when the preserved snapshot points to the same routine identities.
  TrainingProgram? installedPreset(String presetId,{ActiveProgramState? legacy}) {
    final programs=_repository.getAll().where((p)=>!p.isTemplate);
    for(final p in programs) {
      if(p.sourcePresetId==presetId)return p;
      if(legacy?.presetProgramId==presetId && p.routineIds.isNotEmpty &&
          p.routineIds.length==legacy!.generatedRoutineIds.length &&
          p.routineIds.toSet().containsAll(legacy.generatedRoutineIds))return p;
    }
    return null;
  }

  bool _committingDraft = false;

  /// Writes only selected newly authored routines. A failed program write
  /// removes only this operation's unreferenced routines, never existing data.
  Future<T> withDraftRoutines<T>(Iterable<Routine> drafts, Future<T> Function() commit) async {
    if (_committingDraft || BackupService.isRestoreInProgress) {
      throw StateError('Hay otra operación de datos en curso.');
    }
    _committingDraft = true;
    final items=drafts.toList(growable:false);
    ProgramDraftJournal? journal;
    try {
      final existing=ref.read(routineListProvider).map((r)=>r.id).toSet();
      for(final r in items){
        if(!existing.add(r.id)||r.name.trim().isEmpty||r.exercises.isEmpty){
          throw ArgumentError('Rutina del borrador inválida o duplicada.');
        }
      }
      if(items.isEmpty)return await commit();
      journal=await ProgramDraftJournal.begin(items.map((r)=>r.id));
      final notifier=ref.read(routineListProvider.notifier);
      for(final r in items)await notifier.addRoutine(r);
      await ProgramDraftJournal.flushRoutines();
      final saved=await commit();
      await journal.finish();
      return saved;
    } catch (_) {
      if(journal!=null){
        await journal.recover();
        ref.read(routineListProvider.notifier).refresh();
        refresh();
      }
      rethrow;
    } finally {
      _committingDraft=false;
      journal?.release();
    }
  }

  Future<TrainingProgram> create({
    required String name,
    required List<String> routineIds,
    int durationWeeks = 8,
    ProgramScheduleMode scheduleMode = ProgramScheduleMode.continuous,
    ProgramSequencePolicy sequencePolicy = ProgramSequencePolicy.rolling,
    List<String> weeklySequenceRoutineIds = const [],
    int targetSessionsPerWeek = 0,
    Set<int> trainingWeekdays = const {},
    Map<int, String> fixedWeekdayRoutineIds = const {},
    Set<int> deloadWeeks = const {},
    String notes = '',
    bool activate = true,
    String? confirmedActiveId,
    String? sourcePresetId,
    List<ProgramStartCredit> initialCredits = const [],
  }) async {
    if (routineIds.isEmpty) {
      throw ArgumentError('Un programa necesita al menos una rutina.');
    }
    if (durationWeeks <= 0) {
      throw ArgumentError('durationWeeks debe ser mayor que cero.');
    }

    final now = DateTime.now();
    final program = TrainingProgram(
      id: const Uuid().v4(),
      name: name.trim().isEmpty ? 'Programa' : name.trim(),
      routineIds: List<String>.from(routineIds),
      createdAt: now,
      startedAt: now,
      durationWeeks: durationWeeks,
      scheduleMode: scheduleMode,
      sequencePolicy: sequencePolicy,
      weeklySequenceRoutineIds: List<String>.unmodifiable(weeklySequenceRoutineIds),
      targetSessionsPerWeek: targetSessionsPerWeek.clamp(0, 7).toInt(),
      trainingWeekdays: Set<int>.from(trainingWeekdays),
      fixedWeekdayRoutineIds:
          Map<int, String>.from(fixedWeekdayRoutineIds),
      deloadWeeks: Set<int>.from(deloadWeeks),
      notes: notes.trim(),
      isActive: activate,
      sourcePresetId: sourcePresetId,
    );

    ProgramRoutineOrderPolicy.validateWeeklyConfiguration(program);
    final saved = activate
        ? await _switchActive(program.id, confirmedActiveId, newProgram: program, initialCredits: initialCredits)
        : await _saveInactive(program);
    refresh();
    return saved;
  }

  /// Contextual addition: preserve the current ledger and all other plan
  /// settings. Newly drafted routines are journaled with the link operation.
  Future<TrainingProgram> appendRoutinesToActiveProgram({
    required String programId,
    required Iterable<String> existingIds,
    Iterable<Routine> drafts = const [],
    TrainingProgram? expectedProgram,
    int? insertionIndex,
    Map<int, String> assignments = const {},
  }) async {
    final newRoutines = drafts.toList(growable: false);
    final requested = [...existingIds, ...newRoutines.map((r) => r.id)];
    if (requested.isEmpty || requested.toSet().length != requested.length) {
      throw ArgumentError('Selecciona rutinas distintas.');
    }
    _guardNoDraft();
    return withDraftRoutines(newRoutines, () async {
      final saved = await _repository.update(programId, (stored) {
        _guardNoDraft();
        if (_repository.getActive()?.id != programId || !stored.isActive || stored.isTemplate) {
          throw StateError('El programa activo cambió.');
        }
        if (expectedProgram != null &&
            (expectedProgram.id != stored.id ||
             ProgramRoutineOrderPolicy.scheduleChanged(expectedProgram, stored))) {
          throw StateError('La configuración cambió. Revisa la incorporación.');
        }
        final routines = ref.read(routineListProvider);
        final available = routines.map((r) => r.id).toSet();
        if (requested.any((id) => !available.contains(id) || stored.routineIds.contains(id))) {
          throw StateError('La selección de rutinas cambió.');
        }
        final now = DateTime.now();
        final reconciled = ProgramRotationCoordinator.reconcile(stored, ref.read(workoutHistoryProvider));
        return ProgramRoutineOrderPolicy.appendToCatalog(
          existing: reconciled, additions: requested, routines: routines, now: now,
          insertionIndex: insertionIndex, assignments: assignments);
      });
      if (saved == null) throw StateError('El programa ya no existe.');
      refresh();
      return saved;
    });
  }

  Future<void> editActiveRoutineCatalog({required String programId,
      required List<String> expectedIds, required List<String> ids}) async {
    _guardNoDraft();
    final saved = await _repository.update(programId, (stored) {
      _guardNoDraft();
      if (_repository.getActive()?.id != programId ||
          stored.routineIds.length != expectedIds.length ||
          !stored.routineIds.indexed.every((e) => expectedIds[e.$1] == e.$2)) {
        throw StateError('El programa cambió. Confirma de nuevo.');
      }
      return ProgramRoutineOrderPolicy.editCatalog(
        existing: ProgramRotationCoordinator.reconcile(stored, ref.read(workoutHistoryProvider)),
        ids: ids, routines: ref.read(routineListProvider), now: DateTime.now());
    });
    if (saved == null) throw StateError('El programa ya no existe.');
    refresh();
  }

  Future<void> save(TrainingProgram program) async {
    final stored=_repository.getById(program.id);
    if(stored?.isActive==true&&ProgramRoutineOrderPolicy.scheduleChanged(stored!,program))_guardNoDraft();
    final updated = await _repository.update(program.id, (existing) =>
      ProgramRoutineOrderPolicy.applyScheduleEdit(
        existing: ProgramRotationCoordinator.reconcile(existing, ref.read(workoutHistoryProvider)),
        edited: program, now: DateTime.now(), routines: ref.read(routineListProvider)));
    if (updated == null) {
      ProgramRoutineOrderPolicy.validateWeeklyConfiguration(program);
      if (program.isActive) {
        throw StateError('Usa la creación o activación confirmada para un programa nuevo.');
      }
      await _repository.save(program);
    }
    refresh();
  }

  /// Upgrades the old onboarding-generated program once, using the frequency
  /// already stored in the user's personalization profile.
  ///
  /// The legacy note is the migration marker. Replacing it with a friendly
  /// sentence makes this idempotent and ensures later manual weekday edits are
  /// never overwritten.
  Future<void> personalizeLegacyOnboardingProgram({
    int? preferredDaysPerWeek,
  }) async {
    final active = _repository.getActive();
    if (active == null ||
        !active.notes.startsWith('Instalado desde onboarding ·')) {
      return;
    }

    final weekdays = preferredDaysPerWeek == null
        ? active.trainingWeekdays
        : ProgramScheduleProjector.recommendedTrainingWeekdays(
            preferredDaysPerWeek,
          );
    final friendlyName = active.name == 'Upper / Lower (4 Días)'
        ? 'Upper / Lower continuo'
        : active.name;

    await _repository.save(
      active.copyWith(
        name: friendlyName,
        scheduleMode: ProgramScheduleMode.continuous,
        targetSessionsPerWeek:
            preferredDaysPerWeek ?? active.effectiveTargetSessionsPerWeek,
        trainingWeekdays: weekdays,
        fixedWeekdayRoutineIds: const <int, String>{},
        notes: 'Programa recomendado según tu configuración inicial.',
      ),
    );

    final settings = ref.read(settingsProvider);
    final legacySnapshot = settings.activeProgram;
    if (legacySnapshot != null &&
        legacySnapshot.programNameSnapshot == 'Upper / Lower (4 Días)') {
      ref.read(settingsProvider.notifier).updateSettings(
            settings.copyWith(
              activeProgram: legacySnapshot.copyWith(
                programNameSnapshot: friendlyName,
              ),
            ),
          );
    }

    refresh();
  }

  Future<TrainingProgram> _saveInactive(TrainingProgram program) async {
    await _repository.save(program.copyWith(isActive: false));
    return program.copyWith(isActive: false);
  }

  void _guardNoDraft() {
    if (Hive.isBoxOpen(HiveBoxes.activeWorkout) &&
        ActiveWorkoutRepository(Hive.box(HiveBoxes.activeWorkout)).hasDraft) {
      throw StateError('Finaliza o descarta el entrenamiento activo.');
    }
  }

  Future<TrainingProgram> _switchActive(String id, String? confirmedActiveId,
      {TrainingProgram? newProgram, List<ProgramStartCredit> initialCredits = const []}) {
    final now = DateTime.now();
    return _repository.switchActive(
      id: id, expectedActiveId: confirmedActiveId, newProgram: newProgram,
      guard: _guardNoDraft,
      suspend: (program) {
        final reconciled = ProgramRotationCoordinator.reconcile(
          program, ref.read(workoutHistoryProvider));
        final state = reconciled.adaptation;
        if (state != null && state.occurrences.any((o) =>
            !o.archived && o.status == PlanOccurrenceStatus.pending &&
            state.bindings.containsValue(o.id))) {
          throw StateError('Finaliza o descarta el entrenamiento vinculado.');
        }
        if (state?.pauses.any((pause) => pause.routineId == null &&
            pause.endsAt == null && pause.activeAt(now)) == true) return reconciled;
        return ProgramAdaptationPolicy.pause(reconciled, ref.read(routineListProvider), now);
      },
      start: (program) {
        // An unused draft starts today; a previously used plan keeps its
        // original date, completion ledger and pending rotation.
        if (program.completions.isEmpty && program.adaptation == null) {
          return ProgramAdaptationPolicy.startNew(program,ref.read(routineListProvider),now,
            initialCredits,ref.read(workoutHistoryProvider),_repository.getAll());
        }
        return ProgramAdaptationPolicy.resume(program, now);
      },
    );
  }

  Future<void> activate(String programId, {String? confirmedActiveId,
      List<ProgramStartCredit> initialCredits = const []}) async {
    await _switchActive(programId, confirmedActiveId, initialCredits:initialCredits);
    refresh();
  }

  Future<void> delete(String programId) async {
    if (_committingDraft || BackupService.isRestoreInProgress) throw StateError('Hay otra operación de datos en curso.');
    final removed = _repository.getById(programId);
    if(removed?.isActive==true)_guardNoDraft();
    await _repository.delete(programId);
    if (removed != null) {
      final settings = ref.read(settingsProvider);
      if (TrainingProgramLegacyPolicy.shouldClearLegacyOnDelete(
        deleted: removed,
        legacy: settings.activeProgram,
      )) {
        ref.read(settingsProvider.notifier).updateSettings(
          settings.copyWith(clearActiveProgram: true),
        );
      }
    }
    refresh();
  }

  Future<TrainingProgram?> duplicate(String programId) =>
      _copyProgram(programId, kind: ProgramCopyKind.duplicate);

  Future<TrainingProgram?> saveAsTemplate(String programId) =>
      _copyProgram(programId, kind: ProgramCopyKind.template);

  Future<TrainingProgram?> createFromTemplate(String templateId) =>
      _copyProgram(templateId, kind: ProgramCopyKind.instantiate);

  Future<TrainingProgram?> _copyProgram(String id,{required ProgramCopyKind kind}) async {
    final source=_repository.getById(id);
    if(source==null || (kind==ProgramCopyKind.instantiate&&!source.isTemplate))return null;
    final copy=ProgramCopyPolicy.build(source:source,
      routines:ref.read(routineListProvider),kind:kind,now:DateTime.now(),
      nextId:const Uuid().v4);
    return withDraftRoutines(copy.routines,() async {
      await _repository.save(copy.program);
      refresh();
      return copy.program;
    });
  }

  Future<void> pause(String programId) async {
    final program = _repository.getById(programId);
    if (program == null || program.isTemplate || !program.isActive) return;
    await _repository.save(program.copyWith(isActive: false));
    refresh();
  }

  Future<void> resume(String programId, {String? confirmedActiveId,
      List<ProgramStartCredit> initialCredits = const []}) =>
      activate(programId, confirmedActiveId: confirmedActiveId, initialCredits:initialCredits);

  /// Apply an exception to the reconciled active plan and persist it before
  /// reporting success. UI selects the command, Core owns the transition.
  Future<TrainingProgram> adaptActive(TrainingProgram Function(
      TrainingProgram, List<Routine>, DateTime) command) =>
      _adaptActive(command);

  // Launch journaling is an internal persistence concern. Keep the public
  // planning command contract unchanged for its existing consumers.
  Future<TrainingProgram> _adaptActive(TrainingProgram Function(
      TrainingProgram, List<Routine>, DateTime) command, {
      Future<void> Function(TrainingProgram before, TrainingProgram after)? beforePersist,
  }) async {
    final active = _repository.getActive();
    if (active == null) throw StateError('No hay programa activo.');
    final updated = await _repository.update(active.id, (latest) {
      if (!latest.isActive) throw StateError('El programa activo cambió.');
      final current = ProgramRotationCoordinator.reconcile(latest, ref.read(workoutHistoryProvider));
      return command(current, ref.read(routineListProvider), DateTime.now());
    }, beforePersist: beforePersist);
    if (updated == null) throw StateError('El programa ya no existe.');
    refresh();
    return updated;
  }

  /// Reserve a workout identity before starting its draft. Legacy plans keep
  /// their existing inference until an explicit adaptation is requested.
  Future<String?> bindWorkoutStart(String routineId, {String? occurrenceId,
      bool independent = false, DateTime? advanceFrom, bool restOriginal = true,
      String? expectedProgramId, DateTime? expectedDay, String? sessionId}) async {
    final active = _repository.getActive();
    if (active == null) {
      if(expectedProgramId!=null||occurrenceId!=null)throw StateError('El programa activo cambió.');
      return null;
    }
    final id = sessionId ?? const Uuid().v4();
    TrainingProgram bind(TrainingProgram p, List<Routine> routines, DateTime now) {
      if (!independent && TodaysWorkoutStatus.latestCompletedToday(ref.read(workoutHistoryProvider), now) != null) {
        throw StateError('Ya entrenaste hoy. La próxima sesión queda pendiente.');
      }
      if(expectedProgramId!=null && p.id!=expectedProgramId || expectedDay!=null && ProgramAdaptationPolicy.day(now)!=expectedDay)throw StateError('La planificación cambió.');
      final replaces = sessionId != null && WorkoutOperationJournal.launchId == id
          ? WorkoutOperationJournal.replacedSessionId : null;
      final candidate = replaces == null ? p
          : ProgramAdaptationPolicy.releaseWorkoutBinding(p, replaces);
      var prepared = ProgramAdaptationPolicy.prepare(candidate, routines, now);
      if(advanceFrom!=null){
        if(independent||occurrenceId==null)throw StateError('Sesión no válida.');
        prepared=ProgramAdaptationPolicy.advance(prepared,routines,occurrenceId,now,advanceFrom,restOriginal:restOriginal);
      }
      return ProgramAdaptationPolicy.bind(prepared, routines, id, routineId, now,
        slotId: occurrenceId, independent: independent);
    }
    if (sessionId == null) {
      await adaptActive(bind);
    } else {
      await _adaptActive(bind, beforePersist: (before, after) =>
          WorkoutOperationJournal.recordLaunchReservation(id, before, after));
    }
    return id;
  }

  Future<TrainingProgram> linkRecordedWorkout(String programId,String slotId,String workoutId,
      {DateTime? restDay,required DateTime expectedWeek}) => adaptActive((p,routines,now){
    if(p.id!=programId||TrainingProgram.localWeekStart(now)!=expectedWeek)throw StateError('La planificación cambió.');
    final matches=ref.read(workoutHistoryProvider).where((s)=>s.id==workoutId).toList();
    if(matches.length!=1)throw StateError('El entrenamiento no está disponible.');
    final before=ProgramAdaptationPolicy.prepare(p,routines,now);
    final after=ProgramAdaptationPolicy.linkRecorded(before,routines,slotId,matches.single,now,_repository.getAll(),restDay:restDay);
    return ProgramAdaptationPolicy.recordChange(before,after,now,'Vincular entrenamiento');
  });

  Future<TrainingProgram> dismissRecordedWorkout(String programId,String workoutId,DateTime expectedWeek) =>
    adaptActive((p,routines,now){
      if(p.id!=programId||TrainingProgram.localWeekStart(now)!=expectedWeek)throw StateError('La planificación cambió.');
      final prepared=ProgramAdaptationPolicy.prepare(p,routines,now);
      final matches=ref.read(workoutHistoryProvider).where((s)=>s.id==workoutId).toList();
      if(matches.length!=1 || !ProgramAdaptationPolicy.current(prepared).any((row)=>
        ProgramAdaptationPolicy.canLinkRecorded(prepared,row,matches.single,now,_repository.getAll()))) {
        throw StateError('El entrenamiento ya no está disponible.');
      }
      return ProgramAdaptationPolicy.dismissRecorded(prepared,routines,workoutId,now);
    });

  Future<TrainingProgram> unlinkRecordedWorkout(String programId,String slotId,DateTime expectedWeek,
      {bool restoreGeneratedRest = false}) =>
    adaptActive((p,routines,now){
      if(p.id!=programId||TrainingProgram.localWeekStart(now)!=expectedWeek)throw StateError('La planificación cambió.');
      final before=ProgramAdaptationPolicy.prepare(p,routines,now);
      final after=ProgramAdaptationPolicy.unlinkRecorded(before,routines,slotId,now,restoreGeneratedRest:restoreGeneratedRest);
      return ProgramAdaptationPolicy.recordChange(before,after,now,'Corregir vinculación');
    });

  Future<void> releaseWorkoutBinding(String workoutId) async {
    await _repository.releaseWorkoutBinding(workoutId);
    refresh();
  }

  /// Called only after the launcher has checked there is no active workout, or
  /// on explicit user repair. A persisted draft/history protects valid IDs.
  Future<void> recoverAbandonedReservations() async {
    if (!Hive.isBoxOpen(HiveBoxes.activeWorkout) ||
        WorkoutOperationGuard.launchInProgress ||
        WorkoutOperationGuard.hasPendingWorkout) return;
    final repository = ActiveWorkoutRepository(Hive.box(HiveBoxes.activeWorkout));
    await repository.waitForWrites();
    for (final program in _repository.getAll()) {
      await _repository.update(program.id, (latest) {
        if (WorkoutOperationGuard.launchInProgress ||
            WorkoutOperationGuard.hasPendingWorkout) return latest;
        final draft = repository.getDraft();
        final live = {if (draft != null) draft.id,
          ...ref.read(workoutRepositoryProvider).getAllSessions().map((s) => s.id)};
        return ProgramAdaptationPolicy.releaseOrphanedBindings(latest, live);
      });
    }
    refresh();
  }

  /// Persists any completions that can be deterministically inferred from
  /// workout history. Safe to call repeatedly; completion IDs are idempotent.
  Future<TrainingProgram?> reconcileActive() async {
    final active = _repository.getActive();
    if (active == null) return null;
    final reconciled = await _repository.update(active.id, (latest) {
      if (!latest.isActive) return latest;
      return ProgramAdaptationPolicy.prepare(
        ProgramRotationCoordinator.reconcile(latest, ref.read(workoutHistoryProvider)),
        ref.read(routineListProvider), DateTime.now());
    });
    refresh();
    return reconciled;
  }
}

final activeTrainingProgramProvider = Provider<TrainingProgram?>((ref) {
  final programs = ref.watch(trainingProgramListProvider);
  final active = programs.where((program) => program.isActive && !program.isTemplate).toList();
  if (active.isEmpty) return null;
  active.sort((a, b) => b.startedAt.compareTo(a.startedAt));
  return active.first;
});

class NextProgramSession {
  final TrainingProgram program;
  final Routine routine;
  final int week;
  final bool isDeloadWeek;
  final bool isTrainingDay;
  final Set<int> trainingWeekdays;
  final DateTime? scheduledDate;
  final int targetSessionsPerWeek;
  final String? occurrenceId;

  const NextProgramSession({
    required this.program,
    required this.routine,
    required this.week,
    required this.isDeloadWeek,
    required this.isTrainingDay,
    required this.trainingWeekdays,
    required this.scheduledDate,
    required this.targetSessionsPerWeek,
    this.occurrenceId,
  });
}

/// Invalidated by Mobile at local midnight and on foreground resume.
final trainingDayClockProvider = Provider<DateTime>((ref) => DateTime.now());

final nextProgramSessionProvider = Provider<NextProgramSession?>((ref) {
  final active = ref.watch(activeTrainingProgramProvider);
  if (active == null || active.routineIds.isEmpty) return null;
  return _projectNextProgramSession(active, ref.watch(workoutHistoryProvider),
    ref.watch(routineListProvider), ref.watch(trainingDayClockProvider).toLocal());
});

/// Read-only view for a replacement dialog; the persisted program continues
/// owning the old reservation until the confirmed transaction begins.
final replacementProgramSessionProvider = Provider.family<NextProgramSession?, String>((ref, oldId) {
  final active = ref.watch(activeTrainingProgramProvider);
  if (active == null || active.routineIds.isEmpty) return null;
  return _projectNextProgramSession(active, ref.watch(workoutHistoryProvider),
    ref.watch(routineListProvider), ref.watch(trainingDayClockProvider).toLocal(),
    releasingWorkoutId: oldId);
});

NextProgramSession? _projectNextProgramSession(TrainingProgram active,
    List<WorkoutSession> history, List<Routine> routines, DateTime now,
    {String? releasingWorkoutId}) {
  final current = ProgramRotationCoordinator.reconcile(active, history);
  final reconciled = releasingWorkoutId == null ? current
      : ProgramAdaptationPolicy.releaseWorkoutBinding(current, releasingWorkoutId);
  final prepared = ProgramAdaptationPolicy.prepare(reconciled, routines, now);
  final plan = ProgramWeekPlan.calculate(program: prepared, routines: routines, now: now);
  final nextRoutineId = plan.nextSuggestion?.routineId;
  final scheduledDate = plan.nextSuggestion?.date;
  if (nextRoutineId == null) return null;

  Routine? routine;
  for (final candidate in routines) {
    if (candidate.id == nextRoutineId) {
      routine = candidate;
      break;
    }
  }
  if (routine == null) return null;

  final trainingWeekdays = ProgramScheduleProjector.effectiveTrainingWeekdays(
    reconciled,
    routines,
  );
  return NextProgramSession(
    program: reconciled,
    routine: routine,
    week: reconciled.weekAt(now),
    isDeloadWeek: reconciled.isDeloadWeekAt(now),
    isTrainingDay: ProgramScheduleProjector.isTrainingDay(
      reconciled,
      routines,
      now,
    ),
    trainingWeekdays: trainingWeekdays,
    scheduledDate: scheduledDate,
    occurrenceId: plan.nextSuggestion?.occurrenceId,
    targetSessionsPerWeek: plan.target,
  );
}
