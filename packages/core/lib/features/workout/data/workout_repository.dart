import 'package:core/core/services/local_restore_write_gate.dart';
import 'package:core/features/cardio/domain/cardio_record.dart';
import 'package:core/features/workout/application/equipment_comparison_policy.dart';
import 'package:hive/hive.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/database/hive/models/hive_personal_record.dart';
import 'package:core/features/workout/data/personal_record_repository.dart';
import 'package:core/features/programs/data/training_program_repository.dart';
import 'package:core/features/programs/data/program_draft_journal.dart';
import 'package:core/features/workout/application/workout_history_date_policy.dart';
import 'package:core/features/workout/application/todays_workout_status.dart';
import 'package:core/features/workout/data/active_workout_repository.dart';
import 'workout_operation_guard.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/database/hive/models/hive_workout_session.dart';

class WorkoutRepository {
  final Box<HiveWorkoutSession> _box;

  WorkoutRepository(this._box);

  Future<void> saveWorkoutSession(WorkoutSession session) async {
    WorkoutOperationGuard.requireStorageAvailable();
    WorkoutTimingJournal.requireIdle();
    if (WorkoutOperationGuard.launchInProgress ||
        WorkoutOperationGuard.hasIntent(WorkoutOperationGuard.launchKey)) {
      throw StateError('Hay un inicio de entrenamiento pendiente.');
    }
    await _box.put(session.id, _toHive(session));
    await _box.flush();
  }

  /// Only change the note on the latest stored session.
  Future<bool> updateSessionNote(String id, String note) async {
    WorkoutTimingJournal.requireIdle();
    WorkoutOperationGuard.requireStorageAvailable();
    if (WorkoutOperationGuard.hasPendingWorkout || WorkoutOperationGuard.launchInProgress) {
      return false;
    }
    final stored = _box.get(id);
    if (stored == null) return false;
    await _box.put(id, HiveWorkoutSession(
      id: stored.id, routineId: stored.routineId,
      startedAt: stored.startedAt, finishedAt: stored.finishedAt,
      exercises: stored.exercises, durationSeconds: stored.durationSeconds,
      notes: note.trim(), routineNameSnapshot: stored.routineNameSnapshot,
      gymNameSnapshot: stored.gymNameSnapshot,
      currentRestEndsAt: stored.currentRestEndsAt,
      cardioRecordsJson: stored.cardioRecordsJson,
    ));
    return true;
  }

  WorkoutSession? getSession(String id){
    final stored=_box.get(id);
    return stored==null?null:_fromHive(stored);
  }

  Future<void> _writeTiming(String id,DateTime start,DateTime finish,int seconds) async {
    final stored=_box.get(id);
    if(stored==null)throw StateError('El entrenamiento ya no existe.');
    await _box.put(id,HiveWorkoutSession(id:stored.id,routineId:stored.routineId,
      startedAt:start,finishedAt:finish,durationSeconds:seconds,exercises:stored.exercises,
      notes:stored.notes,routineNameSnapshot:stored.routineNameSnapshot,
      gymNameSnapshot:stored.gymNameSnapshot,
      currentRestEndsAt:stored.currentRestEndsAt,
      cardioRecordsJson:stored.cardioRecordsJson));
    await _box.flush();
  }

  /// Strength history keeps its existing meaning. Standalone cardio is not a
  /// routine completion, personal record, or input to strength analytics.
  List<WorkoutSession> getAllSessions() {
    return _box.values.map(_fromHive).where((s) => !s.isCardioOnly).toList();
  }

  List<WorkoutSession> getCardioSessions() =>
      _box.values.map(_fromHive)
          .where((s) => s.cardioRecords.isNotEmpty).toList();

