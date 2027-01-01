import 'package:core/features/cardio/domain/cardio_record.dart';
import 'package:core/features/workout/application/equipment_comparison_policy.dart';
import 'workout_entry_values.dart';
import 'series_recording_policy.dart';
import 'unfinished_workout_reminder_policy.dart';
import 'dart:async';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/features/workout/data/workout_operation_journal.dart';
import 'package:core/features/workout/data/workout_repository.dart';

import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/features/workout/data/active_workout_repository.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/workout/application/workout_history_index.dart';
import 'package:core/features/workout/application/workout_analysis_service.dart';
import 'package:core/features/workout/application/workout_rest_policy.dart';
import 'package:core/features/workout/application/rest_timer_adjustment.dart';
import 'package:core/features/workout/application/unilateral_set_coordinator.dart';
import 'package:core/features/workout/application/exercise_memory_actions.dart';
import 'package:core/features/workout/application/exercise_performance_memory.dart';
import 'package:core/domain/models/workout_analysis.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/workout/application/workout_native_services_port.dart';
import 'package:core/features/coach/application/coach_progress_provider.dart';
import 'package:core/features/profile/application/gamification_provider.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';

sealed class FinishWorkoutResult {}

class WorkoutFinished extends FinishWorkoutResult {
  final WorkoutAnalysisResult analysis;
  WorkoutFinished(this.analysis);
}

class EmptyWorkout extends FinishWorkoutResult {}

final activeWorkoutRepositoryProvider = Provider<ActiveWorkoutRepository>((
  ref,
) {
  final box = Hive.box(HiveBoxes.activeWorkout);
  return ActiveWorkoutRepository(box);
});

class ActiveWorkoutState {
  final WorkoutSession? session;
  final int globalTimerSeconds;
  final int restTimerSeconds;
  final bool isResting;
  final bool canUndo;

  const ActiveWorkoutState({
    this.session,
    this.globalTimerSeconds = 0,
    this.restTimerSeconds = 0,
    this.isResting = false,
    this.canUndo = false,
  });

  bool get isActive => session != null;

  String get routineDisplayName =>
      session?.routineNameSnapshot ?? 'Entrenamiento libre';

  ActiveWorkoutState copyWith({
    WorkoutSession? session,
    int? globalTimerSeconds,
    int? restTimerSeconds,
    bool? isResting,
    bool? canUndo,
  }) {
    return ActiveWorkoutState(
      session: session ?? this.session,
      globalTimerSeconds: globalTimerSeconds ?? this.globalTimerSeconds,
      restTimerSeconds: restTimerSeconds ?? this.restTimerSeconds,
      isResting: isResting ?? this.isResting,
      canUndo: canUndo ?? this.canUndo,
    );
  }
}

/// Elapsed workout time is always derived from the persisted start timestamp;
/// it does not depend on counting timer ticks while the app is foregrounded.
/// Session identity and its persisted start date are stable while editing sets.
/// Emit the first elapsed value immediately; periodic ticks only refresh it.
final workoutTimerProvider = StreamProvider.autoDispose<int>((ref) {
  final identity = ref.watch(activeWorkoutProvider.select((state) {
    final session = state.session;
    return session == null ? null : (session.id, session.startedAt);
  }));
  if (identity == null) return Stream.value(0);
  final startedAt = identity.$2;
  int elapsed() {
    final seconds = DateTime.now().difference(startedAt).inSeconds;
    return seconds < 0 ? 0 : seconds;
  }

  return (() async* {
    yield elapsed();
    yield* Stream.periodic(
      const Duration(seconds: 1),
      (_) => elapsed(),
    );
  })();
});

final activeWorkoutProvider =
    NotifierProvider<ActiveWorkoutNotifier, ActiveWorkoutState>(
      ActiveWorkoutNotifier.new,
    );

/// Core only knows this Dart contract; Mobile supplies the real native adapter.
final workoutNativeServicesProvider = Provider<WorkoutNativeServices>(
  (ref) => const NoOpWorkoutNativeServices(),
);

class ActiveWorkoutNotifier extends Notifier<ActiveWorkoutState> {
  late WorkoutNativeServices _native;
  Timer? _restTimer;
  WorkoutSession? _undoSession;
  bool _transitionInProgress = false;
  bool _legacyFinalization = false;

  bool get _canEdit => !WorkoutOperationGuard.restoreInProgress &&
      !WorkoutOperationGuard.hasIntent('pending_restore_v1') &&
      !_transitionInProgress && !_legacyFinalization &&
      !WorkoutOperationGuard.launchInProgress &&
      !WorkoutOperationGuard.hasIntent(WorkoutOperationGuard.launchKey) &&
      !WorkoutOperationGuard.hasIntent(WorkoutOperationGuard.finishKey) &&
      !WorkoutOperationGuard.hasIntent(WorkoutOperationGuard.discardKey);

  bool get hasPendingFinalization => _legacyFinalization ||
      WorkoutOperationJournal.pendingFinish != null;

  void _requireCanStart({String? sessionId}) {
    WorkoutOperationGuard.requireStorageAvailable();
    WorkoutTimingJournal.requireIdle();
    if (WorkoutOperationGuard.hasIntent(WorkoutOperationGuard.discardKey) ||
        WorkoutOperationGuard.hasIntent(WorkoutOperationGuard.finishKey) ||
        ((WorkoutOperationGuard.launchInProgress ||
            WorkoutOperationGuard.hasIntent(WorkoutOperationGuard.launchKey)) &&
            (sessionId == null || WorkoutOperationJournal.launchId != sessionId))) {
      throw StateError('Hay una operación de entrenamiento pendiente.');
    }
    if (_transitionInProgress || state.isActive) {
      throw StateError('Ya existe un entrenamiento en curso.');
    }
  }

  @override
  ActiveWorkoutState build() {
    _native = ref.read(workoutNativeServicesProvider);
    ref.onDispose(_cancelTimers);
    final persisted = ref.read(activeWorkoutRepositoryProvider).getDraft();
    final pending = WorkoutOperationJournal.pendingFinish;
    final historyMatch = persisted != null && Hive.isBoxOpen(HiveBoxes.history)
        ? ref.read(workoutRepositoryProvider).getSession(persisted.id) : null;
    _legacyFinalization = pending == null && historyMatch != null &&
        EquipmentComparisonPolicy.isAdaptedComplete(historyMatch);
    final draft = pending != null && pending.id == persisted?.id
        ? pending : (_legacyFinalization ? historyMatch : persisted);
    if (draft != null) {
      final elapsed = DateTime.now().difference(draft.startedAt).inSeconds;

      int remainingRest = 0;
      bool resting = false;
      var restored = draft;
      if (_canEdit && draft.currentRestEndsAt != null) {
        remainingRest = draft.currentRestEndsAt!
            .difference(DateTime.now())
            .inSeconds;
        if (remainingRest > 0) {
          resting = true;
          Future.microtask(() {
            if (!ref.mounted ||
                state.session?.id != draft.id ||
                state.session?.currentRestEndsAt != draft.currentRestEndsAt ||
                !_canEdit) return;
            _startRestTimer(remainingRest, draft.currentRestEndsAt!);
          });
        } else {
          // Timer may have finished while the process was asleep or dead.
          // Remove stale OS/UI state immediately at session restoration.
          restored = _clearRestInDraft(draft);
          remainingRest = 0;
          unawaited(_native.cancelRestTimerNotification());
        }
      }

      if (pending == null && _canEdit) {
        // Use the same deterministic projection as the repository's exact
        // snapshot comparison. No unsynchronized random IDs on restore.
        restored = ActiveWorkoutRepository.withStableSeriesIds(restored);
      }

      if (Hive.isBoxOpen(HiveBoxes.metadata) &&
          ref.read(settingsProvider).unfinishedWorkoutRemindersEnabled) {
        unawaited(_rescheduleUnfinishedReminder(draft));
      }
      return ActiveWorkoutState(
        session: restored,
        globalTimerSeconds: elapsed < 0 ? 0 : elapsed,
        restTimerSeconds: remainingRest,
        isResting: resting,
      );
    }
    // A workout no longer exists but an old native countdown may survive
    // an OS/plugin restart. Do not leave a permanently pinned "0:00".
    unawaited(_native.cancelRestTimerNotification());
    return const ActiveWorkoutState();
  }

  WorkoutSession _clearRestInDraft(WorkoutSession draft) {
    final updated = WorkoutSession(
      id: draft.id,
      routineId: draft.routineId,
      routineNameSnapshot: draft.routineNameSnapshot,
      gymNameSnapshot: draft.gymNameSnapshot,
      startedAt: draft.startedAt,
      finishedAt: draft.finishedAt,
      durationSeconds: draft.durationSeconds,
      exercises: draft.exercises,
      cardioRecords: draft.cardioRecords,
      notes: draft.notes,
      currentRestEndsAt: null,
    );
    ref
        .read(activeWorkoutRepositoryProvider)
        .updateDraft(updated, preserveLastActivity: true);
    return updated;
  }

  /// Legacy synchronous entry point (Web). Keep its route contract, but
  /// reject a second start and use the same draft identity guard.
  void startWorkout(
    Routine routine,
    List<Exercise> allExercises, {
    bool? prefillFromExerciseMemory,
    String? sessionId,
    DateTime? startedAt,
    GymSessionSelection? gymContext,
  }) {
    _requireCanStart(sessionId: sessionId);
    if (ref.read(activeWorkoutRepositoryProvider).hasDraft) {
      throw StateError('Ya existe un entrenamiento guardado.');
    }
    final session = _prepareWorkout(routine, allExercises,
        prefillFromExerciseMemory: prefillFromExerciseMemory,
        sessionId: sessionId, startedAt: startedAt, gymContext: gymContext);
    _cancelTimers();
    _undoSession = null;
    state = ActiveWorkoutState(session: session);
    _persistDraft(create: true);
  }

