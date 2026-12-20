import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/core/constants/preset_exercises.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/routine.dart';

class CustomExerciseDraft {
  final String name;
  final String muscleGroup;
  final List<String> secondaryMuscles;
  final String equipment;
  final String instructions;
  final String media;

  const CustomExerciseDraft({
    required this.name,
    required this.muscleGroup,
    this.secondaryMuscles = const [],
    this.equipment = '',
    this.instructions = '',
    this.media = '',
  });
}

class CustomExerciseService {
  static final Set<String> _presetIds =
      presetExercises.map((exercise) => exercise.id).toSet();

  static bool isCustom(Exercise exercise) => !_presetIds.contains(exercise.id) && !EquipmentIdentity.isVariant(exercise.id);

  static bool isPresetId(String exerciseId) => _presetIds.contains(exerciseId);

  static String? validateDraft(
    CustomExerciseDraft draft, {
    Iterable<Exercise> existingExercises = const [],
    String? editingExerciseId,
  }) {
    final name = _normalizeText(draft.name);
    final muscle = _normalizeText(draft.muscleGroup);

    if (name.length < 2) return 'El nombre debe tener al menos 2 caracteres.';
    if (muscle.isEmpty) return 'Selecciona o escribe un grupo muscular.';

    final duplicate = existingExercises.any((exercise) {
      if (exercise.id == editingExerciseId) return false;
      return _normalizeText(exercise.name).toLowerCase() == name.toLowerCase();
    });
    if (duplicate) return 'Ya existe un ejercicio con ese nombre.';

    return null;
  }

  static Exercise create({
    required String id,
    required CustomExerciseDraft draft,
  }) {
    final cleanId = id.trim();
    if (cleanId.isEmpty) {
      throw ArgumentError.value(id, 'id', 'El id no puede estar vacío.');
    }
    if (isPresetId(cleanId)) {
      throw ArgumentError.value(id, 'id', 'El id pertenece al catálogo base.');
    }
    return Exercise(
      id: cleanId,
      name: _normalizeText(draft.name),
      muscleGroup: _normalizeText(draft.muscleGroup),
      secondaryMuscles: _normalizeList(draft.secondaryMuscles),
      equipment: _normalizeText(draft.equipment),
      instructions: draft.instructions.trim(),
      media: draft.media.trim(),
    );
  }

  static Exercise update({
    required Exercise original,
    required CustomExerciseDraft draft,
  }) {
    if (!isCustom(original)) {
      throw StateError('Los ejercicios predefinidos no se pueden sobrescribir.');
    }
    return Exercise(
      id: original.id,
      name: _normalizeText(draft.name),
      muscleGroup: _normalizeText(draft.muscleGroup),
      secondaryMuscles: _normalizeList(draft.secondaryMuscles),
      equipment: _normalizeText(draft.equipment),
      instructions: draft.instructions.trim(),
      media: draft.media.trim(),
    );
  }

  static bool isReferencedByRoutine(
    String exerciseId,
    Iterable<Routine> routines,
  ) {
    return routines.any(
      (routine) => routine.exercises.any(
        (exercise) => exercise.exerciseId == exerciseId,
      ),
    );
  }

  static String _normalizeText(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ');

  static List<String> _normalizeList(Iterable<String> values) {
    final seen = <String>{};
    final normalized = <String>[];
    for (final value in values) {
      final clean = _normalizeText(value);
      if (clean.isEmpty) continue;
      final key = clean.toLowerCase();
      if (seen.add(key)) normalized.add(clean);
    }
    return normalized;
  }
}


/// A comparable movement on one explicitly named piece of equipment.
/// The persistent catalog ID is also the history, PR and memory key. Legacy
/// IDs remain unclassified; no mechanical equivalence or load conversion.
class EquipmentIdentity {
  static const prefix='equipment_v1:';
  static const unknownPrefix='equipment_unknown_v1:';
  static bool isUnidentified(String id)=>id.startsWith(unknownPrefix);
  static const levelsPrefix='equipment_levels_v1:';
  static const settingsPrefix='equipment_settings_v1:';
  static bool isNonMass(String id)=>id.startsWith(levelsPrefix)||id.startsWith(settingsPrefix);
  static bool isVariant(String id)=>id.startsWith(prefix)||isUnidentified(id)||isNonMass(id);
  static String machineId(String id)=>isNonMass(id)
    ?prefix+id.substring((id.startsWith(levelsPrefix)?levelsPrefix:settingsPrefix).length):id;
  static Exercise nonMass(Exercise machine,{required bool levels}){
    if(!machine.id.startsWith(prefix))return machine;
    return Exercise(id:(levels?levelsPrefix:settingsPrefix)+machine.id.substring(prefix.length),
      name:'${machine.name} · ${levels?'Niveles':'Ajustes'}',muscleGroup:machine.muscleGroup,
      secondaryMuscles:machine.secondaryMuscles,equipment:machine.equipment,
      instructions:machine.instructions,media:machine.media);
  }
  static String _clean(String value)=>value.trim().replaceAll(RegExp(r'\s+'),' ');
  static String _encode(String value)=>base64Url.encode(utf8.encode(value));
  static String _decode(String value)=>utf8.decode(base64Url.decode(value));
  static String baseId(String id){
    if(!isVariant(id))return id;
    final canonical=machineId(id);
    final parts=canonical.substring((isUnidentified(canonical)?unknownPrefix:prefix).length).split(':');
    if(parts.length!=2)throw ArgumentError('Identidad de equipamiento inválida.');
    return _decode(parts.first);
  }
  static String idFor(String exerciseId,String gym,String machine){
    final location=_clean(gym).toLowerCase(), equipment=_clean(machine).toLowerCase();
    if(location.isEmpty||equipment.isEmpty||location.length>80||equipment.length>80){
      throw ArgumentError('Indica un gimnasio y una máquina (máximo 80 caracteres).');
    }
    final base=_encode(baseId(exerciseId));
    if(base.length>190)throw ArgumentError('Identificador base demasiado largo.');
    // Hive keys are bounded. Hash the normalized pair; keep the reversible base ID.
    final identity=const Uuid().v5('6ba7b811-9dad-11d1-80b4-00c04fd430c8',
      jsonEncode([location,equipment]));
    return '$prefix$base:$identity';
  }
  static Exercise create(Exercise base,String gym,String machine){
    if(isVariant(base.id))throw ArgumentError('Selecciona el ejercicio base.');
    return Exercise(id:idFor(base.id,gym,machine),
      name:'${base.name} · ${_clean(gym)} · ${_clean(machine)}',
      muscleGroup:base.muscleGroup,secondaryMuscles:List.unmodifiable(base.secondaryMuscles),
      equipment:base.equipment,instructions:base.instructions,media:base.media);
  }