  /// Record an already finished, independent activity. A stable ID makes a
  /// retry idempotent, and no program binding or gamification is created.
  Future<void> saveStandaloneCardio(
    CardioRecord record, {
    required DateTime finishedAt,
    required int storageEpoch,
  }) => LocalRestoreWriteGate.enqueue(_box, () async {
    _requireCardioMutation(storageEpoch);
    if (finishedAt.isAfter(DateTime.now())) {
      throw ArgumentError('La actividad todavía no ha terminado.');
    }
    final id = 'cardio-${record.id}';
    final existing = getSession(id);
    if (existing != null) {
      if (!existing.isCardioOnly ||
          existing.cardioRecords.length != 1 ||
          CardioRecordCodec.encodeStorage(existing.cardioRecords) !=
              CardioRecordCodec.encodeStorage([record]) ||
          existing.finishedAt != finishedAt) {
        throw StateError('Ya existe otro registro con esa identidad.');
      }
      await _box.flush();
      return;
    }
    await _box.put(id, _toHive(WorkoutSession(
      id: id,
      routineNameSnapshot: 'Cardio',
      startedAt: finishedAt.subtract(Duration(seconds: record.recordedDurationSeconds)),
      finishedAt: finishedAt,
      durationSeconds: record.recordedDurationSeconds,
      exercises: const [],
      cardioRecords: List.unmodifiable([record]),
    )));
    await _box.flush();
  });

  void _requireCardioMutation(int storageEpoch, {String? historyId}) {
    WorkoutOperationGuard.requireStorageEpoch(storageEpoch);
    WorkoutTimingJournal.requireIdle();
    WorkoutOperationGuard.requireNoPendingWorkout();
    if (historyId != null && Hive.isBoxOpen(HiveBoxes.activeWorkout)) {
      final draft = ActiveWorkoutRepository(Hive.box(HiveBoxes.activeWorkout));
      if (draft.hasDraft && (draft.getDraft()?.id ?? historyId) == historyId) {
        throw StateError('Esta sesión todavía tiene un borrador activo.');
      }
    }
  }

  /// Update/remove one observation without replacing strength sets, notes,
  /// routine bindings or timestamps of a mixed session. Refuse stale reviews
  /// and account restores; a retry after a confirmed write is idempotent.
  Future<bool> editRecordedCardio(
    WorkoutSession expected, {
    required String recordId,
    required CardioRecord? replacement,
    DateTime? finishedAt,
    required int storageEpoch,
  }) => LocalRestoreWriteGate.enqueue(_box, () async {
    _requireCardioMutation(storageEpoch, historyId: expected.id);
    final previous = expected.cardioRecords.where((r) => r.id == recordId).firstOrNull;
    if (previous == null || (replacement != null && replacement.id != recordId)) return false;
    final records = [
      for (final r in expected.cardioRecords)
        if (r.id != recordId) r else if (replacement != null) replacement,
    ];
    final removeSession = expected.isCardioOnly && records.isEmpty;
    final live = getSession(expected.id);
    if (live == null) {
      if (removeSession) await _box.flush();
      return removeSession;
    }
    if (finishedAt != null && (!expected.isCardioOnly || records.length != 1 ||
        expected.cardioRecords.length != 1 || finishedAt.isAfter(DateTime.now()))) {
      throw ArgumentError('Fecha no válida para este registro.');
    }
    final changeTiming = expected.isCardioOnly && records.length == 1 &&
        expected.cardioRecords.length == 1;
    final finish = changeTiming ? (finishedAt ?? expected.finishedAt) : expected.finishedAt;
    final duration = changeTiming ? records.single.recordedDurationSeconds : expected.durationSeconds;
    final start = changeTiming ? finish.subtract(Duration(seconds: duration)) : expected.startedAt;
    final target = WorkoutSession(
      id: expected.id, routineId: expected.routineId,
      routineNameSnapshot: expected.routineNameSnapshot,
      gymNameSnapshot: expected.gymNameSnapshot,
      startedAt: start, finishedAt: finish, durationSeconds: duration,
      exercises: expected.exercises, notes: expected.notes,
      currentRestEndsAt: expected.currentRestEndsAt, cardioRecords: records,
    );
    if (!removeSession && ActiveWorkoutRepository.matchesSavedSnapshot(live, target)) {
      await _box.flush();
      return true;
    }
    if (!ActiveWorkoutRepository.matchesSavedSnapshot(live, expected)) return false;
    if (removeSession) {
      await _box.delete(expected.id);
    } else {
      final stored = _box.get(expected.id)!;
      await _box.put(expected.id, HiveWorkoutSession(
        id: stored.id, routineId: stored.routineId,
        startedAt: start, finishedAt: finish, exercises: stored.exercises,
        durationSeconds: duration, notes: stored.notes,
        routineNameSnapshot: stored.routineNameSnapshot,
        currentRestEndsAt: stored.currentRestEndsAt,
        gymNameSnapshot: stored.gymNameSnapshot,
        cardioRecordsJson: CardioRecordCodec.encodeStorage(records),
      ));
    }
    await _box.flush();
    return true;
  });