  /// Mobile awaits the actual initial disk write before publishing a session
  /// or reporting launch success. Failure leaves the previous state untouched.
  Future<void> startWorkoutPersisted(
    Routine routine,
    List<Exercise> allExercises, {
    bool? prefillFromExerciseMemory,
    String? sessionId,
    DateTime? startedAt,
    GymSessionSelection? gymContext,
  }) async {
    _requireCanStart(sessionId: sessionId);
    _transitionInProgress = true;
    try {
      final session = _prepareWorkout(routine, allExercises,
          prefillFromExerciseMemory: prefillFromExerciseMemory,
          sessionId: sessionId, startedAt: startedAt, gymContext: gymContext);
      await ref.read(activeWorkoutRepositoryProvider).createDraft(session);
      if (!ref.mounted) return;
      _undoSession = null;
      state = ActiveWorkoutState(session: session);
      unawaited(_rescheduleUnfinishedReminder(session));
    } finally {
      _transitionInProgress = false;
    }
  }

  /// A replacement is available only for a live, editable draft. A frozen
  /// finalization/discard must first finish its own recovery.
  bool get canPrepareReplacement => state.isActive && _canEdit;

  Future<void> beginWorkoutReplacement(String newId, WorkoutSession expected) async {
    if (!canPrepareReplacement || !identical(state.session, expected)) {
      throw StateError('El entrenamiento cambió. Confirma de nuevo.');
    }
    await WorkoutOperationJournal.beginReplacement(newId, expected);
  }

  /// Prepare a new session and atomically replace the confirmed draft. No old
  /// timer, history, reservation or recovery context is cleared in advance.
  Future<void> replaceWorkoutPersisted(
    Routine routine, List<Exercise> allExercises, {
    required WorkoutSession expected,
    required String sessionId,
    required DateTime startedAt,
    GymSessionSelection? gymContext,
    bool? prefillFromExerciseMemory,
  }) async {
    WorkoutOperationGuard.requireReplacement(expected.id, sessionId);
    if (_transitionInProgress || _legacyFinalization ||
        !identical(state.session, expected)) {
      throw StateError('El entrenamiento cambió. Confirma de nuevo.');
    }
    _transitionInProgress = true;
    try {
      final replacement = _prepareWorkout(routine, allExercises,
          prefillFromExerciseMemory: prefillFromExerciseMemory,
          sessionId: sessionId, startedAt: startedAt, gymContext: gymContext);
      await WorkoutOperationJournal.prepareReplacementCommit(expected.id, sessionId);
      await ref.read(activeWorkoutRepositoryProvider).replaceDraft(expected, replacement);
      if (!ref.mounted) return;
      _publishReplacement(replacement);
    } finally {
      _transitionInProgress = false;
    }
  }

  void _publishReplacement(WorkoutSession replacement) {
    _cancelTimers();
    _undoSession = null;
    _legacyFinalization = false;
    state = ActiveWorkoutState(session: replacement);
    unawaited(_rescheduleUnfinishedReminder(replacement));
  }

  /// Resolve a confirmed launch even after an ambiguous write exception.
  /// The disk identity is authoritative; do not leave UI pointing at an
  /// old session after the new draft has been committed.
  Future<void> settleWorkoutLaunch(String sessionId) async {
    final drafts = ref.read(activeWorkoutRepositoryProvider);
    if (WorkoutOperationJournal.launchId != sessionId) {
      throw StateError('El inicio reservado cambió.');
    }
    try {
      await WorkoutOperationJournal.recoverLaunch(drafts);
    } finally {
      if (ref.mounted) {
        final current = drafts.getDraft();
        if (current != null && current.id == sessionId && state.session?.id != sessionId) {
          _publishReplacement(current);
        }
        if (Hive.isBoxOpen(HiveBoxes.history)) {
          ref.read(workoutHistoryProvider.notifier).refresh();
        }
        if (Hive.isBoxOpen(HiveBoxes.trainingPrograms) &&
            Hive.isBoxOpen(HiveBoxes.metadata)) {
          ref.read(trainingProgramListProvider.notifier).refresh();
        }
        ref.invalidate(nextProgramSessionProvider);
      }
    }
  }

  /// Prepare the session without touching timers, active state or storage.
  /// Exercise Memory prefill only copies performance values.
  WorkoutSession _prepareWorkout(
    Routine routine,
    List<Exercise> allExercises, {
    bool? prefillFromExerciseMemory,
    String? sessionId,
    DateTime? startedAt,
    GymSessionSelection? gymContext,
  }) {
    final settings = ref.read(settingsProvider);
    final defaultSideRest = settings.unilateralSideRestSeconds;

    final workoutId=sessionId??const Uuid().v4();
    final profiles=ref.read(gymProfilesProvider);
    var exercises = routine.exercises.asMap().entries
        .map((entry) {
          final slot=entry.key,re=entry.value;
          final original = allExercises.firstWhere(
            (e) => e.id == re.exerciseId,
            orElse: () => Exercise(
              id: re.exerciseId,
              name: 'Ejercicio eliminado',
              muscleGroup: '',
            ),
          );

          final instance=const Uuid().v4();
          final movement=gymContext?.movementFor(original,allExercises,slot)??original;
          final substituted=EquipmentIdentity.baseId(movement.id)!=EquipmentIdentity.baseId(original.id);
          final omitted=gymContext?.omittedSlots.contains(slot)??false;
          final resolved=gymContext?.resolve(movement,allExercises,'$workoutId:$instance',slot:slot)??movement;
          if(gymContext!=null&&!omitted&&profiles.isArchived(resolved.id)){
            throw StateError('La máquina seleccionada está archivada.');
          }
          final ex=profiles.recordingExercise(resolved);
          final isMainExercise = re.phase == RoutineExercisePhase.main;
          final phaseSetType = switch (re.phase) {
            RoutineExercisePhase.mobility => WorkoutSetType.mobility,
            RoutineExercisePhase.main => WorkoutSetType.working,
            RoutineExercisePhase.stretching => WorkoutSetType.stretching,
          };

          final sideRest = re.unilateralSideRestSeconds ?? defaultSideRest;
          final preferredStartSide =
              re.preferredUnilateralStartSide ??
              settings.preferredUnilateralStartSide;
          final warmupRest = re.warmupRestSeconds ?? re.restSeconds;
          final approachRest = re.approachRestSeconds ?? re.restSeconds;

          final sets = <WorkoutSet>[
            if (isMainExercise)
              ...List.generate(
                re.warmupSets,
                (ordinal) => WorkoutSet(
                  setId: const Uuid().v4(),
                  recordingMode: substituted ? SeriesRecordingMode.bilateral : re.modeForSeries('warmup', ordinal),
                  weight: 0,
                  reps: 0,
                  completed: false,
                  setType: WorkoutSetType.warmup,
                  restSeconds: warmupRest,
                  sideRestSeconds: sideRest,
                ),
              ),
            if (isMainExercise)
              ...List.generate(
                re.approachSets,
                (ordinal) => WorkoutSet(
                  setId: const Uuid().v4(),
                  recordingMode: substituted ? SeriesRecordingMode.bilateral : re.modeForSeries('approach', ordinal),
                  weight: 0,
                  reps: 0,
                  completed: false,
                  setType: WorkoutSetType.approach,
                  restSeconds: approachRest,
                  sideRestSeconds: sideRest,
                ),
              ),
            ...List.generate(
              re.targetSets,
              (ordinal) => WorkoutSet(
                setId: const Uuid().v4(),
                recordingMode: substituted ? SeriesRecordingMode.bilateral : re.modeForSeries(phaseSetType.name, ordinal),
                weight: 0,
                reps: 0,
                completed: false,
                setType: phaseSetType,
                restSeconds: re.restSeconds,
                sideRestSeconds: sideRest,
              ),
            ),
          ];

          final recorded=WorkoutExercise(
            instanceId: instance,
            exerciseId: ex.id,
            plannedExerciseId:original.id,
            exerciseNameSnapshot: ex.name,
            muscleGroupSnapshot: ex.muscleGroup,
            secondaryMusclesSnapshot:List.unmodifiable(ex.secondaryMuscles),
            unilateral: !substituted&&re.unilateral,
            unilateralTarget: re.unilateralTarget,
            preparationUnilateral: re.preparationUnilateral,
            preferredUnilateralStartSide: preferredStartSide,
            sameWeightForBothSides:re.sameWeightForBothSides??settings.unilateralSameWeightByDefault,
            supersetGroupId: re.supersetGroupId,
            sets: sets,
            notes:substituted?'Sustituye a: ${original.name}':(re.technicalNotes ?? ''),
          );
          return omitted?EquipmentComparisonPolicy.omitPending(recorded):recorded;
        })
        .toList(growable: false);

    final incompletePairs=exercises.where((e)=>e.isInSuperset&&e.sets.every((s)=>s.recordedOutcome=='skipped')).map((e)=>e.supersetGroupId).toSet();
    if(incompletePairs.isNotEmpty)exercises=exercises.map((e)=>incompletePairs.contains(e.supersetGroupId)?e.copyWith(clearSupersetGroup:true):e).toList(growable:false);
    var session = WorkoutSession(
      id: workoutId,
      routineId: routine.isFreeSession?null:routine.id,
      routineNameSnapshot: routine.name,
      gymNameSnapshot:gymContext?.gymName,
      startedAt: startedAt ?? DateTime.now(),
      finishedAt: startedAt ?? DateTime.now(),
      durationSeconds: 0,
      exercises: exercises,
    );

    final shouldPrefill =
        prefillFromExerciseMemory ?? settings.prefillExerciseMemoryByDefault;
    if (shouldPrefill && exercises.isNotEmpty) {
      final index = ref.read(workoutHistoryIndexProvider);
      final previous =
          ExercisePerformanceMemory.syntheticPreviousSessionForCurrentInIndex(
            index,
            session,
          );
      if (previous != null) {
        exercises = session.exercises
            .map((currentExercise) {
              if(EquipmentIdentity.isNonMass(currentExercise.exerciseId))return currentExercise;
              WorkoutExercise? aligned;
              for (final candidate in previous.exercises) {
                if (candidate.instanceId == currentExercise.instanceId) {
                  aligned = candidate;
                  break;
                }
              }
              if (aligned == null) return currentExercise;
              return ExerciseMemoryActions.applyPreviousExercise(
                current: currentExercise,
                previousAligned: aligned,
                sameWeightForBothSides: currentExercise.sameWeightForBothSides??settings.unilateralSameWeightByDefault,
              );
            })
            .toList(growable: false);
        session = WorkoutSession(
          id: session.id,
          routineId: session.routineId,
          routineNameSnapshot: session.routineNameSnapshot,
      gymNameSnapshot: session.gymNameSnapshot,
          startedAt: session.startedAt,
          finishedAt: session.finishedAt,
          durationSeconds: session.durationSeconds,
          exercises: exercises,
          notes: session.notes,
          cardioRecords: session.cardioRecords,
          currentRestEndsAt: session.currentRestEndsAt,
        );
      }
    }

    return session;
  }