  /// Existing v1 variants encode the normalized gym/machine pair as a hash.
  /// Recover only a verified match, never infer from a display name alone.
  static bool belongsToGym(Exercise variant,String gym)=>machineLabelForGym(variant,gym)!=null;

  /// The suffix already identifies the normalized location/label independently
  /// of the movement. Never use it to combine performance across movements.
  static String? physicalMachineKey(String id){
    if(!isVariant(id)||isUnidentified(id))return null;
    try{
      final canonical=machineId(id);
      if(baseId(canonical).isEmpty)return null;
      final key=canonical.split(':').last;
      return RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$').hasMatch(key)?key:null;
    }catch(_){return null;}
  }

  /// Recover only the original identity label verified against the ID.
  /// Mode-specific snapshots have an additional suffix on the display name.
  static String? machineLabelForGym(Exercise variant,String gym){
    if(physicalMachineKey(variant.id)==null)return null;
    try{
      final canonical=machineId(variant.id);
      var name=variant.name;
      if(isNonMass(variant.id)){
        final suffix=variant.id.startsWith(levelsPrefix)?' · Niveles':' · Ajustes';
        if(name.endsWith(suffix))name=name.substring(0,name.length-suffix.length);
      }
      final parts=name.split(' · ');
      for(var i=1;i<parts.length;i++){
        final label=parts.skip(i).join(' · ');
        if(label.length<=80&&idFor(baseId(canonical),gym,label)==canonical)return label;
      }
    }catch(_){}
    return null;
  }

  /// A session-local unknown machine is deliberately not comparable with any
  /// other session. It is a snapshot, not a registered equipment definition.
  static Exercise unidentified(Exercise base,String gym,String occurrenceKey){
    final encoded=_encode(baseId(base.id));
    if(encoded.length>180)throw ArgumentError('Identificador base demasiado largo.');
    final identity=const Uuid().v5('6ba7b811-9dad-11d1-80b4-00c04fd430c8',
      jsonEncode([gym,occurrenceKey]));
    return Exercise(id:'$unknownPrefix$encoded:$identity',
      name:'${base.name} · ${_clean(gym)} · Sin identificar',
      muscleGroup:base.muscleGroup,secondaryMuscles:List.unmodifiable(base.secondaryMuscles),
      equipment:base.equipment,instructions:base.instructions,media:base.media);
  }

  static List<Exercise> variantsFor(String exerciseId,Iterable<Exercise> exercises){
    final base=baseId(exerciseId);
    return exercises.where((e){
      if(!isVariant(e.id)||isUnidentified(e.id)||isNonMass(e.id))return false;
      try{return baseId(e.id)==base;}catch(_){return false;}
    }).toList()
      ..sort((a,b)=>a.name.compareTo(b.name));
  }

  static bool canChange(WorkoutExercise exercise)=>!exercise.sets.any((s)=>
    s.completed||s.leftCompleted||s.rightCompleted||s.recordedOutcome!=null);

  /// Same movement only. Preserve unilateral/phase/rest/superset structure;
  /// clear all unperformed drafts, never move recorded results to another ID.
  static WorkoutExercise changePending(WorkoutExercise current,Exercise target){
    if(baseId(current.exerciseId)!=baseId(target.id)||!canChange(current)){
      throw StateError('El movimiento cambió o ya tiene resultados registrados.');
    }
    if(current.exerciseId==target.id)return current;
    return current.copyWith(exerciseId:target.id,exerciseNameSnapshot:target.name,
      sets:[for(final s in current.sets)WorkoutSet(weight:0,reps:0,completed:false,
        setType:s.setType,restSeconds:s.restSeconds,sideRestSeconds:s.sideRestSeconds)]);
  }
}
