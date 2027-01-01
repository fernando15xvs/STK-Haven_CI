import 'package:core/features/cardio/domain/cardio_record.dart';
import 'dart:convert';
import 'package:hive/hive.dart';
import 'workout_operation_guard.dart';
import 'package:uuid/uuid.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/domain/models/settings_state.dart';

/// Persiste el borrador del entrenamiento activo mientras está en progreso.
/// Usa startedAt para recalcular la duración sin escribir cada segundo.
///
/// Todas las escrituras se serializan para preservar el orden. Así, un
/// saveDraft iniciado antes de clearDraft nunca puede terminar después y
/// recrear accidentalmente un entrenamiento que ya fue finalizado/cancelado.
class ActiveWorkoutRepository {
  final Box _box;

  ActiveWorkoutRepository(this._box);

  static const String _key = 'draft';
  // Several providers/recovery services may construct a repository for the
  // same Hive box. Ordering belongs to the box, not to one wrapper instance.
  static final _queues = Expando<Future<void>>('active workout writes');

  String? get _storedId {
    final raw = _box.get(_key);
    if (raw is! Map) return null;
    final id = raw['id'];
    return id is String ? id : null;
  }

  Future<void> _writeDraft(WorkoutSession session, bool preserveLastActivity) {
    final activity = preserveLastActivity
        ? (lastActivityAt ?? session.startedAt)
        : DateTime.now();
    final payload = encodeSnapshot(session)
      ..['lastActivityAt'] = activity.toIso8601String();
    return _box.put(_key, payload);
  }

  /// Unconditional snapshot import/legacy compatibility. Live workout
  /// transitions must use the identity-checked methods below.
  Future<void> saveDraft(WorkoutSession session, {bool preserveLastActivity = false}) =>
      _enqueue(() => _writeDraft(session, preserveLastActivity));

  /// Never overwrite an existing (including unreadable) draft on launch.
  Future<void> createDraft(WorkoutSession session) => _enqueue(() async {
    WorkoutOperationGuard.requireStorageAvailable();
    WorkoutOperationGuard.requireDraftCreation(session.id);
    if (_box.containsKey(_key)) {
      throw StateError('Ya existe un entrenamiento en curso.');
    }
    await _writeDraft(session, false);
  });

  /// The single-key commit point for a confirmed replacement. Never delete
  /// the previous draft first. Compare the reviewed record inside the queue
  /// so an old dialog cannot discard more recent edits.
  Future<void> replaceDraft(WorkoutSession expected, WorkoutSession replacement) =>
      _enqueue(() async {
        WorkoutOperationGuard.requireReplacement(expected.id, replacement.id);
        final current = getDraft();
        if (current == null || current.id != expected.id ||
            !matchesSavedSnapshot(current, expected)) {
          throw StateError('El entrenamiento cambió. Confirma de nuevo.');
        }
        await _writeDraft(replacement, false);
      });

  /// A delayed save from an old session must not recreate a discarded draft
  /// or overwrite a newer session. Check identity inside the write queue.
  Future<bool> updateDraft(WorkoutSession session, {bool preserveLastActivity = false}) =>
      _enqueue(() async {
        if (_storedId != session.id) return false;
        await _writeDraft(session, preserveLastActivity);
        return true;
      });

  Future<bool> clearDraftFor(String sessionId) => _enqueue(() async {
    if (_storedId != sessionId) return false;
    await _box.delete(_key);
    return true;
  });

  Future<void> flush() => _box.flush();

  Future<void> waitForWrites() => _queues[_box] ?? Future<void>.value();

  /// An older active draft has no lastActivityAt: use its start date.
  DateTime? get lastActivityAt {
    final raw = _box.get(_key);
    if (raw is! Map) return null;
    final stored = raw['lastActivityAt'];
    if (stored is String) return DateTime.tryParse(stored);
    final started = raw['startedAt'];
    return started is String ? DateTime.tryParse(started) : null;
  }