  WorkoutExercise _withSets(WorkoutExercise exercise, List<WorkoutSet> sets) {
    return exercise.copyWith(sets: sets);
  }

  void _captureUndo() {
    final session = state.session;
    if (session == null) return;
    _undoSession = session;
    state = state.copyWith(canUndo: true);
  }

  /// A contextual undo must never undo another action performed after the
  /// snackbar was shown. The snapshot is deliberately identity-checked.
  bool undoLastActionIfUnchanged(WorkoutSession expected) {
    if(!identical(state.session,expected)||_undoSession?.id!=expected.id)return false;
    return undoLastAction();
  }

  bool undoLastAction() {
    if (!_canEdit) return false;
    final previous = _undoSession;
    if (previous == null) return false;

    _restTimer?.cancel();
    _native.cancelRestTimerNotification();
    _undoSession = null;

    final now = DateTime.now();
    final remaining = previous.currentRestEndsAt == null
        ? 0
        : previous.currentRestEndsAt!.difference(now).inSeconds;
    final resting = remaining > 0;
    state = ActiveWorkoutState(
      session: previous,
      globalTimerSeconds: now.difference(previous.startedAt).inSeconds,
      restTimerSeconds: resting ? remaining : 0,
      isResting: resting,
      canUndo: false,
    );
    _persistDraft();
    if (resting) {
      _startRestTimer(remaining, previous.currentRestEndsAt!);
    }
    return true;
  }

  /// Resolve the live set before editing; a stale row/dialog must not write
  /// into another exercise after a reorder or replace.
  WorkoutSet? entrySet(int exerciseIndex,int setIndex,{required String instanceId,
      required bool unilateral, String? setId}) {
    if (!_canEdit) return null;
    final session=state.session;
    if(session==null||exerciseIndex<0||exerciseIndex>=session.exercises.length)return null;
    final exercise=session.exercises[exerciseIndex];
    if(exercise.instanceId!=instanceId||EquipmentIdentity.isNonMass(exercise.exerciseId)||setIndex<0||setIndex>=exercise.sets.length)return null;
    final set=exercise.sets[setIndex];
    if (setId != null && set.setId != setId) return null;
    return exercise.usesUnilateralTracking(set)==unilateral?set:null;
  }

  bool recordBilateralEntry(int exerciseIndex,int setIndex,{
    required String instanceId,required WorkoutEntryValues entry, String? setId,
  }) {
    if (!_canEdit) return false;
    final current=entrySet(exerciseIndex,setIndex,instanceId:instanceId,unilateral:false,setId:setId);
    if(current==null||current.resolved||!entry.canComplete)return false;
    updateSet(exerciseIndex,setIndex,entry.applyTo(current,completed:true));
    return true;
  }

  /// Explicit non-mass entry. Labels stay text and are never interpreted as kg.
  bool recordResistance(int exerciseIndex,int setIndex,{required String instanceId,
      required String label,required int reps,WorkoutSide? side,String? setId}){
    if (!_canEdit) return false;
    final session=state.session;
    final clean=label.trim();
    if(session==null||clean.isEmpty||clean.length>40||reps<=0||reps>10000||
        exerciseIndex<0||exerciseIndex>=session.exercises.length)return false;
    final e=session.exercises[exerciseIndex];
    if(e.instanceId!=instanceId||!EquipmentIdentity.isNonMass(e.exerciseId)||
        setIndex<0||setIndex>=e.sets.length)return false;
    final current=e.sets[setIndex];
    if((setId!=null&&current.setId!=setId)||current.resolved||
        e.usesUnilateralTracking(current)!=(side!=null))return false;
    WorkoutSet next;
    if(side==null){
      next=current.copyWith(weight:0,reps:reps,resistanceLabel:clean,completed:true,clearRir:true);
    }else{
      if(current.completedForSide(side)||current.omittedForSide(side))return false;
      final left=side==WorkoutSide.left;
      next=current.copyWith(weight:0,clearRecordedOutcome:true,clearRir:true,
        leftWeight:left?0:null,rightWeight:left?null:0,
        leftReps:left?reps:null,rightReps:left?null:reps,
        leftResistanceLabel:left?clean:null,rightResistanceLabel:left?null:clean,
        leftCompleted:left?true:current.leftCompleted,rightCompleted:left?current.rightCompleted:true,
        completed:left?current.rightCompleted:current.leftCompleted);
      if(next.completed)next=next.copyWith(reps:next.performanceReps);
    }
    updateSet(exerciseIndex,setIndex,next);
    return true;
  }

  void updateSet(int exerciseIndex, int setIndex, WorkoutSet updatedSet) {
    if (!_canEdit) return;
    if (state.session == null||exerciseIndex<0||exerciseIndex>=state.session!.exercises.length) return;
    final e=state.session!.exercises[exerciseIndex];
    if(EquipmentIdentity.isNonMass(e.exerciseId)&&(updatedSet.weight!=0||(updatedSet.leftWeight??0)!=0||(updatedSet.rightWeight??0)!=0))return;
    _captureUndo();
    _updateSetInternal(exerciseIndex, setIndex, updatedSet);
  }

  void _updateSetInternal(
    int exerciseIndex,
    int setIndex,
    WorkoutSet updatedSet,
  ) {
    if (state.session == null) return;
    final exercises = List<WorkoutExercise>.from(state.session!.exercises);
    if (exerciseIndex < 0 || exerciseIndex >= exercises.length) return;
    final sets = List<WorkoutSet>.from(exercises[exerciseIndex].sets);
    if (setIndex < 0 || setIndex >= sets.length) return;

    final old = sets[setIndex];
    if (old.setId.isNotEmpty && updatedSet.setId.isNotEmpty && old.setId != updatedSet.setId) return;
    final wasCompleted = old.completed;
    updatedSet = updatedSet.copyWith(
      setId: old.setId.isNotEmpty ? old.setId :
          (updatedSet.setId.isNotEmpty ? updatedSet.setId : const Uuid().v4()),
      recordingMode: updatedSet.recordingMode ?? old.recordingMode,
    );
    sets[setIndex] = updatedSet;
    exercises[exerciseIndex] = _withSets(exercises[exerciseIndex], sets);

    state = state.copyWith(
      session: _rebuildSession(exercises, state.session?.currentRestEndsAt),
    );
    _persistDraft();

    if (!wasCompleted && updatedSet.completed) {
      final decision = WorkoutRestPolicy.decide(
        mode: ref.read(settingsProvider).restTimingMode,
        exercises: exercises,
        exerciseIndex: exerciseIndex,
        setIndex: setIndex,
      );
      if (decision.shouldStartRest && decision.restSeconds > 0) {
        _maybeStartRest(decision.restSeconds, exercises);
      } else if (ref.read(settingsProvider).autoRestEnabled) {
        _restTimer?.cancel();
        unawaited(_native.cancelRestTimerNotification());
        state = state.copyWith(
          isResting: false,
          restTimerSeconds: 0,
          session: _rebuildSession(exercises, null),
        );
        _persistDraft();
      }
    }
  }

  bool applyPreviousExercise(
    int exerciseIndex,
    WorkoutExercise previousAligned,
  ) {
    if (!_canEdit) return false;
    if (state.session == null ||
        exerciseIndex < 0 ||
        exerciseIndex >= state.session!.exercises.length) {
      return false;
    }
    final current = state.session!.exercises[exerciseIndex];
    if (current.exerciseId != previousAligned.exerciseId||EquipmentIdentity.isNonMass(current.exerciseId)) return false;

    final updated = ExerciseMemoryActions.applyPreviousExercise(
      current: current,
      previousAligned: previousAligned,
      sameWeightForBothSides: current.sameWeightForBothSides??ref.read(settingsProvider).unilateralSameWeightByDefault,
    );
    _captureUndo();
    final exercises = List<WorkoutExercise>.from(state.session!.exercises);
    exercises[exerciseIndex] = updated;
    state = state.copyWith(
      session: _rebuildSession(exercises, state.session?.currentRestEndsAt),
    );
    _persistDraft();
    return true;
  }