  Future<bool> deleteStandaloneCardio(
    WorkoutSession expected, {required int storageEpoch}
  ) async {
    if (!expected.isCardioOnly || expected.cardioRecords.length != 1) return false;
    return editRecordedCardio(expected, recordId: expected.cardioRecords.single.id,
      replacement: null, storageEpoch: storageEpoch);
  }

  /// An absent record is safe; completed or non-working historical records
  /// are never treated as disposable partial snapshots.
  bool canDiscardIncompleteWorkout(String id) {
    final stored = _box.get(id);
    return stored == null ||
        (!EquipmentComparisonPolicy.isAdaptedComplete(_fromHive(stored)) &&
         stored.exercises.expand((e) => e.sets).any((s) =>
            s.setType == 'working' || (s.setType.isEmpty && !s.warmup)));
  }

  /// Remove a previously saved *partial* snapshot when its active draft is
  /// discarded. Never delete a completed historical workout with the same id.
  Future<bool> deleteIncompleteWorkoutSession(String id) async {
    WorkoutOperationGuard.requireStorageAvailable();
    WorkoutTimingJournal.requireIdle();
    if (!_box.containsKey(id) || !canDiscardIncompleteWorkout(id)) return false;
    await _box.delete(id);
    await _box.flush();
    return true;
  }


  HiveWorkoutSession _toHive(WorkoutSession model) {
    return HiveWorkoutSession(
      id: model.id,
      routineId: model.routineId,
      routineNameSnapshot: model.routineNameSnapshot,
      gymNameSnapshot: model.gymNameSnapshot,
      startedAt: model.startedAt,
      finishedAt: model.finishedAt,
      durationSeconds: model.durationSeconds,
      notes: model.notes,
      currentRestEndsAt: model.currentRestEndsAt,
      cardioRecordsJson: CardioRecordCodec.encodeStorage(model.cardioRecords),
      exercises: model.exercises
          .map(
            (e) => HiveWorkoutExercise(
              instanceId: e.instanceId.isEmpty ? null : e.instanceId,
              exerciseId: e.exerciseId,
              plannedExerciseId:e.plannedExerciseId,
              exerciseNameSnapshot: e.exerciseNameSnapshot,
              muscleGroupSnapshot: e.muscleGroupSnapshot,
              secondaryMusclesSnapshot:e.secondaryMusclesSnapshot,
              notes: e.notes,
              unilateral: e.unilateral,
              unilateralTarget: e.unilateralTarget.name,
              preparationUnilateral: e.preparationUnilateral,
                sameWeightForBothSides:e.sameWeightForBothSides,
              preferredUnilateralStartSide:
                  e.preferredUnilateralStartSide.name,
              supersetGroupId: e.supersetGroupId,
              sets: e.sets
                  .map(
                    (s) => HiveWorkoutSet(
                      setId: s.setId.isEmpty ? null : s.setId,
                      recordingMode: s.recordingMode?.name,
                      leftOmitted: s.leftOmitted,
                      rightOmitted: s.rightOmitted,
                      weight: s.weight,
                      reps: s.reps,
                      completed: s.completed,
                      recordedOutcome: s.completed ? null : s.recordedOutcome,
                      rir: s.rir,
                      warmup: s.warmup,
                      restSeconds: s.restSeconds,
                      setType: s.setType.name,
                      leftCompleted: s.leftCompleted,
                      rightCompleted: s.rightCompleted,
                      leftWeight: s.leftWeight,
                      leftReps: s.leftReps,
                      leftRir: s.leftRir,
                      rightWeight: s.rightWeight,
                      rightReps: s.rightReps,
                      rightRir: s.rightRir,
                      sideRestSeconds: s.sideRestSeconds,
                      resistanceLabel:s.resistanceLabel,
                      leftResistanceLabel:s.leftResistanceLabel,
                      rightResistanceLabel:s.rightResistanceLabel,
                    ),
                  )
                  .toList(),
            ),
          )
          .toList(),
    );
  }

