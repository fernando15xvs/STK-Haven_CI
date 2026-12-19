import 'dart:convert';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:hive/hive.dart';
import 'package:core/features/programs/application/program_adaptation_policy.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/features/workout/data/active_workout_repository.dart';

class TrainingProgramRepository {
  TrainingProgramRepository(this._box, {Box? metadataBox})
      : _metadataBox = metadataBox ?? Hive.box(HiveBoxes.metadata);

  /// BackupService already serializes the metadata box. Keeping the canonical
  /// program payload here makes Programs 2.0 backward-compatible without
  /// coupling BackupService to the optimized program box.
  static const String backupMetadataKey = 'training_programs_v2';

  final Box _box;
  final Box _metadataBox;
  static final _queues = Expando<Future<void>>('program writes');

  /// Drain previously accepted writes before a destructive restore can
  /// snapshot or replace the canonical metadata shadow.
  static Future<void> waitForMetadataWrites(Box metadataBox) =>
      _queues[metadataBox] ?? Future<void>.value();

  Future<T> _enqueue<T>(Future<T> Function() operation) async {
    WorkoutOperationGuard.requireStorageAvailable();
    final previous = waitForMetadataWrites(_metadataBox);
    final current = previous.then((_) => operation());
    _queues[_metadataBox] = current.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return current;
  }

  List<TrainingProgram> getAll() {
    // The metadata shadow is authoritative because it is the representation
    // that participates in backup/restore. The dedicated box is only an
    // optimized mirror and must never override freshly restored metadata.
    final source = _shadowValues();
    final programs = <TrainingProgram>[];
    for (final value in source) {
      if (value is! Map) continue;
      try {
        programs.add(
          TrainingProgram.fromJson(Map<String, dynamic>.from(value)),
        );
      } catch (_) {
        // Ignore one corrupt program without hiding the rest.
      }
    }
    programs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return programs;
  }

  Iterable<dynamic> _shadowValues() {
    final shadow = _metadataBox.get(backupMetadataKey);
    if (shadow is List) return shadow;
    return const [];
  }

  TrainingProgram? getById(String id) {
    for (final program in getAll()) {
      if (program.id == id) return program;
    }
    return null;
  }

  TrainingProgram? getActive() {
    final active = getAll()
        .where((program) => program.isActive && !program.isTemplate)
        .toList();
    if (active.isEmpty) return null;
    active.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return active.first;
  }

  Future<void> _saveUnlocked(TrainingProgram program) async {
    await _synchronizeBoxFromShadow();
    await _box.put(program.id, program.toJson());
    await _writeShadow();
  }

  void _requireNoTentativeLaunch() {
    if (WorkoutOperationGuard.launchInProgress ||
        WorkoutOperationGuard.hasIntent(WorkoutOperationGuard.launchKey)) {
      throw StateError('Hay un inicio de entrenamiento pendiente.');
    }
  }

  Future<void> save(TrainingProgram program) => _enqueue(() {
    _requireNoTentativeLaunch();
    return _saveUnlocked(program);
  });

  /// Read and modify the authoritative shadow under the same write lease.
  Future<TrainingProgram?> update(String id, TrainingProgram Function(TrainingProgram) change, {
    Future<void> Function(TrainingProgram before, TrainingProgram after)? beforePersist,
  }) => _enqueue(() async {
    if (beforePersist == null) _requireNoTentativeLaunch();
    final existing = getById(id);
    if (existing == null) return null;
    final next = change(existing);
    if (next.id != id) throw StateError('Programa incorrecto.');
    if (!identical(next, existing)) {
      if (beforePersist != null) await beforePersist(existing, next);
      await _saveUnlocked(next);
    }
    return next;
  });

  /// Restore a tentative calendar only if nobody changed it since the
  /// reservation. Otherwise fail closed rather than overwrite newer edits.
  Future<void> rollbackWorkoutLaunch(TrainingProgram before, TrainingProgram after) =>
      _enqueue(() async {
    final current = getById(before.id);
    if (current == null) throw StateError('El programa reservado no existe.');
    final encoded = jsonEncode(current.toJson());
    if (encoded == jsonEncode(before.toJson())) return;
    if (encoded != jsonEncode(after.toJson())) {
      throw StateError('La planificación cambió durante el inicio.');
    }
    await _saveUnlocked(before);
    await _metadataBox.flush();
  });

  /// Release exactly one uncompleted reservation, including an expired slot.
  Future<void> releaseWorkoutBinding(String workoutId) => _enqueue(() async {
    _requireNoTentativeLaunch();
    await _releaseWorkoutBindingUnlocked(workoutId);
  });

  /// After the atomic draft swap, the matching launch intent authorizes
  /// cleanup of any old reservation outside the active program as well.
  Future<void> releaseReplacedWorkoutBinding(String oldId, String newId) =>
      _enqueue(() async {
        WorkoutOperationGuard.requireReplacement(oldId, newId);
        final drafts = ActiveWorkoutRepository(Hive.box(HiveBoxes.activeWorkout));
        if (drafts.getDraft()?.id != newId) {
          throw StateError('El borrador de reemplazo aún no está guardado.');
        }
        await _releaseWorkoutBindingUnlocked(oldId);
      });

  Future<void> _releaseWorkoutBindingUnlocked(String workoutId) async {
    final changed = <TrainingProgram>[];
    for (final program in getAll()) {
      final next = ProgramAdaptationPolicy.releaseWorkoutBinding(program, workoutId);
      if (!identical(next, program)) changed.add(next);
    }
    if (changed.isEmpty) return;
    await _synchronizeBoxFromShadow();
    await _box.putAll({for (final program in changed) program.id: program.toJson()});
    await _writeShadow();
  }