  bool copyPreviousSet(int exerciseIndex, int setIndex) {
    if (!_canEdit) return false;
    if (state.session == null ||
        exerciseIndex < 0 ||
        exerciseIndex >= state.session!.exercises.length) {
      return false;
    }
    final current = state.session!.exercises[exerciseIndex];
    if(EquipmentIdentity.isNonMass(current.exerciseId))return false;
    final updated = ExerciseMemoryActions.copyPreviousSet(
      current: current,
      setIndex: setIndex,
      sameWeightForBothSides: current.sameWeightForBothSides??ref.read(settingsProvider).unilateralSameWeightByDefault,
    );
    if (identical(updated, current)) return false;

    _captureUndo();
    final exercises = List<WorkoutExercise>.from(state.session!.exercises);
    exercises[exerciseIndex] = updated;
    state = state.copyWith(
      session: _rebuildSession(exercises, state.session?.currentRestEndsAt),
    );
    _persistDraft();
    return true;
  }

  void editUnilateralSide(int exerciseIndex,int setIndex,WorkoutSide side,{
    required double weight,required int reps,required int? rir,
  }) {
    if (!_canEdit) return;
    final session=state.session;
    if(session==null||exerciseIndex<0||exerciseIndex>=session.exercises.length)return;
    final exercise=session.exercises[exerciseIndex];
    if(setIndex<0||setIndex>=exercise.sets.length)return;
    final current=exercise.sets[setIndex];
    if(!exercise.usesUnilateralTracking(current)||EquipmentIdentity.isNonMass(exercise.exerciseId))return;
    final updated=UnilateralSetCoordinator.editSide(current,side,
      weight:weight,reps:reps,rir:rir,
      sameWeightForBothSides:exercise.sameWeightForBothSides??ref.read(settingsProvider).unilateralSameWeightByDefault);
    if(!identical(updated,current))updateSet(exerciseIndex,setIndex,updated);
  }

  /// Snapshots the current shared inputs into the selected unilateral side.
  /// When same-weight mode is enabled, the second side inherits the first
  /// side's actual load while reps/RIR may still differ.
  bool toggleUnilateralSide(
    int exerciseIndex,
    int setIndex, {
    required bool left,
    bool useSideValues = false,
    WorkoutEntryValues? entry,
    String? instanceId,
  }) {
    if (!_canEdit) return false;
    if (state.session == null) return false;
    if(exerciseIndex<0||exerciseIndex>=state.session!.exercises.length)return false;
    final exercise = state.session!.exercises[exerciseIndex];
    if(instanceId!=null&&exercise.instanceId!=instanceId)return false;
    if(setIndex<0||setIndex>=exercise.sets.length)return false;
    final current = exercise.sets[setIndex];
    if (!exercise.usesUnilateralTracking(current)||EquipmentIdentity.isNonMass(exercise.exerciseId)) return false;
    final settings = ref.read(settingsProvider);
    final side=left?WorkoutSide.left:WorkoutSide.right;
    if (current.omittedForSide(side) || current.recordedOutcome != null) return false;
    final result = entry==null
      ? UnilateralSetCoordinator.toggleSide(current,side,
          sameWeightForBothSides:exercise.sameWeightForBothSides??settings.unilateralSameWeightByDefault,useSideValues:useSideValues)
      : UnilateralSetCoordinator.completeEntry(current,side,entry,
          sameWeightForBothSides:exercise.sameWeightForBothSides??settings.unilateralSameWeightByDefault);
    if(result==null)return false;

    _captureUndo();
    _updateSetInternal(exerciseIndex, setIndex, result.set);

    if (result.shouldStartInterSideRest && !result.set.resolved) {
      final updatedExercises = state.session?.exercises;
      if (updatedExercises != null) {
        _maybeStartRest(result.set.sideRestSeconds, updatedExercises);
      }
    }
    return true;
  }

  WorkoutSide? recommendedUnilateralFirstSide(int exerciseIndex, int setIndex) {
    if (state.session == null ||
        exerciseIndex < 0 ||
        exerciseIndex >= state.session!.exercises.length) {
      return null;
    }
    final exercise = state.session!.exercises[exerciseIndex];
    if (setIndex < 0 || setIndex >= exercise.sets.length) {
      return null;
    }
    final set = exercise.sets[setIndex];
    if (!exercise.usesUnilateralTracking(set)) return null;

    final preferred = switch (exercise.preferredUnilateralStartSide) {
      PreferredWorkoutSide.left => WorkoutSide.left,
      PreferredWorkoutSide.right => WorkoutSide.right,
      PreferredWorkoutSide.automatic => null,
    };
    return UnilateralSetCoordinator.recommendedFirstSide(
      preferred: preferred,
      set: set,
    );
  }

  void updateSideRestSeconds(int exerciseIndex, int setIndex, int seconds) {
    if (!_canEdit) return;
    if (state.session == null || seconds < 0 || exerciseIndex < 0 ||
        exerciseIndex >= state.session!.exercises.length) return;
    final exercise = state.session!.exercises[exerciseIndex];
    if (setIndex < 0 || setIndex >= exercise.sets.length) return;
    final set = exercise.sets[setIndex];
    updateSet(exerciseIndex, setIndex, set.copyWith(sideRestSeconds: seconds));
  }

  /// Explicit user action. Never overwrite recorded work, completed sides,
  /// preparation sets or outcome markers. One undo/draft mutation.
  bool applyReferenceLoad(int exerciseIndex,String instanceId,double kg){
    if (!_canEdit) return false;
    final session=state.session;
    if(session==null||exerciseIndex<0||exerciseIndex>=session.exercises.length||!kg.isFinite||kg<=0)return false;
    final current=session.exercises[exerciseIndex];
    if(current.instanceId!=instanceId||current.hasUnilateralSeries||EquipmentIdentity.isNonMass(current.exerciseId))return false;
    var changed=false;
    final sets=current.sets.map((set){
      if(set.hasEvidence||set.warmup||set.weight==kg)return set;
      changed=true;
      return set.copyWith(weight:kg);
    }).toList(growable:false);
    if(!changed)return false;
    _captureUndo();
    final exercises=List<WorkoutExercise>.from(session.exercises);
    exercises[exerciseIndex]=current.copyWith(sets:sets);
    state=state.copyWith(session:_rebuildSession(exercises,session.currentRestEndsAt));
    _persistDraft();
    return true;
  }

  /// Apply explicit per-side reference without changing recorded work or reps/RIR.
  /// Shared-weight mode accepts a common value only (side == null).
  bool applyUnilateralReferenceLoad(int exerciseIndex, String instanceId, double kg, {WorkoutSide? side}) {
    if (!_canEdit) return false;
    final session = state.session;
    if (session == null || exerciseIndex < 0 || exerciseIndex >= session.exercises.length || !kg.isFinite || kg <= 0) return false;
    final current = session.exercises[exerciseIndex];
    if (current.instanceId != instanceId || !current.unilateral||EquipmentIdentity.isNonMass(current.exerciseId)) return false;
    final shared = current.sameWeightForBothSides ?? ref.read(settingsProvider).unilateralSameWeightByDefault;
    if (shared != (side == null)) return false;
    var changed = false;
    final sets = current.sets.map((set) {
      if (!current.usesUnilateralTracking(set) || set.completed || set.warmup || set.recordedOutcome != null || set.leftOmitted || set.rightOmitted) return set;
      if (shared && (set.leftCompleted || set.rightCompleted)) return set;
      if (side != null && set.completedForSide(side)) return set;
      final left = side != WorkoutSide.right;
      final right = side != WorkoutSide.left;
      if ((!left || set.weightForSide(WorkoutSide.left) == kg) &&
          (!right || set.weightForSide(WorkoutSide.right) == kg)) return set;
      changed = true;
      return set.copyWith(
        weight: shared ? kg : null,
        leftWeight: left ? kg : null,
        leftReps: left ? set.repsForSide(WorkoutSide.left) : null,
        leftRir: left ? set.rirForSide(WorkoutSide.left) : null,
        rightWeight: right ? kg : null,
        rightReps: right ? set.repsForSide(WorkoutSide.right) : null,
        rightRir: right ? set.rirForSide(WorkoutSide.right) : null,
      );
    }).toList(growable: false);
    if (!changed) return false;
    _captureUndo();
    final exercises = List<WorkoutExercise>.from(session.exercises);
    exercises[exerciseIndex] = current.copyWith(sets: sets);
    state = state.copyWith(session: _rebuildSession(exercises, session.currentRestEndsAt));
    _persistDraft();
    return true;
  }

