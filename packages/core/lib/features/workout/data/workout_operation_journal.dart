import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/programs/data/training_program_repository.dart';
import 'package:core/features/recovery/application/recovery_session_snapshot.dart';
import 'package:core/features/workout/application/equipment_comparison_policy.dart';
import 'package:core/database/hive/models/hive_workout_session.dart';
import 'package:core/database/hive/models/hive_personal_record.dart';
import 'package:core/features/workout/data/personal_record_repository.dart';
import 'package:core/features/programs/data/program_draft_journal.dart';
import 'package:hive/hive.dart';

import 'active_workout_repository.dart';
import 'workout_operation_guard.dart';
import 'workout_repository.dart';

/// Device-only write-ahead intent. A confirmed discard is replayed by ID;
/// a finalization freezes its exact record until all existing side effects
/// have committed. Neither intent can overwrite an unrelated draft.
class WorkoutOperationJournal {
  static Box<dynamic>? get _openBox => Hive.isBoxOpen(HiveBoxes.restoreJournal)
      ? Hive.box<dynamic>(HiveBoxes.restoreJournal) : null;

  static Map? get _launchRecord {
    final raw = _openBox?.get(WorkoutOperationGuard.launchKey);
    if (raw == null) return null;
    if (raw is! Map || raw['id'] is! String ||
        (raw['id'] as String).isEmpty) {
      throw StateError('Registro de inicio inválido.');
    }
    return raw;
  }

  static String? get launchId => _launchRecord?['id'] as String?;

  static Future<void> beginLaunch(String id) async {
    WorkoutOperationGuard.requireStorageAvailable();
    WorkoutOperationGuard.requireNoPendingWorkout();
    WorkoutTimingJournal.requireIdle();
    ProgramDraftJournal.requireIdle();
    WorkoutOperationGuard.launchInProgress = true;
    try {
      if (Hive.isBoxOpen(HiveBoxes.activeWorkout)) {
        final drafts = ActiveWorkoutRepository(Hive.box(HiveBoxes.activeWorkout));
        await drafts.waitForWrites();
        if (drafts.hasDraft) throw StateError('Ya hay un entrenamiento en curso.');
      }
      final box = await Hive.openBox<dynamic>(HiveBoxes.restoreJournal);
      await box.put(WorkoutOperationGuard.launchKey, {'id': id});
      await box.flush();
    } catch (_) {
      WorkoutOperationGuard.launchInProgress = false;
      rethrow;
    }
  }

  static Future<void> recordLaunchReservation(String id,
      TrainingProgram before, TrainingProgram after) async {
    if (launchId != id) throw StateError('El inicio reservado cambió.');
    final box = _openBox!;
    await box.put(WorkoutOperationGuard.launchKey, {
      'id': id, 'before': before.toJson(), 'after': after.toJson(),
    });
    await box.flush();
  }

  /// Commit when the exact new draft exists. Otherwise revert only our
  /// tentative reservation and remove its device-local start context.
  static Future<void> recoverLaunch(ActiveWorkoutRepository drafts) async {
    try {
      final record = _launchRecord;
      if (record == null) return;
      final id = record['id'] as String;
      await drafts.waitForWrites();
      if (drafts.getDraft()?.id != id) {
        final before = record['before'];
        final after = record['after'];
        if (before != null || after != null) {
          if (before is! Map || after is! Map) {
            throw StateError('Reserva de inicio inválida.');
          }
          await TrainingProgramRepository.fromHive().rollbackWorkoutLaunch(
            TrainingProgram.fromJson(Map<String, dynamic>.from(before)),
            TrainingProgram.fromJson(Map<String, dynamic>.from(after)),
          );
        }
        await RecoverySessionSnapshot.discard(id);
      }
      await drafts.flush();
      if (Hive.isBoxOpen(HiveBoxes.metadata)) {
        await Hive.box<dynamic>(HiveBoxes.metadata).flush();
      }
      final box = _openBox!;
      await box.delete(WorkoutOperationGuard.launchKey);
      await box.flush();
    } finally {
      WorkoutOperationGuard.launchInProgress = false;
    }
  }

  static String? get discardId {
    final raw = _openBox?.get(WorkoutOperationGuard.discardKey);
    if (raw == null) return null;
    if (raw is! String || raw.isEmpty) {
      throw StateError('Registro de descarte inválido.');
    }
    return raw;
  }

  static WorkoutSession? get pendingFinish {
    final raw = _openBox?.get(WorkoutOperationGuard.finishKey);
    if (raw == null) return null;
    if (raw is! Map) throw StateError('Registro de guardado inválido.');
    return ActiveWorkoutRepository.decodeSnapshot(raw);
  }

