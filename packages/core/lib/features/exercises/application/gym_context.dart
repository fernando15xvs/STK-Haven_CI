import 'package:core/core/services/local_restore_write_gate.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:hive/hive.dart';
import 'package:riverpod/riverpod.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';

enum ResistanceKind {
  unknown('Desconocida'), stack('Bloque de pesas'), plates('Discos y palancas'),
  cable('Poleas'), hydraulic('Hidráulica'), pneumatic('Neumática'), elastic('Elástica'), other('Otra');
  const ResistanceKind(this.label);
  final String label;
}
enum MachineMeasurement {
  mass('Masa (kg/lb)'), levels('Niveles'), settings('Ajuste sin unidad');
  const MachineMeasurement(this.label);
  final String label;
}
class MachineSpec {
  final ResistanceKind kind;
  final MachineMeasurement measurement;
  final String pattern,model,notes;
  const MachineSpec({this.kind=ResistanceKind.unknown,this.measurement=MachineMeasurement.mass,
    this.pattern='',this.model='',this.notes=''});
  Map<String,dynamic> toJson()=>{'kind':kind.name,'measurement':measurement.name,
    'pattern':pattern,'model':model,'notes':notes};
  factory MachineSpec.fromJson(Object? raw){
    if(raw is! Map)return const MachineSpec();
    String field(String key,int max){
      final v=raw[key];
      if(v is! String)return '';
      final s=v.trim();
      return s.length<=max?s:s.substring(0,max);
    }
    return MachineSpec(kind:ResistanceKind.values.where((e)=>e.name==raw['kind']).firstOrNull??ResistanceKind.unknown,
      measurement:MachineMeasurement.values.where((e)=>e.name==raw['measurement']).firstOrNull??MachineMeasurement.mass,
      pattern:field('pattern',100),model:field('model',120),notes:field('notes',500));
  }
}