  void configureExerciseUnilateral(
    int exerciseIndex, {
    required bool unilateral,
    UnilateralTarget target = UnilateralTarget.other,
    bool preparationUnilateral = true,
    int? sideRestSeconds,
    PreferredWorkoutSide? preferredStartSide,
    bool? sameWeightForBothSides,
  }) {
    if (!_canEdit) return;
    if (state.session == null || exerciseIndex < 0 || exerciseIndex >= state.session!.exercises.length) return;
    _captureUndo();
    final exercises = List<WorkoutExercise>.from(state.session!.exercises);
    final current = exercises[exerciseIndex];
    final settings = ref.read(settingsProvider);
    final configuredSideRest =
        (sideRestSeconds ?? settings.unilateralSideRestSeconds)
            .clamp(0, 600)
            .toInt();
    final configuredStartSide =
        preferredStartSide ?? current.preferredUnilateralStartSide;

    bool usesUnilateral(WorkoutSet set) {
      if (!unilateral) return false;
      if (set.setType == WorkoutSetType.warmup ||
          set.setType == WorkoutSetType.approach) {
        return preparationUnilateral;
      }
      return true;
    }

    final sets = current.sets.map((set) {
      final defaultsChanged = unilateral != current.unilateral ||
          preparationUnilateral != current.preparationUnilateral;
      final mode = defaultsChanged
          ? (usesUnilateral(set) ? SeriesRecordingMode.unilateral : SeriesRecordingMode.bilateral)
          : SeriesRecordingPolicy.modeOf(current, set);
      final next = SeriesRecordingPolicy.changeMode(current, set, mode);
      return set.hasEvidence ? next : next.copyWith(sideRestSeconds: configuredSideRest);
    }).toList();

    exercises[exerciseIndex] = current.copyWith(
      sets: sets,
      unilateral: unilateral,
      unilateralTarget: target,
      preparationUnilateral: preparationUnilateral,
      preferredUnilateralStartSide: configuredStartSide,
      sameWeightForBothSides:sameWeightForBothSides??current.sameWeightForBothSides??settings.unilateralSameWeightByDefault,
    );
    state = state.copyWith(
      session: _rebuildSession(exercises, state.session?.currentRestEndsAt),
    );
    _persistDraft();
  }

  bool changeSeriesMode(int exerciseIndex, int setIndex, String instanceId,
      String setId, SeriesRecordingMode mode) =>
    _mutateSeries(exerciseIndex, setIndex, instanceId, setId, (exercise, set) =>
      set.hasEvidence ? set : SeriesRecordingPolicy.changeMode(exercise, set, mode));

  bool omitSeries(int exerciseIndex, int setIndex, String instanceId, String setId,
      {WorkoutSide? side}) =>
    _mutateSeries(exerciseIndex, setIndex, instanceId, setId, (exercise, set) =>
      side != null && !exercise.usesUnilateralTracking(set)
        ? set : SeriesRecordingPolicy.omit(set, side: side));

  bool restoreSeries(int exerciseIndex, int setIndex, String instanceId, String setId,
      {WorkoutSide? side}) =>
    _mutateSeries(exerciseIndex, setIndex, instanceId, setId, (exercise, set) =>
      SeriesRecordingPolicy.restore(set, side: side));

  bool markSeriesFailed(int exerciseIndex, int setIndex, String instanceId, String setId) =>
    _mutateSeries(exerciseIndex, setIndex, instanceId, setId, (_, set) =>
      set.hasEvidence ? set : set.copyWith(recordedOutcome: 'failed'));

  /// Retain every recorded side; reopen only explicit omissions.
  bool restoreExerciseOmissions(int exerciseIndex, String instanceId) {
    final session = state.session;
    if (!_canEdit || session == null || exerciseIndex < 0 ||
        exerciseIndex >= session.exercises.length) return false;
    final current = session.exercises[exerciseIndex];
    if (current.instanceId != instanceId) return false;
    final sets = current.sets.map((set) =>
      set.recordedOutcome == 'skipped' || set.leftOmitted || set.rightOmitted
        ? SeriesRecordingPolicy.restore(set) : set).toList();
    if (List.generate(sets.length, (i) => identical(sets[i], current.sets[i])).every((same) => same)) return false;
    _captureUndo();
    final exercises = session.exercises.toList();
    exercises[exerciseIndex] = current.copyWith(sets: sets);
    state = state.copyWith(session: _rebuildSession(exercises, session.currentRestEndsAt));
    _persistDraft();
    return true;
  }

  /// Deletion in the active editor is for untouched slots only.
  bool removePendingSeries(int exerciseIndex, int setIndex, String instanceId, String setId) {
    final session = state.session;
    if (!_canEdit || session == null || exerciseIndex < 0 ||
        exerciseIndex >= session.exercises.length) return false;
    final exercise = session.exercises[exerciseIndex];
    if (exercise.instanceId != instanceId || exercise.sets.length <= 1 ||
        setIndex < 0 || setIndex >= exercise.sets.length) return false;
    final set = exercise.sets[setIndex];
    if (set.setId != setId || set.hasEvidence) return false;
    removeSet(exerciseIndex, setIndex);
    return true;
  }

  bool _mutateSeries(int exerciseIndex, int setIndex, String instanceId, String setId,
      WorkoutSet Function(WorkoutExercise, WorkoutSet) transform) {
    final session = state.session;
    if (!_canEdit || session == null || exerciseIndex < 0 ||
        exerciseIndex >= session.exercises.length) return false;
    final exercise = session.exercises[exerciseIndex];
    if (exercise.instanceId != instanceId || setIndex < 0 ||
        setIndex >= exercise.sets.length) return false;
    final set = exercise.sets[setIndex];
    if (set.setId != setId) return false;
    final next = transform(exercise, set);
    if (identical(next, set)) return false;
    updateSet(exerciseIndex, setIndex, next);
    return true;
  }

  bool omitExercise(int exerciseIndex,String instanceId){
    if (!_canEdit) return false;
    final session=state.session;
    if(session==null||exerciseIndex<0||exerciseIndex>=session.exercises.length)return false;
    final current=session.exercises[exerciseIndex];
    if(current.instanceId!=instanceId)return false;
    final next=EquipmentComparisonPolicy.omitPending(
      current, resolveLegacyPartial: true,
    );
    if (List.generate(next.sets.length, (i) => identical(next.sets[i], current.sets[i])).every((same) => same)) return false;
    _captureUndo();
    final exercises=List<WorkoutExercise>.from(session.exercises);
    exercises[exerciseIndex]=next;
    state=state.copyWith(session:_rebuildSession(exercises,session.currentRestEndsAt));
    _persistDraft();
    return true;
  }

  void updateExerciseNotes(int exerciseIndex, String notes) {
    if (!_canEdit) return;
    if (state.session == null) return;
    if (exerciseIndex < 0 || exerciseIndex >= state.session!.exercises.length) {
      return;
    }

    _captureUndo();
    final exercises = List<WorkoutExercise>.from(state.session!.exercises);
    final current = exercises[exerciseIndex];
    exercises[exerciseIndex] = current.copyWith(notes: notes.trim());

    state = state.copyWith(
      session: _rebuildSession(exercises, state.session?.currentRestEndsAt),
    );
    _persistDraft();
  }

  /// Change only this occurrence, never the routine or the recorded history.
  bool changeEquipment(int index,Exercise target){
    if (!_canEdit) return false;
    final session=state.session;
    if(session==null||index<0||index>=session.exercises.length)return false;
    final current=session.exercises[index];
    if(!EquipmentIdentity.canChange(current)||
      EquipmentIdentity.baseId(current.exerciseId)!=EquipmentIdentity.baseId(target.id))return false;
    if(session.gymNameSnapshot!=null&&!EquipmentIdentity.isUnidentified(target.id)&&
      !EquipmentIdentity.belongsToGym(target,session.gymNameSnapshot!))return false;
    final profiles=ref.read(gymProfilesProvider);
    if(profiles.isArchived(target.id))return false;
    final recording=profiles.recordingExercise(target);
    if(current.exerciseId==recording.id)return true;
    _captureUndo();
    final exercises=session.exercises.toList();
    exercises[index]=EquipmentIdentity.changePending(current,recording);
    state=state.copyWith(session:_rebuildSession(exercises,session.currentRestEndsAt));
    _persistDraft();
    return true;
  }

  /// Replaces an exercise only while it has no completed work. This avoids
  /// attributing completed sets from the old movement to the replacement.
  /// The set structure/rests are preserved, while performance values reset.
  bool replaceExercise(int exerciseIndex, Exercise replacement) {
    if (!_canEdit) return false;
    if (state.session == null) return false;
    if (exerciseIndex < 0 || exerciseIndex >= state.session!.exercises.length) {
      return false;
    }

    final exercises = List<WorkoutExercise>.from(state.session!.exercises);
    final current = exercises[exerciseIndex];
    final hasCompletedWork = current.sets.any(
      (set) => set.completed || set.leftCompleted || set.rightCompleted,
    );
    if (hasCompletedWork || !EquipmentIdentity.canChange(current) || ref.read(gymProfilesProvider).isArchived(replacement.id)) return false;
    final replacementContext=_contextualExercise(replacement);

    _captureUndo();
    final resetSets = current.sets
        .map(
          (set) => WorkoutSet(
            setId: set.setId.isEmpty ? const Uuid().v4() : set.setId,
            recordingMode: SeriesRecordingMode.bilateral,
            weight: 0,
            reps: 0,
            completed: false,
            setType: set.setType,
            restSeconds: set.restSeconds,
            sideRestSeconds: set.sideRestSeconds,
          ),
        )
        .toList(growable: false);

    exercises[exerciseIndex] = WorkoutExercise(
      instanceId: current.instanceId.isEmpty ? const Uuid().v4() : current.instanceId,
      exerciseId: replacementContext.id,
      plannedExerciseId:current.plannedExerciseId??current.exerciseId,
      exerciseNameSnapshot: replacementContext.name,
      muscleGroupSnapshot: replacementContext.muscleGroup,
      secondaryMusclesSnapshot:List.unmodifiable(replacementContext.secondaryMuscles),
      sets: resetSets,
      notes:current.notes.isEmpty?'Sustituye a: ${current.exerciseNameSnapshot}':
        'Sustituye a: ${current.exerciseNameSnapshot}\nNota anterior: ${current.notes}',
      supersetGroupId: current.supersetGroupId,
    );

    state = state.copyWith(
      session: _rebuildSession(exercises, state.session?.currentRestEndsAt),
    );
    _persistDraft();
    return true;
  }