  WorkoutSession _fromHive(HiveWorkoutSession h) {
    return WorkoutSession(
      id: h.id,
      routineId: h.routineId,
      routineNameSnapshot: h.routineNameSnapshot,
      gymNameSnapshot: h.gymNameSnapshot,
      startedAt: h.startedAt,
      finishedAt: h.finishedAt,
      durationSeconds: h.durationSeconds,
      notes: h.notes,
      currentRestEndsAt: h.currentRestEndsAt,
      cardioRecords: CardioRecordCodec.decodeStorage(h.cardioRecordsJson),
      exercises: h.exercises
          .map(
            (e) => WorkoutExercise(
              instanceId: e.instanceId ?? '',
              exerciseId: e.exerciseId,
              plannedExerciseId:e.plannedExerciseId,
              exerciseNameSnapshot: e.exerciseNameSnapshot,
              muscleGroupSnapshot: e.muscleGroupSnapshot,
              secondaryMusclesSnapshot:e.secondaryMusclesSnapshot,
              notes: e.notes,
              unilateral: e.unilateral,
              unilateralTarget: UnilateralTarget.values.firstWhere(
                (target) => target.name == e.unilateralTarget,
                orElse: () => UnilateralTarget.other,
              ),
              preparationUnilateral: e.preparationUnilateral,
                sameWeightForBothSides:e.sameWeightForBothSides,
              preferredUnilateralStartSide:
                  PreferredWorkoutSide.values.firstWhere(
                (side) => side.name == e.preferredUnilateralStartSide,
                orElse: () => PreferredWorkoutSide.automatic,
              ),
              supersetGroupId: e.supersetGroupId,
              sets: e.sets
                  .map(
                    (s) => WorkoutSet(
                      setId: s.setId ?? '',
                      recordingMode: SeriesRecordingMode.parse(s.recordingMode),
                      leftOmitted: s.leftOmitted,
                      rightOmitted: s.rightOmitted,
                      weight: s.weight,
                      reps: s.reps,
                      completed: s.completed,
                      recordedOutcome: s.completed ? null : s.recordedOutcome,
                      rir: s.rir,
                      setType: WorkoutSetType.values.firstWhere(
                        (type) => type.name == s.setType,
                        orElse: () => s.warmup
                            ? WorkoutSetType.warmup
                            : WorkoutSetType.working,
                      ),
                      restSeconds: s.restSeconds,
                      leftCompleted: s.leftCompleted,
                      rightCompleted: s.rightCompleted,
                      leftWeight: s.leftWeight,
                      leftReps: s.leftReps,
                      leftRir: s.leftRir,
                      rightWeight: s.rightWeight,
                      rightReps: s.rightReps,
                      rightRir: s.rightRir,
                      sideRestSeconds: s.sideRestSeconds,
                      resistanceLabel:s.resistanceLabel,
                      leftResistanceLabel:s.leftResistanceLabel,
                      rightResistanceLabel:s.rightResistanceLabel,
                    ),
                  )
                  .toList(),
            ),
          )
          .toList(),
    );
  }
}

/// Local durable roll-forward journal. Recover before providers observe
/// an interrupted history/program correction.
class WorkoutTimingJournal {
  static const key='pending_workout_timing_v1';
  static bool _busy=false;

  static void requireIdle(){
    if(_busy||(Hive.isBoxOpen(HiveBoxes.restoreJournal)&&
      Hive.box<dynamic>(HiveBoxes.restoreJournal).containsKey(key))){
      throw StateError('Hay una corrección pendiente. Reinicia STK Haven antes de continuar.');
    }
  }