/// User-named places; immutable normalized identity so old machine records
/// remain associated. Removing a shortcut never removes historical records.
class GymProfiles {
  static const key='gym_profiles_v1';
  final List<String> names;
  final String? habitual;
  final Map<String,Map<String,String>> preferredEquipment;
  final Map<String,WeightUnit> machineUnits;
  final Map<String,MachineSpec> machineSpecs;
  final Set<String> archivedMachineIds;
  const GymProfiles({this.names=const [],this.habitual,
    this.preferredEquipment=const {},this.machineUnits=const {},this.machineSpecs=const {},this.archivedMachineIds=const {}});
  static String gymKey(String name)=>normalize(name).toLowerCase();
  static bool namedMachine(String id){
    if(!EquipmentIdentity.isVariant(id)||EquipmentIdentity.isUnidentified(id))return false;
    try{return EquipmentIdentity.baseId(id).isNotEmpty;}catch(_){return false;}
  }
  bool isArchived(String id)=>archivedMachineIds.contains(EquipmentIdentity.machineId(id));
  GymProfiles withMachineArchived(String id,bool archived){
    final key=EquipmentIdentity.machineId(id);
    if(!namedMachine(key))throw ArgumentError('Identifica la máquina primero.');
    final next={...archivedMachineIds};
    if(archived){next.add(key);}else{next.remove(key);}
    return GymProfiles(names:names,habitual:habitual,preferredEquipment:preferredEquipment,
      machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:Set.unmodifiable(next));
  }
  WeightUnit unitFor(String id,WeightUnit fallback)=>machineUnits[EquipmentIdentity.machineId(id)]??fallback;
  MachineSpec specFor(String id)=>machineSpecs[EquipmentIdentity.machineId(id)]??const MachineSpec();
  Exercise recordingExercise(Exercise machine){
    if(!machine.id.startsWith(EquipmentIdentity.prefix))return machine;
    final mode=specFor(machine.id).measurement;
    return mode==MachineMeasurement.mass?machine:EquipmentIdentity.nonMass(machine,levels:mode==MachineMeasurement.levels);
  }
  GymProfiles withMachineSpec(String id,MachineSpec spec){
    final key=EquipmentIdentity.machineId(id);
    if(!namedMachine(key))throw ArgumentError('Identifica la máquina primero.');
    return GymProfiles(names:names,habitual:habitual,preferredEquipment:preferredEquipment,machineUnits:machineUnits,
      machineSpecs:Map.unmodifiable({...machineSpecs,key:MachineSpec.fromJson(spec.toJson())}),archivedMachineIds:archivedMachineIds);
  }
  SettingsState settingsFor(String id,SettingsState settings){
    final unit=unitFor(id,settings.weightUnit);
    return unit==settings.weightUnit?settings:settings.copyWith(weightUnit:unit);
  }
  Map<String,String> confirmedPreferences(String gym,Iterable<Exercise> catalog){
    final saved=preferredEquipment[gymKey(gym)]??const <String,String>{};
    return {for(final e in catalog)
      if(namedMachine(e.id)&&!isArchived(e.id)&&saved[EquipmentIdentity.baseId(e.id)]==e.id&&EquipmentIdentity.belongsToGym(e,gym))
        EquipmentIdentity.baseId(e.id):e.id};
  }
  GymProfiles remember(String gym,Map<String,String> choices,Iterable<Exercise> catalog){
    final valid=validate(gym);
    final filtered=<String,String>{};
    for(final e in catalog){
      if(namedMachine(e.id)&&!isArchived(e.id)&&EquipmentIdentity.belongsToGym(e,valid)){
        final base=EquipmentIdentity.baseId(e.id);
        if(choices[base]==e.id)filtered[base]=e.id;
      }
    }
    final next=Map<String,Map<String,String>>.from(preferredEquipment);
    // Only replace choices explicitly reviewed in the current routine.
    final existing=Map<String,String>.from(next[gymKey(valid)]??const {});
    for(final base in choices.keys){existing.remove(base);}
    existing.addAll(filtered);
    next[gymKey(valid)]=Map.unmodifiable(existing);
    return GymProfiles(names:names,habitual:habitual,preferredEquipment:Map.unmodifiable(next),machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds);
  }
  GymProfiles withMachineUnit(String id,WeightUnit? unit){
    if(!namedMachine(id))throw ArgumentError('Identifica la máquina primero.');
    final next=Map<String,WeightUnit>.from(machineUnits);
    final key=EquipmentIdentity.machineId(id);
    if(unit==null){next.remove(key);}else{next[key]=unit;}
    return GymProfiles(names:names,habitual:habitual,preferredEquipment:preferredEquipment,machineUnits:Map.unmodifiable(next),machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds);
  }
  static String normalize(String value)=>value.trim().replaceAll(RegExp(r'\s+'),' ');
  static String validate(String value){
    final name=normalize(value);
    if(name.isEmpty||name.length>80)throw ArgumentError('Escribe un nombre de hasta 80 caracteres.');
    return name;
  }
  String? match(String name)=>names.where((n)=>n.toLowerCase()==normalize(name).toLowerCase()).firstOrNull;
  GymProfiles add(String value,{bool habitual=false}){
    final name=validate(value);
    final known=match(name);
    final chosen=known??name;
    return GymProfiles(names:List.unmodifiable([...names,if(known==null)chosen]),
      habitual:habitual?chosen:this.habitual,preferredEquipment:preferredEquipment,machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds);
  }
  GymProfiles remove(String name)=>GymProfiles(names:List.unmodifiable(names.where((n)=>n!=name)),
    habitual:habitual==name?null:habitual,preferredEquipment:preferredEquipment,machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds);
  GymProfiles prefer(String? name){
    if(name!=null&&!names.contains(name))throw ArgumentError('Gimnasio no disponible.');
    return GymProfiles(names:names,habitual:name,preferredEquipment:preferredEquipment,machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds);
  }
  Map<String,dynamic> toJson()=>{'names':names,'habitual':habitual,'preferredEquipment':preferredEquipment,
    'machineUnits':{for(final e in machineUnits.entries)e.key:e.value.name},
    'machineSpecs':{for(final e in machineSpecs.entries)e.key:e.value.toJson()},
    'archivedMachineIds':archivedMachineIds.toList(growable:false)};
  factory GymProfiles.fromJson(Object? raw){
    if(raw is! Map)return const GymProfiles();
    var profiles=const GymProfiles();
    for(final n in (raw['names'] is List?raw['names'] as List:const [])){
      if(n is! String)continue;
      try{profiles=profiles.add(n);}catch(_){}
    }
    final preferred=raw['habitual'];
    profiles=preferred is String?profiles.prefer(profiles.match(preferred)):profiles;
    final equipment=<String,Map<String,String>>{};
    final rawEquipment=raw['preferredEquipment'];
    if(rawEquipment is Map){
      for(final entry in rawEquipment.entries){
        if(entry.key is! String||entry.value is! Map)continue;
        final choices=<String,String>{};
        for(final item in (entry.value as Map).entries){
          if(item.key is String&&item.value is String&&namedMachine(item.value as String)){
            try{if(EquipmentIdentity.baseId(item.value as String)==item.key)choices[item.key as String]=item.value as String;}catch(_){}
          }
        }
        equipment[gymKey(entry.key as String)]=Map.unmodifiable(choices);
      }
    }
    final units=<String,WeightUnit>{};
    final rawUnits=raw['machineUnits'];
    if(rawUnits is Map){
      for(final e in rawUnits.entries){
        if(e.key is! String||!namedMachine(e.key as String))continue;
        final unit=WeightUnit.values.where((u)=>u.name==e.value).firstOrNull;
        if(unit!=null)units[e.key as String]=unit;
      }
    }
    final specs=<String,MachineSpec>{};
    if(raw['machineSpecs'] case final Map entries){
      for(final e in entries.entries){if(e.key is String&&namedMachine(e.key as String))specs[EquipmentIdentity.machineId(e.key as String)]=MachineSpec.fromJson(e.value);}
    }
    final archived=<String>{};
    if(raw['archivedMachineIds'] case final List values){
      for(final value in values){
        if(value is String&&namedMachine(value))archived.add(EquipmentIdentity.machineId(value));
      }
    }
    return GymProfiles(names:profiles.names,habitual:profiles.habitual,
      preferredEquipment:Map.unmodifiable(equipment),machineUnits:Map.unmodifiable(units),machineSpecs:Map.unmodifiable(specs),
      archivedMachineIds:Set.unmodifiable(archived));
  }
}