  /// Move only unresolved, untouched slots to a new exercise occurrence.
  /// The template and all original results/outcomes remain unchanged.
  bool replacePendingExercise(int index, String instanceId, Exercise replacement,
      {SeriesRecordingMode mode = SeriesRecordingMode.bilateral}) {
    final session = state.session;
    if (!_canEdit || session == null || index < 0 ||
        index >= session.exercises.length ||
        ref.read(gymProfilesProvider).isArchived(replacement.id)) return false;
    final current = session.exercises[index];
    if (current.instanceId != instanceId) return false;
    final target = _contextualExercise(replacement);
    if (target.id == current.exerciseId) return false;
    final pending = current.sets.where((set) => !set.hasEvidence).toList();
    if (pending.isEmpty) return false;
    final preserved = current.sets.where((set) => set.hasEvidence).toList();
    final replacementEntry = WorkoutExercise(
      instanceId: preserved.isEmpty ? current.instanceId : const Uuid().v4(),
      exerciseId: target.id,
      plannedExerciseId: current.plannedExerciseId ?? current.exerciseId,
      exerciseNameSnapshot: target.name,
      muscleGroupSnapshot: target.muscleGroup,
      secondaryMusclesSnapshot: List.unmodifiable(target.secondaryMuscles),
      notes: 'Sustituye a: ${current.exerciseNameSnapshot}',
      unilateral: mode == SeriesRecordingMode.unilateral,
      supersetGroupId: preserved.isEmpty ? current.supersetGroupId : null,
      sets: [for (final set in pending) SeriesRecordingPolicy.emptyLike(set, mode: mode)],
    );
    _captureUndo();
    final exercises = session.exercises.toList();
    if (preserved.isEmpty) {
      exercises[index] = replacementEntry;
    } else {
      // A split cannot silently transfer the original superset to the new
      // occurrence. Release both partners to avoid invalid round alignment.
      final group = current.supersetGroupId;
      if (group != null) {
        for (var i = 0; i < exercises.length; i++) {
          if (exercises[i].supersetGroupId == group) {
            exercises[i] = exercises[i].copyWith(clearSupersetGroup: true);
          }
        }
      }
      exercises[index] = current.copyWith(sets: preserved, clearSupersetGroup: true);
      exercises.insert(index + 1, replacementEntry);
    }
    state = state.copyWith(session: _rebuildSession(exercises, session.currentRestEndsAt));
    _persistDraft();
    return true;
  }

  /// Crea una superserie de exactamente dos ejercicios. Si alguno ya estaba
  /// agrupado, primero se libera su grupo anterior para evitar grupos huérfanos
  /// o de más de dos elementos.
  bool createSuperset(int firstIndex, int secondIndex) {
    if (!_canEdit) return false;
    if (state.session == null || firstIndex == secondIndex) return false;
    final source = state.session!.exercises;
    if (firstIndex < 0 || firstIndex >= source.length) return false;
    if (secondIndex < 0 || secondIndex >= source.length) return false;

    _captureUndo();
    final groupsToClear = <String>{};
    final firstGroup = source[firstIndex].supersetGroupId;
    final secondGroup = source[secondIndex].supersetGroupId;
    if (firstGroup != null) groupsToClear.add(firstGroup);
    if (secondGroup != null) groupsToClear.add(secondGroup);

    final exercises = source
        .map((exercise) {
          if (exercise.supersetGroupId != null &&
              groupsToClear.contains(exercise.supersetGroupId)) {
            return exercise.copyWith(clearSupersetGroup: true);
          }
          return exercise;
        })
        .toList(growable: false);

    final groupId = const Uuid().v4();
    exercises[firstIndex] = exercises[firstIndex].copyWith(
      supersetGroupId: groupId,
    );
    exercises[secondIndex] = exercises[secondIndex].copyWith(
      supersetGroupId: groupId,
    );

    state = state.copyWith(
      session: _rebuildSession(exercises, state.session?.currentRestEndsAt),
    );
    _persistDraft();
    return true;
  }

  bool removeSuperset(int exerciseIndex) {
    if (!_canEdit) return false;
    if (state.session == null) return false;
    final source = state.session!.exercises;
    if (exerciseIndex < 0 || exerciseIndex >= source.length) return false;
    final groupId = source[exerciseIndex].supersetGroupId;
    if (groupId == null) return false;

    _captureUndo();
    final exercises = source
        .map(
          (exercise) => exercise.supersetGroupId == groupId
              ? exercise.copyWith(clearSupersetGroup: true)
              : exercise,
        )
        .toList(growable: false);

    state = state.copyWith(
      session: _rebuildSession(exercises, state.session?.currentRestEndsAt),
    );
    _persistDraft();
    return true;
  }

  void _maybeStartRest(int seconds, List<WorkoutExercise> exercises) {
    final autoRestEnabled = ref.read(settingsProvider).autoRestEnabled;
    if (!autoRestEnabled || seconds <= 0) return;
    final endsAt = DateTime.now().add(Duration(seconds: seconds));
    state = state.copyWith(session: _rebuildSession(exercises, endsAt));
    _persistDraft();
    _startRestTimer(seconds, endsAt);
  }

  void addSet(
    int exerciseIndex, {
    WorkoutSetType setType = WorkoutSetType.working,
    SeriesRecordingMode? recordingMode,
  }) {
    if (!_canEdit) return;
    if (state.session == null) return;

    _captureUndo();
    final exercises = List<WorkoutExercise>.from(state.session!.exercises);
    if (exerciseIndex < 0 || exerciseIndex >= exercises.length) return;
    final exercise = exercises[exerciseIndex];
    final sets = List<WorkoutSet>.from(exercise.sets);
    WorkoutSet? sameType;
    for (final candidate in sets.reversed) {
      if (candidate.setType == setType) {
        sameType = candidate;
        break;
      }
    }
    final inheritedRest =
        sameType?.restSeconds ?? (sets.isNotEmpty ? sets.last.restSeconds : 90);
    final inheritedSideRest =
        sameType?.sideRestSeconds ??
        (sets.isNotEmpty
            ? sets.last.sideRestSeconds
            : ref.read(settingsProvider).unilateralSideRestSeconds);
    sets.add(
      WorkoutSet(
        setId: const Uuid().v4(),
        recordingMode: recordingMode ?? (sameType == null
            ? (exercise.usesUnilateralTracking(WorkoutSet(weight: 0, reps: 0,
                completed: false, setType: setType))
                ? SeriesRecordingMode.unilateral : SeriesRecordingMode.bilateral)
            : SeriesRecordingPolicy.modeOf(exercise, sameType)),
        weight: 0,
        reps: 0,
        completed: false,
        setType: setType,
        restSeconds: inheritedRest,
        sideRestSeconds: inheritedSideRest,
      ),
    );

    exercises[exerciseIndex] = _withSets(exercises[exerciseIndex], sets);
    state = state.copyWith(
      session: _rebuildSession(exercises, state.session?.currentRestEndsAt),
    );
    _persistDraft();
  }

  void removeSet(int exerciseIndex, int setIndex) {
    if (!_canEdit) return;
    if (state.session == null) return;

    final exercises = List<WorkoutExercise>.from(state.session!.exercises);
    if (exerciseIndex < 0 || exerciseIndex >= exercises.length) return;
    final sets = List<WorkoutSet>.from(exercises[exerciseIndex].sets);
    if (sets.length <= 1 || setIndex < 0 || setIndex >= sets.length) return;
    _captureUndo();
    // Remove the selected object only. Never copy weights/reps to neighbors.
    sets.removeAt(setIndex);
    exercises[exerciseIndex] = _withSets(exercises[exerciseIndex], sets);

    state = state.copyWith(
      session: _rebuildSession(exercises, state.session?.currentRestEndsAt),
    );
    _persistDraft();
  }

  Exercise _contextualExercise(Exercise exercise){
    final session=state.session!;
    final gym=session.gymNameSnapshot;
    final resolved=gym==null||EquipmentIdentity.belongsToGym(exercise,gym)?exercise:GymSessionSelection(gymName:gym).resolve(exercise,
      ref.read(exerciseListProvider),'${session.id}:${const Uuid().v4()}');
    return ref.read(gymProfilesProvider).recordingExercise(resolved);
  }

  void addExercise(Exercise exercise) {
    if (!_canEdit) return;
    if (state.session == null) return;
    if(ref.read(gymProfilesProvider).isArchived(exercise.id))return;
    final contextual=_contextualExercise(exercise);

    _captureUndo();
    final exercises = List<WorkoutExercise>.from(state.session!.exercises);
    final sideRest = ref.read(settingsProvider).unilateralSideRestSeconds;
    exercises.add(
      WorkoutExercise(
        instanceId: const Uuid().v4(),
        exerciseId: contextual.id,
        exerciseNameSnapshot: contextual.name,
        muscleGroupSnapshot: contextual.muscleGroup,
        secondaryMusclesSnapshot:List.unmodifiable(contextual.secondaryMuscles),
        sets: [
          WorkoutSet(
            setId: const Uuid().v4(),
            recordingMode: SeriesRecordingMode.bilateral,
            weight: 0,
            reps: 0,
            completed: false,
            restSeconds: 90,
            sideRestSeconds: sideRest,
          ),
        ],
      ),
    );

    state = state.copyWith(
      session: _rebuildSession(exercises, state.session?.currentRestEndsAt),
    );
    _persistDraft();
  }

  void reorderExercises(int oldIndex, int newIndex) {
    if (!_canEdit) return;
    if (state.session == null) return;
    final exercises = List<WorkoutExercise>.from(state.session!.exercises);
    if (oldIndex < 0 || oldIndex >= exercises.length ||
        newIndex < 0 || newIndex > exercises.length) return;
    _captureUndo();
    if (oldIndex < newIndex) newIndex -= 1;
    final item = exercises.removeAt(oldIndex);
    exercises.insert(newIndex, item);
    state = state.copyWith(
      session: _rebuildSession(exercises, state.session?.currentRestEndsAt),
    );
    _persistDraft();
  }