  static WorkoutRepository _history()=>WorkoutRepository(Hive.box<HiveWorkoutSession>(HiveBoxes.history));

  static Future<WorkoutSession> correct(WorkoutSession expected,DateTime start,int minutes,DateTime now) async {
    WorkoutOperationGuard.requireStorageAvailable();
    WorkoutOperationGuard.requireNoPendingWorkout();
    requireIdle();
    ProgramDraftJournal.requireIdle();
    _busy=true;
    try{
      final history=_history(), stored=history.getSession(expected.id);
      final programs=TrainingProgramRepository.fromHive();
      final journal=Hive.box<dynamic>(HiveBoxes.restoreJournal);
      if(journal.containsKey('pending_restore_v1')||ActiveWorkoutRepository(Hive.box(HiveBoxes.activeWorkout)).hasDraft){
        throw StateError('Finaliza el entrenamiento activo o la restauración.');
      }
      if(stored==null||stored.startedAt!=expected.startedAt||stored.finishedAt!=expected.finishedAt||
        stored.durationSeconds!=expected.durationSeconds||!TodaysWorkoutStatus.isComplete(stored)){
        throw StateError('El registro cambió o está incompleto.');
      }
      final finish=WorkoutHistoryDatePolicy.correctedFinish(stored,start,minutes,now,history.getAllSessions());
      if(stored.startedAt==start&&stored.finishedAt==finish&&stored.durationSeconds==minutes*60)return stored;
      for(final p in programs.getAll()){
        final linked=p.completions.any((c)=>c.workoutSessionId==stored.id&&!c.declared);
        if(!linked && ((p.isActive&&p.adaptation==null&&p.routineIds.contains(stored.routineId))||
            (p.adaptation?.bindings[stored.id]?.isNotEmpty??false))){
          throw StateError('Revisa primero la vinculación pendiente del programa.');
        }
      }
      await journal.put(key,{'id':stored.id,'oldStart':stored.startedAt.toIso8601String(),
        'oldFinish':stored.finishedAt.toIso8601String(),'oldSeconds':stored.durationSeconds,
        'start':start.toIso8601String(),'finish':finish.toIso8601String(),'seconds':minutes*60});
      await journal.flush();
      await _recover(journal,history,programs);
      return history.getSession(stored.id)!;
    }finally{_busy=false;}
  }

  static Future<void> _recover(Box<dynamic> journal,WorkoutRepository history,TrainingProgramRepository programs) async {
    final raw=journal.get(key);
    if(raw==null)return;
    if(raw is! Map)throw StateError('Registro de corrección inválido.');
    final id=raw['id'] as String, start=DateTime.parse(raw['start'] as String),
      finish=DateTime.parse(raw['finish'] as String), seconds=raw['seconds'] as int;
    final oldStart=DateTime.parse(raw['oldStart'] as String),oldFinish=DateTime.parse(raw['oldFinish'] as String);
    final stored=history.getSession(id);
    if(stored==null||!(stored.startedAt==oldStart&&stored.finishedAt==oldFinish&&stored.durationSeconds==raw['oldSeconds']||
        stored.startedAt==start&&stored.finishedAt==finish&&stored.durationSeconds==seconds)){
      throw StateError('El registro de recuperación ya no coincide.');
    }
    await history._writeTiming(id,start,finish,seconds);
    await programs.correctWorkoutCompletionTime(id,finish);
    if(Hive.isBoxOpen(HiveBoxes.personalRecords)){
      await PersonalRecordRepository(Hive.box<HivePersonalRecord>(HiveBoxes.personalRecords)).correctWorkoutDate(id,finish);
    }
    await journal.delete(key);
    await journal.flush();
  }

  static Future<void> recoverOnStartup() async {
    final journal=Hive.box<dynamic>(HiveBoxes.restoreJournal);
    if(!journal.containsKey(key))return;
    await _recover(journal,_history(),TrainingProgramRepository.fromHive());
  }
}