final gymProfilesProvider=NotifierProvider<GymProfilesNotifier,GymProfiles>(GymProfilesNotifier.new);

class GymProfilesNotifier extends Notifier<GymProfiles>{
  @override
  GymProfiles build(){
    if(!Hive.isBoxOpen(HiveBoxes.metadata))return const GymProfiles();
    final box=Hive.box<dynamic>(HiveBoxes.metadata);
    final sub=box.watch(key:GymProfiles.key).listen((_){
      if (!ref.mounted) return;
      try { WorkoutOperationGuard.requireStorageAvailable(); }
      on StateError { return; }
      state=GymProfiles.fromJson(box.get(GymProfiles.key));
    });
    ref.onDispose(sub.cancel);
    return GymProfiles.fromJson(box.get(GymProfiles.key));
  }
  Future<void> _save(GymProfiles Function(GymProfiles) update)async{
    final epoch=WorkoutOperationGuard.captureStorageEpoch();
    final box=Hive.box<dynamic>(HiveBoxes.metadata);
    await LocalRestoreWriteGate.enqueue(box, () async {
      final next=update(GymProfiles.fromJson(box.get(GymProfiles.key)));
      await box.put(GymProfiles.key,next.toJson());
      await box.flush();
    });
    if (!ref.mounted) return;
    try { WorkoutOperationGuard.requireStorageEpoch(epoch); }
    on StateError { return; }
    state=GymProfiles.fromJson(box.get(GymProfiles.key));
  }
  Future<void> add(String name,{bool habitual=false})=>_save((p)=>p.add(name,habitual:habitual));
  Future<void> prefer(String? name)=>_save((p)=>p.prefer(name));
  Future<void> remove(String name)=>_save((p)=>p.remove(name));
  Future<void> remember(String gym,Map<String,String> choices,Iterable<Exercise> catalog)=>_save((p)=>p.remember(gym,choices,catalog));
  Future<void> setMachineUnit(String id,WeightUnit? unit)=>_save((p)=>p.withMachineUnit(id,unit));
  Future<void> setMachineSpec(String id,MachineSpec spec)=>_save((p)=>p.withMachineSpec(id,spec));
  Future<void> setMachineArchived(String id,bool archived)=>_save((p)=>p.withMachineArchived(id,archived));
}

/// Session-only selection. Missing/ambiguous choices are isolated; the
/// template and default gym are not rewritten by a visit.
class GymSessionSelection{
  final String gymName;
  final Map<String,String> equipmentByBaseId;
  final Map<int,String> equipmentBySlot;
  final Map<int,String> replacementBySlot;
  final Set<int> omittedSlots;
  const GymSessionSelection({required this.gymName,this.equipmentByBaseId=const {},
    this.equipmentBySlot=const {},this.replacementBySlot=const {},this.omittedSlots=const {}});
  Exercise movementFor(Exercise original,Iterable<Exercise> catalog,int slot){
    final id=replacementBySlot[slot];
    if(id==null)return original;
    final chosen=catalog.where((e)=>e.id==id&&!EquipmentIdentity.isVariant(e.id)).firstOrNull;
    if(chosen==null)throw StateError('El ejercicio alternativo ya no está disponible.');
    return chosen;
  }
  Exercise resolve(Exercise original,Iterable<Exercise> catalog,String occurrenceKey,{int? slot}){
    final name=GymProfiles.validate(gymName);
    final id=EquipmentIdentity.baseId(original.id);
    final selected=slot!=null&&equipmentBySlot.containsKey(slot)?equipmentBySlot[slot]:equipmentByBaseId[id];
    if(selected!=null&&selected.isNotEmpty){
      final match=catalog.where((e)=>e.id==selected&&EquipmentIdentity.baseId(e.id)==id&&
        EquipmentIdentity.belongsToGym(e,name)).firstOrNull;
      if(match==null)throw StateError('El equipamiento seleccionado cambió.');
      return match;
    }
    final base=catalog.where((e)=>e.id==id).firstOrNull??
      Exercise(id:id,name:original.name,muscleGroup:original.muscleGroup,
        secondaryMuscles:original.secondaryMuscles,equipment:original.equipment,
        instructions:original.instructions,media:original.media);
    return EquipmentIdentity.unidentified(base,name,occurrenceKey);
  }
}