  /// Adds seconds to this active rest only. Routine and per-set durations
  /// never change, even after the workout is resumed.
  bool addRestSeconds(int seconds) {
    if (!_canEdit) return false;
    final session = state.session;
    if (session == null || !state.isResting) return false;
    final end = RestTimerAdjustment.extend(
      endsAt: session.currentRestEndsAt,
      now: DateTime.now(),
      additionalSeconds: seconds,
    );
    if (end == null) return false;
    final remaining =
        (end.difference(DateTime.now()).inMilliseconds + 999) ~/ 1000;
    state = state.copyWith(
      session: _rebuildSession(session.exercises, end),
      isResting: true,
      restTimerSeconds: remaining,
    );
    _persistDraft();
    _startRestTimer(remaining, end);
    return true;
  }

  void skipRest() {
    if (!_canEdit) return;
    if (state.session == null) return;
    _captureUndo();
    _restTimer?.cancel();
    _native.cancelRestTimerNotification();
    state = state.copyWith(
      isResting: false,
      restTimerSeconds: 0,
      session: _rebuildSession(state.session!.exercises, null),
    );
    _persistDraft();
  }

  Future<FinishWorkoutResult?> finishWorkout({
    int? actualDurationMinutes,
  }) async {
    if (_transitionInProgress || WorkoutOperationGuard.launchInProgress ||
        WorkoutOperationGuard.hasIntent(WorkoutOperationGuard.launchKey) ||
        WorkoutOperationJournal.discardId != null) return null;
    _transitionInProgress = true;
    try {
      return await _finishWorkout(actualDurationMinutes: actualDurationMinutes);
    } finally {
      _transitionInProgress = false;
    }
  }

  Future<FinishWorkoutResult?> _finishWorkout({
    int? actualDurationMinutes,
  }) async {
    if (state.session == null) return null;

    final stored = Hive.isBoxOpen(HiveBoxes.history)
        ? ref.read(workoutRepositoryProvider).getSession(state.session!.id) : null;
    final pending = WorkoutOperationJournal.pendingFinish ??
        (stored != null && EquipmentComparisonPolicy.isAdaptedComplete(stored)
            ? stored : null);
    if (pending != null && pending.id != state.session!.id) return null;
    final now = DateTime.now();
    final recordedFinish = pending?.finishedAt ?? (actualDurationMinutes == null ? now :
      UnfinishedWorkoutReminderPolicy.reviewedFinishAt(state.session!.startedAt,now,actualDurationMinutes));
    if(recordedFinish==null)return null;
    final duration=pending?.durationSeconds ?? recordedFinish.difference(state.session!.startedAt).inSeconds;

    final finalSession = pending ?? WorkoutSession(
      id: state.session!.id,
      routineId: state.session!.routineId,
      routineNameSnapshot: state.session!.routineNameSnapshot,
      gymNameSnapshot: state.session!.gymNameSnapshot,
      startedAt: state.session!.startedAt,
      finishedAt: recordedFinish,
      durationSeconds: duration,
      exercises: state.session!.exercises,
      cardioRecords: state.session!.cardioRecords,
      notes: state.session!.notes,
    );

    bool hasCompletedWorkingSets = false;
    for (final ex in finalSession.exercises) {
      if (ex.sets.any(
        (s) =>
            s.setType == WorkoutSetType.working &&
            s.hasRecordedReps,
      )) {
        hasCompletedWorkingSets = true;
        break;
      }
    }

    if (!hasCompletedWorkingSets) return EmptyWorkout();

    final restEndBeforeFinish = state.session?.currentRestEndsAt;
    // A zero-working-set attempt should not stop rest or discard the draft.
    _cancelTimers();

    final sessionIsComplete = EquipmentComparisonPolicy.isAdaptedComplete(finalSession);

    try {
      final drafts = ref.read(activeWorkoutRepositoryProvider);
      await drafts.waitForWrites();
      final persisted = drafts.getDraft();
      if (persisted == null && WorkoutOperationJournal.pendingFinish?.id == finalSession.id &&
          sessionIsComplete && stored != null &&
          EquipmentComparisonPolicy.isAdaptedComplete(stored)) {
        await drafts.flush();
        await WorkoutOperationJournal.endFinish(finalSession.id);
        _undoSession = null;
        _legacyFinalization = false;
        state = const ActiveWorkoutState();
        unawaited(_cancelUnfinishedReminder());
        ref.invalidate(nextProgramSessionProvider);
        return WorkoutFinished(await ref.read(workoutAnalysisServiceProvider).analyze(stored));
      }
      if (persisted?.id != finalSession.id) throw StateError('El borrador cambió.');
      await drafts.flush();
      await WorkoutOperationJournal.beginFinish(finalSession);
      final unlockedBefore=sessionIsComplete?ref.read(gamificationProvider).unlockedNewestFirst.map((a)=>a.id).toSet():null;
      // The same session id is reused when an incomplete workout is resumed,
      // so the final save replaces the partial snapshot instead of duplicating
      // it in history.
      await ref
          .read(workoutRepositoryProvider)
          .saveWorkoutSession(finalSession);
      ref.read(workoutHistoryProvider.notifier).refresh();

      if (sessionIsComplete) {
        // Only a fully completed session is published/rewarded and allowed to
        // advance the plan. This avoids double rewards when a partial session
        // is later resumed and completed.
        _syncSharedProgressBestEffort();
        await ref
            .read(gamificationProvider.notifier)
            .addWorkoutSession(finalSession);
      }

      final analysisResult = await ref
          .read(workoutAnalysisServiceProvider)
          .analyze(finalSession);
      // Do not remove the retry marker before the existing derived stores
      // have durably persisted their writes.
      if (Hive.isBoxOpen(HiveBoxes.gamification)) {
        await Hive.box<dynamic>(HiveBoxes.gamification).flush();
      }

      if (sessionIsComplete) {
        await ref.read(trainingProgramListProvider.notifier).reconcileActive();
        if (!await drafts.clearDraftFor(finalSession.id)) {
          throw StateError('El borrador cambió durante el guardado.');
        }
      } else {
        if (!await drafts.updateDraft(finalSession)) {
          throw StateError('El borrador cambió durante el guardado.');
        }
      }
      await drafts.flush();
      await WorkoutOperationJournal.endFinish(finalSession.id);
      _undoSession = null;
      _legacyFinalization = false;
      if (sessionIsComplete) {
        state = const ActiveWorkoutState();
        unawaited(_cancelUnfinishedReminder());
      } else {
        state = ActiveWorkoutState(
          session: finalSession,
          globalTimerSeconds: duration,
        );
        unawaited(_rescheduleUnfinishedReminder(finalSession));
      }
      ref.invalidate(nextProgramSessionProvider);

      return WorkoutFinished(unlockedBefore==null?analysisResult:analysisResult.withRecognitions(ref.read(gamificationProvider).unlockedNewestFirst.where((a)=>!unlockedBefore.contains(a.id)).toList()));
    } catch (_) {
      // Keep the draft and recover the timer on failed saving/analysis.
      final frozen = WorkoutOperationJournal.pendingFinish;
      if (frozen != null && ref.mounted) {
        state = ActiveWorkoutState(session: frozen, globalTimerSeconds: frozen.durationSeconds);
      }
      final end = restEndBeforeFinish;
      if (frozen == null &&
          state.session != null && end != null && end.isAfter(DateTime.now())) {
        final remaining =
            (end.difference(DateTime.now()).inMilliseconds + 999) ~/ 1000;
        _startRestTimer(remaining, end);
      }
      return null;
    }
  }

  void _syncSharedProgressBestEffort() {
    try {
      final notifier = ref.read(coachProgressProvider.notifier);
      final history = ref.read(workoutHistoryProvider);
      unawaited(notifier.syncOwnProgress(history, silent: true));
    } catch (_) {
      // Remote sharing is optional. A cloud/bootstrap failure must never turn
      // a successfully saved local workout into a failed completion.
    }
  }

  Future<void> resumeSavedWorkout(WorkoutSession savedSession) async {
    if (_transitionInProgress ||
        (state.session != null && state.session!.id != savedSession.id)) {
      throw StateError('Hay otro entrenamiento en curso.');
    }
    _transitionInProgress = true;
    try {
      await _resumeSavedWorkout(savedSession);
    } finally {
      _transitionInProgress = false;
    }
  }

