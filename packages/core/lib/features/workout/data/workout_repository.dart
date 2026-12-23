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
      currentRestEndsAt:stored.currentRestEndsAt));
    await _box.flush();
  }

  List<WorkoutSession> getAllSessions() {
    return _box.values.map(_fromHive).toList();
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