  /// Change existing attribution timestamps without reallocating occurrences.
  Future<void> correctWorkoutCompletionTime(String workoutId,DateTime finish) => _enqueue(() async {
    final changed=<TrainingProgram>[];
    for(final p in getAll()){
      if(!p.completions.any((c)=>c.workoutSessionId==workoutId&&!c.declared&&c.completedAt!=finish))continue;
      final credit=p.adaptation?.occurrences.where((o)=>o.workoutId==workoutId&&!o.archived).firstOrNull?.week;
      changed.add(p.copyWith(completions:[for(final c in p.completions)
        if(c.workoutSessionId==workoutId&&!c.declared)
          c.withCorrectedTime(finish,credit??TrainingProgram.localWeekStart(c.completedAt))
        else c]));
    }
    if(changed.isEmpty)return;
    await _synchronizeBoxFromShadow();
    await _box.putAll({for(final p in changed)p.id:p.toJson()});
    await _writeShadow();
    await _metadataBox.flush();
  });

  Future<void> delete(String id) => _enqueue(() async {
    _requireNoTentativeLaunch();
    await _synchronizeBoxFromShadow();
    await _box.delete(id);
    await _writeShadow();
  });

  Future<void> activate(String id, {DateTime? startedAt}) => _enqueue(() async {
    _requireNoTentativeLaunch();
    await _synchronizeBoxFromShadow();
    final all = _programsFromBox();
    TrainingProgram? target;
    for (final program in all) {
      if (program.id == id) {
        target = program;
        break;
      }
    }
    if (target == null) return;
    if (target.isTemplate) {
      throw StateError('Una plantilla no puede activarse directamente.');
    }
    for (final program in all) {
      final shouldBeActive = program.id == id;
      final updated = program.copyWith(
        isActive: shouldBeActive,
        startedAt: shouldBeActive && startedAt != null
            ? startedAt
            : program.startedAt,
      );
      await _box.put(updated.id, updated.toJson());
    }
    await _writeShadow();
  });

  /// Publish a complete active-program switch with one authoritative shadow
  /// write. The mirror may be rebuilt after a failed write; reads never see
  /// an intermediate state with the previous program deactivated.
  Future<TrainingProgram> switchActive({
    required String id,
    required String? expectedActiveId,
    TrainingProgram? newProgram,
    required TrainingProgram Function(TrainingProgram) suspend,
    required TrainingProgram Function(TrainingProgram) start,
    required void Function() guard,
  }) => _enqueue(() async {
    _requireNoTentativeLaunch();
    guard();
    final active = getActive();
    if (active?.id != expectedActiveId) {
      throw StateError('El programa activo cambió. Confirma de nuevo.');
    }
    final all = getAll();
    final existing = getById(id);
    if (newProgram != null && (existing != null || newProgram.id != id)) {
      throw StateError('El programa ya existe.');
    }
    final target = newProgram ?? existing;
    if (target == null || target.isTemplate) {
      throw StateError('Selecciona un programa válido.');
    }
    if (active?.id == id && newProgram == null) return target;
    final next = start(target).copyWith(isActive: true);
    final payload = <String, dynamic>{
      for (final program in all)
        if (program.id != id)
          program.id: (program.isActive && !program.isTemplate
              ? suspend(program).copyWith(isActive: false) : program).toJson(),
      id: next.toJson(),
    };
    // Synchronize the mirror first. Until the last put succeeds the previous
    // metadata remains authoritative (including for backup and restore).
    await _synchronizeBoxFromShadow();
    await _box.putAll(payload);
    // Recheck a draft created while the asynchronous mirror was being written.
    guard();
    await _writeShadow();
    return next;
  });

  Future<void> clear() => _enqueue(() async {
    _requireNoTentativeLaunch();
    await _box.clear();
    await _metadataBox.delete(backupMetadataKey);
  });

  /// Rebuilds the optimized mirror from the restored backup representation.
  /// Calling this after a restore is optional for correctness because reads use
  /// the shadow, but it is useful before any subsequent write.
  Future<void> hydrateFromBackupMetadata() => _enqueue(_synchronizeBoxFromShadow);

  Future<void> _synchronizeBoxFromShadow() async {
    final shadow = _shadowValues().toList(growable: false);
    await _box.clear();
    for (final raw in shadow) {
      if (raw is! Map) continue;
      try {
        final program = TrainingProgram.fromJson(
          Map<String, dynamic>.from(raw),
        );
        await _box.put(program.id, program.toJson());
      } catch (_) {
        // Ignore malformed backup entries individually.
      }
    }
  }

  List<TrainingProgram> _programsFromBox() {
    final programs = <TrainingProgram>[];
    for (final value in _box.values) {
      if (value is! Map) continue;
      try {
        programs.add(
          TrainingProgram.fromJson(Map<String, dynamic>.from(value)),
        );
      } catch (_) {}
    }
    return programs;
  }

  Future<void> _writeShadow() async {
    final payload = <Map<String, dynamic>>[];
    for (final value in _box.values) {
      if (value is Map) payload.add(Map<String, dynamic>.from(value));
    }
    await _metadataBox.put(backupMetadataKey, payload);
    await _metadataBox.flush();
  }

  static TrainingProgramRepository fromHive() {
    return TrainingProgramRepository(
      Hive.box(HiveBoxes.trainingPrograms),
      metadataBox: Hive.box(HiveBoxes.metadata),
    );
  }
}