  Future<void> _resumeSavedWorkout(WorkoutSession savedSession) async {
    WorkoutOperationGuard.requireStorageAvailable();
    WorkoutOperationGuard.requireNoPendingWorkout();
    final existing = state.session;
    final latest = Hive.isBoxOpen(HiveBoxes.history)
        ? ref.read(workoutRepositoryProvider).getSession(savedSession.id) : null;
    if (existing != null) {
      // Resume the recorded clock only if the live draft is still exactly
      // the partial snapshot. Newer edits/rest/notes must be kept as-is.
      if (latest == null || EquipmentComparisonPolicy.isAdaptedComplete(latest) ||
          !ActiveWorkoutRepository.matchesSavedSnapshot(existing, latest)) return;
      savedSession = existing;
    } else {
      if (latest == null || EquipmentComparisonPolicy.isAdaptedComplete(latest)) {
        throw StateError('El entrenamiento ya no está disponible para reanudar.');
      }
      savedSession = latest;
    }
    final now = DateTime.now();
    final resumedStartedAt = now.subtract(
      Duration(seconds: savedSession.durationSeconds),
    );
    final resumed = ActiveWorkoutRepository.withStableSeriesIds(WorkoutSession(
      id: savedSession.id,
      routineId: savedSession.routineId,
      routineNameSnapshot: savedSession.routineNameSnapshot,
      gymNameSnapshot: savedSession.gymNameSnapshot,
      startedAt: resumedStartedAt,
      finishedAt: now,
      durationSeconds: savedSession.durationSeconds,
      exercises: [
        for (final exercise in savedSession.exercises)
          exercise.instanceId.isEmpty
              ? exercise.copyWith(instanceId: const Uuid().v4())
              : exercise,
      ],
      notes: savedSession.notes,
      cardioRecords: savedSession.cardioRecords,
    ));
    final repository = ref.read(activeWorkoutRepositoryProvider);
    if (existing == null) {
      await repository.createDraft(resumed);
    } else if (!await repository.updateDraft(resumed)) {
      throw StateError('El borrador cambió durante la reanudación.');
    }
    await repository.flush();
    if (!ref.mounted) return;
    _cancelTimers();
    _undoSession = null;
    state = ActiveWorkoutState(
      session: resumed,
      globalTimerSeconds: resumed.durationSeconds,
    );
    unawaited(_rescheduleUnfinishedReminder(resumed));
  }

  Future<void> cancelWorkout() async {
    if (_transitionInProgress || WorkoutOperationGuard.launchInProgress ||
        WorkoutOperationGuard.hasIntent(WorkoutOperationGuard.launchKey)) {
      throw StateError('Hay otra operación de entrenamiento en curso.');
    }
    _transitionInProgress = true;
    try {
      await _cancelWorkout();
    } finally {
      _transitionInProgress = false;
    }
  }

  Future<void> _cancelWorkout() async {
    final discardedSessionId = state.session?.id;
    if (discardedSessionId == null) return;
    final repository = ref.read(activeWorkoutRepositoryProvider);
    await repository.waitForWrites();
    if (repository.getDraft()?.id != discardedSessionId) {
      throw StateError('El borrador cambió antes de descartarlo.');
    }
    final history = Hive.isBoxOpen(HiveBoxes.history)
        ? ref.read(workoutRepositoryProvider) : null;
    final recorded = history?.getSession(discardedSessionId);
    if (recorded != null && EquipmentComparisonPolicy.isAdaptedComplete(recorded)) {
      throw StateError('El entrenamiento ya está guardado. Finaliza la operación.');
    }
    await repository.flush();
    await WorkoutOperationJournal.beginDiscard(discardedSessionId);
    await WorkoutOperationJournal.replayDiscard(repository, history: history);
    if (history != null) ref.read(workoutHistoryProvider.notifier).refresh();
    if (Hive.isBoxOpen(HiveBoxes.trainingPrograms) &&
        Hive.isBoxOpen(HiveBoxes.metadata)) {
      ref.read(trainingProgramListProvider.notifier).refresh();
    }
    ref.invalidate(nextProgramSessionProvider);
    _cancelTimers();
    _undoSession = null;
    state = const ActiveWorkoutState();
    unawaited(_cancelUnfinishedReminder());
  }

  void _startRestTimer(int initialSeconds, DateTime endsAt) {
    _restTimer?.cancel();
    state = state.copyWith(isResting: true, restTimerSeconds: initialSeconds);
    unawaited(_native.scheduleRestTimerNotification(
      endsAt, workoutSessionId: state.session?.id,
    ));

    final sessionId = state.session?.id;
    _restTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!ref.mounted || state.session?.id != sessionId ||
          state.session?.currentRestEndsAt != endsAt) {
        timer.cancel();
        return;
      }
      if (!_canEdit) return;
      final remaining = endsAt.difference(DateTime.now()).inSeconds;
      if (remaining > 0) {
        state = state.copyWith(restTimerSeconds: remaining);
      } else {
        timer.cancel();
        if (state.session == null) return;
        _playRestCompletionFeedbackIfForeground();
        state = state.copyWith(
          isResting: false,
          restTimerSeconds: 0,
          session: _rebuildSession(state.session!.exercises, null),
        );
        _persistDraft();
      }
    });
  }

  void _playRestCompletionFeedbackIfForeground() {
    final settings = ref.read(settingsProvider);
    // Core decides *when* a rest is complete; the injected Mobile adapter
    // chooses native sound, vibration and foreground/OS notification behavior.
    _native.playRestCompletionCueIfForeground(
      soundEnabled: settings.timerSoundEnabled,
      vibrationEnabled: settings.vibrationEnabled,
    );
  }

  void _cancelTimers() {
    _restTimer?.cancel();
    _native.cancelRestTimerNotification();
    _restTimer = null;
  }

  WorkoutSession _rebuildSession(
    List<WorkoutExercise> exercises,
    DateTime? restEndsAt, {
    List<CardioRecord>? cardioRecords,
  }) {
    return WorkoutSession(
      id: state.session!.id,
      routineId: state.session!.routineId,
      routineNameSnapshot: state.session!.routineNameSnapshot,
      gymNameSnapshot: state.session!.gymNameSnapshot,
      startedAt: state.session!.startedAt,
      finishedAt: state.session!.finishedAt,
      durationSeconds: DateTime.now()
          .difference(state.session!.startedAt)
          .inSeconds,
      exercises: exercises,
      notes: state.session!.notes,
      cardioRecords: cardioRecords ?? state.session!.cardioRecords,
      currentRestEndsAt: restEndsAt,
    );
  }

  /// Persist an actual observation without changing the strength program or
  /// the current rest timer. The sheet's session and storage lease are checked
  /// before writing, and the existing draft queue remains authoritative.
  Future<bool> addCardioRecord({
    required String sessionId,
    required int storageEpoch,
    required CardioRecord record,
  }) => _mutateCardioRecord(sessionId:sessionId,storageEpoch:storageEpoch,
      recordId:record.id,replacement:record);

  Future<bool> editCardioRecord({
    required String sessionId,
    required int storageEpoch,
    required CardioRecord expected,
    required CardioRecord? replacement,
  }) => _mutateCardioRecord(sessionId:sessionId,storageEpoch:storageEpoch,
      recordId:expected.id,expected:expected,replacement:replacement);

  Future<bool> _mutateCardioRecord({
    required String sessionId,
    required int storageEpoch,
    required String recordId,
    CardioRecord? expected,
    required CardioRecord? replacement,
  }) async {
    WorkoutOperationGuard.requireStorageEpoch(storageEpoch);
    final previous=state.session;
    if(!_canEdit||previous==null||previous.id!=sessionId||
        (replacement!=null&&replacement.id!=recordId))return false;
    final existing=previous.cardioRecords.where((item)=>item.id==recordId).firstOrNull;
    String? payload(CardioRecord? item)=>CardioRecordCodec.encodeStorage(item==null?[]:[item]);
    if(payload(existing)==payload(replacement)){
      await ref.read(activeWorkoutRepositoryProvider).flush();
      return true;
    }
    if(payload(existing)!=payload(expected))return false;
    final updated=_rebuildSession(previous.exercises,previous.currentRestEndsAt,
      cardioRecords:List.unmodifiable([
        for(final item in previous.cardioRecords)
          if(item.id!=recordId)item else if(replacement!=null)replacement,
        if(existing==null&&replacement!=null)replacement,
      ]));
    _transitionInProgress = true;
    try {
      final repository = ref.read(activeWorkoutRepositoryProvider);
      await repository.waitForWrites();
      WorkoutOperationGuard.requireStorageEpoch(storageEpoch);
      if (!ref.mounted || state.session?.id != sessionId) return false;
      if (!await repository.updateDraft(updated)) return false;
      // The durable draft has accepted the observation. Publish it before
      // flushing; a retry after a flush error must not duplicate the ID.
      if (!ref.mounted) return false;
      WorkoutOperationGuard.requireStorageEpoch(storageEpoch);
      _undoSession = null;
      state = state.copyWith(session: updated, canUndo: false);
      await repository.flush();
      if (ref.mounted && state.session?.id == sessionId) {
        unawaited(_rescheduleUnfinishedReminder(updated));
      }
      return true;
    } finally {
      _transitionInProgress = false;
    }
  }

  Future<void> _rescheduleUnfinishedReminder(WorkoutSession session) async {
    try {
      if (!Hive.isBoxOpen(HiveBoxes.metadata) ||
          !ref.read(settingsProvider).unfinishedWorkoutRemindersEnabled) {
        return;
      }
      await _native.scheduleUnfinishedWorkoutReminder(
        lastActivityAt:
            ref.read(activeWorkoutRepositoryProvider).lastActivityAt ??
            session.startedAt,
        workoutName: session.routineNameSnapshot,
      );
    } catch (_) {
      // Notifications must never prevent a workout from being saved.
    }
  }

  Future<void> _cancelUnfinishedReminder() async {
    try {
      await _native.cancelUnfinishedWorkoutReminders();
    } catch (_) {
      // Draft removal remains authoritative.
    }
  }

  Future<void> _persistDraft({bool create = false}) async {
    final session = state.session;
    if (session == null) return;
    final repository = ref.read(activeWorkoutRepositoryProvider);
    if (create) {
      await repository.createDraft(session);
    } else if (!await repository.updateDraft(session)) {
      return; // A stale UI/timer write must not resurrect a previous session.
    }
    // The provider may have been disposed while Hive was writing (e.g. when
    // leaving a test, switching accounts, or rebuilding the app root).
    if (ref.mounted && state.session?.id == session.id) {
      unawaited(_rescheduleUnfinishedReminder(session));
    }
  }
}