  static Future<void> beginDiscard(String id) async {
    WorkoutOperationGuard.requireStorageAvailable();
    WorkoutTimingJournal.requireIdle();
    if (WorkoutOperationGuard.hasIntent(WorkoutOperationGuard.launchKey)) {
      throw StateError('Termina el inicio pendiente.');
    }
    if (pendingFinish != null) throw StateError('Termina el guardado pendiente.');
    final box = await Hive.openBox<dynamic>(HiveBoxes.restoreJournal);
    if (discardId != null && discardId != id) {
      throw StateError('Hay otro descarte pendiente.');
    }
    await box.put(WorkoutOperationGuard.discardKey, id);
    await box.flush();
  }

  static Future<void> beginFinish(WorkoutSession session) async {
    WorkoutOperationGuard.requireStorageAvailable();
    WorkoutTimingJournal.requireIdle();
    if (WorkoutOperationGuard.hasIntent(WorkoutOperationGuard.launchKey)) {
      throw StateError('Termina el inicio pendiente.');
    }
    if (discardId != null) throw StateError('Termina el descarte pendiente.');
    final box = await Hive.openBox<dynamic>(HiveBoxes.restoreJournal);
    final previous = pendingFinish;
    if (previous != null) {
      if (previous.id != session.id) throw StateError('Hay otro guardado pendiente.');
      return;
    }
    await box.put(WorkoutOperationGuard.finishKey,
        ActiveWorkoutRepository.encodeSnapshot(session));
    await box.flush();
  }

  static Future<void> endFinish(String id) async {
    if (pendingFinish?.id != id) throw StateError('El guardado cambió.');
    final box = _openBox!;
    await box.delete(WorkoutOperationGuard.finishKey);
    await box.flush();
  }

  static Future<void> replayDiscard(
    ActiveWorkoutRepository drafts, {
    WorkoutRepository? history,
  }) async {
    final id = discardId;
    if (id == null) return;
    await drafts.waitForWrites();
    final current = drafts.getDraft();
    if (current != null && current.id != id) {
      throw StateError('El borrador no coincide con el descarte pendiente.');
    }
    final stored = history?.getSession(id);
    if (stored != null && EquipmentComparisonPolicy.isAdaptedComplete(stored)) {
      throw StateError('El entrenamiento ya está completado en el historial.');
    }
    if (history != null) {
      await history.deleteIncompleteWorkoutSession(id);
      if (history.getSession(id) != null) {
        throw StateError('No se pudo identificar un registro incompleto para descartar.');
      }
      await Hive.box<HiveWorkoutSession>(HiveBoxes.history).flush();
    }
    if (Hive.isBoxOpen(HiveBoxes.personalRecords)) {
      await PersonalRecordRepository(Hive.box<HivePersonalRecord>(HiveBoxes.personalRecords))
          .removeForWorkout(id);
    }
    if (Hive.isBoxOpen(HiveBoxes.trainingPrograms) &&
        Hive.isBoxOpen(HiveBoxes.metadata)) {
      await TrainingProgramRepository.fromHive().releaseWorkoutBinding(id);
    }
    await RecoverySessionSnapshot.discard(id);
    if (Hive.isBoxOpen(HiveBoxes.metadata)) {
      await Hive.box<dynamic>(HiveBoxes.metadata).flush();
    }
    if (current != null && !await drafts.clearDraftFor(id)) {
      throw StateError('El borrador cambió durante el descarte.');
    }
    await drafts.flush();
    final box = _openBox!;
    await box.delete(WorkoutOperationGuard.discardKey);
    await box.flush();
  }

  static Future<void> recoverOnStartup() async {
    final drafts = ActiveWorkoutRepository(Hive.box(HiveBoxes.activeWorkout));
    final history = WorkoutRepository(Hive.box<HiveWorkoutSession>(HiveBoxes.history));
    await recoverLaunch(drafts);
    await replayDiscard(drafts, history: history);
    final finished = pendingFinish;
    if (finished == null) return;
    final current = drafts.getDraft();
    if (current != null && current.id != finished.id) {
      throw StateError('El guardado pendiente no coincide con el borrador.');
    }
    if (current == null) {
      // Draft removal is the final step after history and all side effects.
      // A crash before deleting the marker does not recreate that session.
      final saved = history.getSession(finished.id);
      if (saved == null || !EquipmentComparisonPolicy.isAdaptedComplete(saved) ||
          !EquipmentComparisonPolicy.isAdaptedComplete(finished)) {
        throw StateError('No se encontró el registro del guardado pendiente.');
      }
      await endFinish(finished.id);
    }
    // Otherwise the frozen final record remains available for explicit retry.
  }
}