  Future<void> clearDraft() {
    return _enqueue(() => _box.delete(_key));
  }

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final current = waitForWrites().then((_) => operation());
    _queues[_box] = current.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    return current;
  }

  WorkoutSession? getDraft() {
    final raw = _box.get(_key);
    if (raw == null) return null;
    return decodeSnapshot(raw as Map);
  }

  bool get hasDraft => _box.containsKey(_key);

  static Map<String, dynamic> encodeSnapshot(WorkoutSession session) => {
        'id': session.id,
        'routineId': session.routineId,
        'routineNameSnapshot': session.routineNameSnapshot,
        if(session.gymNameSnapshot!=null)'gymNameSnapshot':session.gymNameSnapshot,
        'startedAt': session.startedAt.toIso8601String(),
        'finishedAt': session.finishedAt.toIso8601String(),
        'durationSeconds': session.durationSeconds,
        'notes': session.notes,
        'currentRestEndsAt': session.currentRestEndsAt?.toIso8601String(),
        if (session.cardioRecords.isNotEmpty)
          'cardioRecords': CardioRecordCodec.encode(session.cardioRecords),
        'exercises': session.exercises
            .map(
              (exercise) => {
                'instanceId': exercise.instanceId,
                'exerciseId': exercise.exerciseId,
                if(exercise.plannedExerciseId!=null)'plannedExerciseId':exercise.plannedExerciseId,
                'exerciseNameSnapshot': exercise.exerciseNameSnapshot,
                'muscleGroupSnapshot': exercise.muscleGroupSnapshot,
                'secondaryMusclesSnapshot':exercise.secondaryMusclesSnapshot,
                'notes': exercise.notes,
                'unilateral': exercise.unilateral,
                'unilateralTarget': exercise.unilateralTarget.name,
                'preparationUnilateral': exercise.preparationUnilateral,
                'sameWeightForBothSides':exercise.sameWeightForBothSides,
                'preferredUnilateralStartSide':
                    exercise.preferredUnilateralStartSide.name,
                'supersetGroupId': exercise.supersetGroupId,
                'sets': exercise.sets
                    .map(
                      (set) => {
                        if (set.setId.isNotEmpty) 'setId': set.setId,
                        if (set.recordingMode != null) 'recordingMode': set.recordingMode!.name,
                        if (set.leftOmitted) 'leftOmitted': true,
                        if (set.rightOmitted) 'rightOmitted': true,
                        'weight': set.weight,
                        'reps': set.reps,
                        'completed': set.completed,
                        'recordedOutcome': set.completed ? null : set.recordedOutcome,
                        'rir': set.rir,
                        'warmup': set.warmup,
                        'setType': set.setType.name,
                        'restSeconds': set.restSeconds,
                        'leftCompleted': set.leftCompleted,
                        'rightCompleted': set.rightCompleted,
                        'leftWeight': set.leftWeight,
                        'leftReps': set.leftReps,
                        'leftRir': set.leftRir,
                        'rightWeight': set.rightWeight,
                        'rightReps': set.rightReps,
                        'rightRir': set.rightRir,
                        'sideRestSeconds': set.sideRestSeconds,
                        if(set.resistanceLabel!=null)'resistanceLabel':set.resistanceLabel,
                        if(set.leftResistanceLabel!=null)'leftResistanceLabel':set.leftResistanceLabel,
                        if(set.rightResistanceLabel!=null)'rightResistanceLabel':set.rightResistanceLabel,
                      },
                    )
                    .toList(),
              },
            )
            .toList(),
      };

  /// Stable compatibility projection for editable legacy drafts. The same
  /// session and slot always receive the same ID, even if storage is reread
  /// before the first edit. Valid existing IDs and all recorded values survive.
  /// This is pure: it never writes or migrates a frozen historical snapshot.
  static WorkoutSession withStableSeriesIds(WorkoutSession session) {
    final reserved = <String>{
      for (final exercise in session.exercises)
        for (final set in exercise.sets)
          if (set.setId.isNotEmpty) set.setId,
    };
    final seen = <String>{};
    var changed = false;
    final exercises = <WorkoutExercise>[];
    for (final (exerciseIndex, exercise) in session.exercises.indexed) {
      var exerciseChanged = false;
      final sets = <WorkoutSet>[];
      for (final (setIndex, set) in exercise.sets.indexed) {
        if (set.setId.isNotEmpty && seen.add(set.setId)) {
          sets.add(set);
          continue;
        }
        // Use a namespaced deterministic ID, disambiguating even a malformed
        // duplicate or an existing collision with the generated identity.
        var salt = 0;
        late String id;
        do {
          id = const Uuid().v5('6ba7b811-9dad-11d1-80b4-00c04fd430c8',
            jsonEncode(['stk-haven/legacy-series/v1', session.id,
              exerciseIndex, setIndex, salt++]));
        } while (reserved.contains(id) || seen.contains(id));
        seen.add(id);
        sets.add(set.copyWith(setId: id));
        exerciseChanged = true;
        changed = true;
      }
      exercises.add(exerciseChanged ? exercise.copyWith(sets: sets) : exercise);
    }
    if (!changed) return session;
    return WorkoutSession(
      id: session.id, routineId: session.routineId,
      routineNameSnapshot: session.routineNameSnapshot,
      gymNameSnapshot: session.gymNameSnapshot,
      startedAt: session.startedAt, finishedAt: session.finishedAt,
      exercises: exercises, durationSeconds: session.durationSeconds,
      notes: session.notes, currentRestEndsAt: session.currentRestEndsAt,
      cardioRecords: session.cardioRecords,
    );
  }

  /// Legacy history did not serialize the local exercise occurrence identity.
  /// Compare recorded values, including new series IDs, notes and timing,
  /// without rebuilding the current draft from history.
  static bool matchesSavedSnapshot(WorkoutSession draft, WorkoutSession saved) {
    Map<String, dynamic> comparable(WorkoutSession session) {
      // Only normalize missing/duplicate legacy IDs; compare actual series IDs,
      // modes, omissions, results, ordering and time without wildcard matches.
      final payload = encodeSnapshot(withStableSeriesIds(session));
      for (final exercise in payload['exercises'] as List) {
        (exercise as Map).remove('instanceId');
      }
      return payload;
    }
    return jsonEncode(comparable(draft)) == jsonEncode(comparable(saved));
  }

  static WorkoutSession decodeSnapshot(Map raw) {
    final exercises = (raw['exercises'] as List).map((exercise) {
      final sets = (exercise['sets'] as List)
          .map((set) {
            final legacyWarmup = set['warmup'] as bool? ?? false;
            return WorkoutSet(
              setId: set['setId'] as String? ?? '',
              recordingMode: SeriesRecordingMode.parse(set['recordingMode']),
              leftOmitted: set['leftOmitted'] as bool? ?? false,
              rightOmitted: set['rightOmitted'] as bool? ?? false,
              weight: (set['weight'] as num).toDouble(),
              reps: set['reps'] as int,
              completed: set['completed'] as bool,
              recordedOutcome: set['completed'] == true
                  ? null : set['recordedOutcome'] as String?,
              rir: set['rir'] as int?,
              setType: WorkoutSetType.values.firstWhere(
                (type) => type.name == set['setType'],
                orElse: () => legacyWarmup
                    ? WorkoutSetType.warmup
                    : WorkoutSetType.working,
              ),
              restSeconds: set['restSeconds'] as int? ?? 0,
              leftCompleted: set['leftCompleted'] as bool? ?? false,
              rightCompleted: set['rightCompleted'] as bool? ?? false,
              leftWeight: (set['leftWeight'] as num?)?.toDouble(),
              leftReps: set['leftReps'] as int?,
              leftRir: set['leftRir'] as int?,
              rightWeight: (set['rightWeight'] as num?)?.toDouble(),
              rightReps: set['rightReps'] as int?,
              rightRir: set['rightRir'] as int?,
              sideRestSeconds: set['sideRestSeconds'] as int? ?? 60,
              resistanceLabel:set['resistanceLabel'] as String?,
              leftResistanceLabel:set['leftResistanceLabel'] as String?,
              rightResistanceLabel:set['rightResistanceLabel'] as String?,
            );
          })
          .toList();

      return WorkoutExercise(
        instanceId: (exercise['instanceId'] as String?)?.isNotEmpty == true
            ? exercise['instanceId'] as String
            : const Uuid().v4(),
        exerciseId: exercise['exerciseId'] as String,
        plannedExerciseId:exercise['plannedExerciseId'] as String?,
        exerciseNameSnapshot:
            exercise['exerciseNameSnapshot'] as String? ?? '',
        muscleGroupSnapshot:
            exercise['muscleGroupSnapshot'] as String? ?? '',
        secondaryMusclesSnapshot:(exercise['secondaryMusclesSnapshot'] as List?)?.whereType<String>().toList(),
        notes: exercise['notes'] as String? ?? '',
        unilateral: exercise['unilateral'] as bool? ?? false,
        unilateralTarget: UnilateralTarget.values.firstWhere(
          (target) => target.name == exercise['unilateralTarget'],
          orElse: () => UnilateralTarget.other,
        ),
        preparationUnilateral:
            exercise['preparationUnilateral'] as bool? ?? true,
        sameWeightForBothSides:exercise['sameWeightForBothSides'] as bool?,
        preferredUnilateralStartSide:
            PreferredWorkoutSide.values.firstWhere(
          (side) => side.name == exercise['preferredUnilateralStartSide'],
          orElse: () => PreferredWorkoutSide.automatic,
        ),
        supersetGroupId: exercise['supersetGroupId'] as String?,
        sets: sets,
      );
    }).toList();

    return WorkoutSession(
      id: raw['id'] as String,
      routineId: raw['routineId'] as String?,
      routineNameSnapshot: raw['routineNameSnapshot'] as String? ?? '',
      gymNameSnapshot:raw['gymNameSnapshot'] as String?,
      startedAt: DateTime.parse(raw['startedAt'] as String),
      finishedAt: DateTime.tryParse(raw['finishedAt'] as String? ?? '') ??
          DateTime.now(),
      exercises: exercises,
      durationSeconds: raw['durationSeconds'] as int? ?? 0,
      notes: raw['notes'] as String? ?? '',
      cardioRecords: CardioRecordCodec.decode(raw['cardioRecords']),
      currentRestEndsAt: raw['currentRestEndsAt'] != null
          ? DateTime.parse(raw['currentRestEndsAt'] as String)
          : null,
    );
  }
}
