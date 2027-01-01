import 'package:core/features/cardio/domain/cardio_record.dart';
import 'package:core/core/services/local_restore_write_gate.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:hive/hive.dart';
import 'package:riverpod/riverpod.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/routine.dart';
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

/// Physical inventory grouping never changes a movement's recording identity.
class GymMachineGroup {
  const GymMachineGroup({required this.id,required this.identityLabel,required this.registrations});
  final String id,identityLabel;
  final List<Exercise> registrations;
}

/// Physical cardio console, separate from strength movement registrations.
final class CardioEquipment {
  final String id, gymId, displayName;
  final CardioMachineType type;
  final bool archived;

  CardioEquipment({required this.id, required this.gymId,
    required String displayName, required this.type, this.archived=false})
      : displayName=GymProfiles.validate(displayName) {
    if (id.trim().isEmpty || gymId.isEmpty || GymProfiles.gymKey(gymId)!=gymId ||
        type==CardioMachineType.outdoor) {
      throw ArgumentError('Identidad de equipo no válida.');
    }
  }

  factory CardioEquipment.fromJson(Map raw)=>CardioEquipment(
    id:raw['id'] as String, gymId:raw['gymId'] as String,
    displayName:raw['displayName'] as String,
    type:CardioMachineType.values.byName(raw['type'] as String),
    archived:raw['archived'] as bool? ?? false);

  static List<CardioEquipment> decodeInventory(Object? raw){
    if(raw==null)return const [];
    if(raw is! List)throw const FormatException('Inventario de cardio inválido.');
    final items=<CardioEquipment>[];
    for(final entry in raw){
      if(entry is! Map)throw const FormatException('Equipo de cardio inválido.');
      final item=CardioEquipment.fromJson(entry);
      if(items.any((e)=>e.id==item.id||
          (e.gymId==item.gymId&&GymProfiles.gymKey(e.displayName)==GymProfiles.gymKey(item.displayName)))){
        throw const FormatException('Identidades de cardio duplicadas.');
      }
      items.add(item);
    }
    return List.unmodifiable(items);
  }

  Map<String,dynamic> toJson()=>{'id':id,'gymId':gymId,'displayName':displayName,
    'type':type.name,'archived':archived};

  CardioEquipment copyWith({String? displayName,bool? archived})=>CardioEquipment(
    id:id,gymId:gymId,type:type,displayName:displayName??this.displayName,
    archived:archived??this.archived);

  CardioMachineSnapshot snapshot(String gymName)=>CardioMachineSnapshot(
    type:type,gymId:gymId,machineId:id,displayName:displayName,gymNameSnapshot:gymName);
}

/// User-named places; immutable normalized identity so old machine records
/// remain associated. Removing a shortcut never removes historical records.
class GymProfiles {
  static const key='gym_profiles_v1';
  final List<String> names;
  final List<CardioEquipment> cardioEquipment;
  final String? habitual;
  final Map<String,Map<String,String>> preferredEquipment;
  final Map<String,WeightUnit> machineUnits;
  final Map<String,MachineSpec> machineSpecs;
  final Set<String> archivedMachineIds,archivedPhysicalMachineIds;
  final Map<String,String> gymDisplayNames,machineDisplayNames;
  const GymProfiles({this.names=const [],this.habitual,this.cardioEquipment=const [],
    this.preferredEquipment=const {},this.machineUnits=const {},this.machineSpecs=const {},this.archivedMachineIds=const {},
    this.gymDisplayNames=const {},this.machineDisplayNames=const {},this.archivedPhysicalMachineIds=const {}});
  static String gymKey(String name)=>normalize(name).toLowerCase();
  static bool namedMachine(String id){
    if(!EquipmentIdentity.isVariant(id)||EquipmentIdentity.isUnidentified(id))return false;
    try{return EquipmentIdentity.baseId(id).isNotEmpty;}catch(_){return false;}
  }
  bool isPhysicalArchived(String id)=>archivedPhysicalMachineIds.contains(id);
  bool isArchived(String id)=>archivedMachineIds.contains(EquipmentIdentity.machineId(id))||
    archivedPhysicalMachineIds.contains(EquipmentIdentity.physicalMachineKey(id));
  GymProfiles withMachineArchived(String id,bool archived){
    final key=EquipmentIdentity.machineId(id);
    if(!namedMachine(key))throw ArgumentError('Identifica la máquina primero.');
    final next={...archivedMachineIds};
    if(archived){next.add(key);}else{next.remove(key);}
    return GymProfiles(cardioEquipment:cardioEquipment,names:names,habitual:habitual,preferredEquipment:preferredEquipment,
      machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:Set.unmodifiable(next),gymDisplayNames:gymDisplayNames,machineDisplayNames:machineDisplayNames,archivedPhysicalMachineIds:archivedPhysicalMachineIds);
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
    return GymProfiles(cardioEquipment:cardioEquipment,names:names,habitual:habitual,preferredEquipment:preferredEquipment,machineUnits:machineUnits,
      machineSpecs:Map.unmodifiable({...machineSpecs,key:MachineSpec.fromJson(spec.toJson())}),archivedMachineIds:archivedMachineIds,gymDisplayNames:gymDisplayNames,machineDisplayNames:machineDisplayNames,archivedPhysicalMachineIds:archivedPhysicalMachineIds);
  }
  SettingsState settingsFor(String id,SettingsState settings){
    final unit=unitFor(id,settings.weightUnit);
    return unit==settings.weightUnit?settings:settings.copyWith(weightUnit:unit);
  }
  Map<String,String> confirmedPreferences(String gym,Iterable<Exercise> catalog){
    final canonical=canonicalGym(gym);
    final saved=preferredEquipment[gymKey(canonical)]??const <String,String>{};
    return {for(final e in catalog)
      if(e.id.startsWith(EquipmentIdentity.prefix)&&!isArchived(e.id)&&saved[EquipmentIdentity.baseId(e.id)]==e.id&&EquipmentIdentity.belongsToGym(e,canonical))
        EquipmentIdentity.baseId(e.id):e.id};
  }
  GymProfiles remember(String gym,Map<String,String> choices,Iterable<Exercise> catalog){
    final valid=canonicalGym(gym);
    final filtered=<String,String>{};
    final presentIds=<String>{};
    final archivedChoices=<String>{};
    for(final e in catalog){
      presentIds.add(e.id);
      if(!e.id.startsWith(EquipmentIdentity.prefix)||!EquipmentIdentity.belongsToGym(e,valid))continue;
      final base=EquipmentIdentity.baseId(e.id);
      if(choices[base]!=e.id)continue;
      if(isArchived(e.id)){
        archivedChoices.add(base);
      }else{
        filtered[base]=e.id;
      }
    }
    final next=Map<String,Map<String,String>>.from(preferredEquipment);
    // Explicit removals and known invalid cross-gym/movement selections
    // retain the established replace-and-validate contract. A missing row
    // or a verified same-scope archived choice is merely unavailable:
    // preserve the prior preference without making it selectable.
    final existing=Map<String,String>.from(next[gymKey(valid)]??const {});
    for(final choice in choices.entries){
      if(choice.value.isEmpty||
          (presentIds.contains(choice.value)&&!archivedChoices.contains(choice.key))){
        existing.remove(choice.key);
      }
    }
    existing.addAll(filtered);
    next[gymKey(valid)]=Map.unmodifiable(existing);
    return GymProfiles(cardioEquipment:cardioEquipment,names:names,habitual:habitual,preferredEquipment:Map.unmodifiable(next),machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds,gymDisplayNames:gymDisplayNames,machineDisplayNames:machineDisplayNames,archivedPhysicalMachineIds:archivedPhysicalMachineIds);
  }
  GymProfiles withMachineUnit(String id,WeightUnit? unit){
    if(!namedMachine(id))throw ArgumentError('Identifica la máquina primero.');
    final next=Map<String,WeightUnit>.from(machineUnits);
    final key=EquipmentIdentity.machineId(id);
    if(unit==null){next.remove(key);}else{next[key]=unit;}
    return GymProfiles(cardioEquipment:cardioEquipment,names:names,habitual:habitual,preferredEquipment:preferredEquipment,machineUnits:Map.unmodifiable(next),machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds,gymDisplayNames:gymDisplayNames,machineDisplayNames:machineDisplayNames,archivedPhysicalMachineIds:archivedPhysicalMachineIds);
  }
  /// Canonical location names stay unchanged in exercise IDs, snapshots,
  /// preferences and histories. A label edit is metadata only.
  String canonicalGym(String value){
    final key=gymKey(value);
    for(final name in {...names,...gymDisplayNames.keys}){
      if(gymKey(name)==key||gymKey(gymDisplayNames[name]??name)==key)return name;
    }
    return validate(value);
  }
  String displayGym(String canonical){
    try{
      final name=canonicalGym(canonical);
      return gymDisplayNames[name]??name;
    }catch(_){return canonical;}
  }
  String displayMachine(GymMachineGroup group)=>machineDisplayNames[group.id]??group.identityLabel;
  String equipmentDisplayName(Exercise exercise,String gym,Iterable<Exercise> catalog){
    final canonical=canonicalGym(gym),key=EquipmentIdentity.physicalMachineKey(exercise.id);
    final label=EquipmentIdentity.machineLabelForGym(exercise,canonical);
    if(key==null||label==null)return exercise.name;
    final base=catalog.where((e)=>e.id==EquipmentIdentity.baseId(exercise.id)).firstOrNull;
    if(base==null)return exercise.name;
    final mode=exercise.id.startsWith(EquipmentIdentity.levelsPrefix)?' · Niveles':
      exercise.id.startsWith(EquipmentIdentity.settingsPrefix)?' · Ajustes':'';
    return '${base.name} · ${displayGym(canonical)} · ${machineDisplayNames[key]??label}$mode';
  }

  GymProfiles renameGym(String canonical,String label,Iterable<Exercise> catalog){
    final current=match(canonical);
    if(current==null)throw StateError('Gimnasio no disponible.');
    final next=validate(label);
    final key=gymKey(next);
    if((key!=gymKey(current)&&cardioEquipment.any((e)=>e.gymId==key))||
        {...names,...gymDisplayNames.keys}.any((n)=>n!=current&&
        (gymKey(n)==key||gymKey(gymDisplayNames[n]??n)==key))||
        (key!=gymKey(current)&&catalog.any((e)=>EquipmentIdentity.belongsToGym(e,next)&&
            !EquipmentIdentity.belongsToGym(e,current)))){
      throw ArgumentError('El nombre ya identifica otro gimnasio.');
    }
    return GymProfiles(cardioEquipment:cardioEquipment,names:names,habitual:habitual,preferredEquipment:preferredEquipment,
      machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds,
      gymDisplayNames:Map.unmodifiable({...gymDisplayNames,current:next}),machineDisplayNames:machineDisplayNames,archivedPhysicalMachineIds:archivedPhysicalMachineIds);
  }

  List<GymMachineGroup> inventory(String gym,Iterable<Exercise> catalog){
    final canonical=canonicalGym(gym);
    final entries=<String,List<Exercise>>{},labels=<String,String>{};
    for(final e in catalog){
      if(!e.id.startsWith(EquipmentIdentity.prefix))continue;
      final label=EquipmentIdentity.machineLabelForGym(e,canonical);
      final key=EquipmentIdentity.physicalMachineKey(e.id);
      if(label==null||key==null)continue;
      entries.putIfAbsent(key,()=>[]).add(e);
      labels.putIfAbsent(key,()=>label);
    }
    final groups=[for(final e in entries.entries)GymMachineGroup(id:e.key,
      identityLabel:labels[e.key]!,registrations:List.unmodifiable(e.value..sort((a,b)=>a.name.compareTo(b.name))))];
    groups.sort((a,b)=>displayMachine(a).compareTo(displayMachine(b)));
    return List.unmodifiable(groups);
  }

  GymProfiles renameMachine(String gym,String physicalId,String label,Iterable<Exercise> catalog){
    final groups=inventory(gym,catalog);
    if(!groups.any((g)=>g.id==physicalId))throw StateError('Máquina no disponible.');
    final next=validate(label);
    if(groups.any((g)=>g.id!=physicalId&&
        (gymKey(displayMachine(g))==gymKey(next)||gymKey(g.identityLabel)==gymKey(next)))){
      throw ArgumentError('El nombre ya identifica otra máquina.');
    }
    return GymProfiles(cardioEquipment:cardioEquipment,names:names,habitual:habitual,preferredEquipment:preferredEquipment,
      machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds,
      gymDisplayNames:gymDisplayNames,machineDisplayNames:Map.unmodifiable({...machineDisplayNames,physicalId:next}),archivedPhysicalMachineIds:archivedPhysicalMachineIds);
  }

  GymProfiles withPhysicalMachineArchived(String gym,String id,bool archived,Iterable<Exercise> catalog){
    if(!inventory(gym,catalog).any((g)=>g.id==id))throw StateError('Máquina no disponible.');
    final next={...archivedPhysicalMachineIds};
    if(archived){next.add(id);}else{next.remove(id);}
    return GymProfiles(cardioEquipment:cardioEquipment,names:names,habitual:habitual,preferredEquipment:preferredEquipment,
      machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds,
      gymDisplayNames:gymDisplayNames,machineDisplayNames:machineDisplayNames,
      archivedPhysicalMachineIds:Set.unmodifiable(next));
  }

  /// Resolve a displayed label to the original identity before registering
  /// another movement. Unknown labels create a distinct machine.
  String canonicalMachine(String gym,String value,Iterable<Exercise> catalog){
    final name=validate(value);
    final matches=inventory(gym,catalog).where((group)=>
      gymKey(group.identityLabel)==gymKey(name)||gymKey(displayMachine(group))==gymKey(name)).toList();
    if(matches.length>1)throw StateError('Identificación ambigua de equipamiento.');
    return matches.isEmpty?name:matches.single.identityLabel;
  }

  /// A short explicit review is safe only when every movement occurs once,
  /// has a currently registered nonarchived confirmed choice, and has a main slot.
  GymSessionSelection? confirmedRoutineSelection(String gym,Routine routine,Iterable<Exercise> catalog){
    final canonical=canonicalGym(gym);
    if(routine.exercises.isEmpty||!routine.exercises.any((e)=>e.phase==RoutineExercisePhase.main))return null;
    final preferences=confirmedPreferences(canonical,catalog);
    final seen=<String>{},slots=<int,String>{};
    for(final entry in routine.exercises.asMap().entries){
      final base=EquipmentIdentity.baseId(entry.value.exerciseId);
      final choice=preferences[base];
      if(!seen.add(base)||choice==null)return null;
      slots[entry.key]=choice;
    }
    return GymSessionSelection(gymName:canonical,equipmentBySlot:Map.unmodifiable(slots));
  }

  static String normalize(String value)=>value.trim().replaceAll(RegExp(r'\s+'),' ');
  static String validate(String value){
    final name=normalize(value);
    if(name.isEmpty||name.length>80)throw ArgumentError('Escribe un nombre de hasta 80 caracteres.');
    return name;
  }
  String? match(String name)=>names.where((n)=>gymKey(n)==gymKey(name)||gymKey(gymDisplayNames[n]??n)==gymKey(name)).firstOrNull;
  GymProfiles add(String value,{bool habitual=false}){
    final name=canonicalGym(value);
    final known=match(name);
    final chosen=known??name;
    return GymProfiles(cardioEquipment:cardioEquipment,names:List.unmodifiable([...names,if(known==null)chosen]),
      habitual:habitual?chosen:this.habitual,preferredEquipment:preferredEquipment,machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds,gymDisplayNames:gymDisplayNames,machineDisplayNames:machineDisplayNames,archivedPhysicalMachineIds:archivedPhysicalMachineIds);
  }
  GymProfiles remove(String name)=>GymProfiles(cardioEquipment:cardioEquipment,names:List.unmodifiable(names.where((n)=>n!=name)),
    habitual:habitual==name?null:habitual,preferredEquipment:preferredEquipment,machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds,gymDisplayNames:gymDisplayNames,machineDisplayNames:machineDisplayNames,archivedPhysicalMachineIds:archivedPhysicalMachineIds);
  GymProfiles prefer(String? name){
    if(name!=null&&!names.contains(name))throw ArgumentError('Gimnasio no disponible.');
    return GymProfiles(cardioEquipment:cardioEquipment,names:names,habitual:name,preferredEquipment:preferredEquipment,machineUnits:machineUnits,machineSpecs:machineSpecs,archivedMachineIds:archivedMachineIds,gymDisplayNames:gymDisplayNames,machineDisplayNames:machineDisplayNames,archivedPhysicalMachineIds:archivedPhysicalMachineIds);
  }
  List<CardioEquipment> cardioInventory(String gym,{bool includeArchived=false}) {
    final key=gymKey(canonicalGym(gym));
    return List.unmodifiable(cardioEquipment.where((e)=>e.gymId==key &&
      (includeArchived||!e.archived)).toList()..sort((a,b)=>a.displayName.compareTo(b.displayName)));
  }

  GymProfiles withCardioEquipment(String gym,CardioEquipment equipment) {
    final canonical=match(gym);
    if(canonical==null||equipment.gymId!=gymKey(canonical)){
      throw ArgumentError('El gimnasio ya no está disponible.');
    }
    final previous=cardioEquipment.where((e)=>e.id==equipment.id).firstOrNull;
    if(previous!=null&&(previous.gymId!=equipment.gymId||previous.type!=equipment.type)){
      throw ArgumentError('No se puede cambiar la identidad de una máquina registrada.');
    }
    if(cardioEquipment.any((e)=>e.id!=equipment.id&&e.gymId==equipment.gymId&&
        gymKey(e.displayName)==gymKey(equipment.displayName))){
      throw ArgumentError('El nombre ya identifica otro equipo.');
    }
    return GymProfiles(names:names,habitual:habitual,
      preferredEquipment:preferredEquipment,machineUnits:machineUnits,machineSpecs:machineSpecs,
      archivedMachineIds:archivedMachineIds,gymDisplayNames:gymDisplayNames,
      machineDisplayNames:machineDisplayNames,archivedPhysicalMachineIds:archivedPhysicalMachineIds,
      cardioEquipment:List.unmodifiable([
        for(final e in cardioEquipment) if(e.id==equipment.id) equipment else e,
        if(previous==null) equipment,
      ]));
  }

  Map<String,dynamic> toJson()=>{if(cardioEquipment.isNotEmpty)'cardioEquipment':cardioEquipment.map((e)=>e.toJson()).toList(growable:false),'names':names,'habitual':habitual,'preferredEquipment':preferredEquipment,
    'machineUnits':{for(final e in machineUnits.entries)e.key:e.value.name},
    'machineSpecs':{for(final e in machineSpecs.entries)e.key:e.value.toJson()},
    'archivedMachineIds':archivedMachineIds.toList(growable:false),
    'gymDisplayNames':gymDisplayNames,'machineDisplayNames':machineDisplayNames,
    'archivedPhysicalMachineIds':archivedPhysicalMachineIds.toList(growable:false)};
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
    final gymLabels=<String,String>{},machineLabels=<String,String>{};
    if(raw['gymDisplayNames'] case final Map entries){
      for(final e in entries.entries){
        if(e.key is! String||e.value is! String)continue;
        try{
          final canonical=validate(e.key as String),label=validate(e.value as String);
          if(profiles.names.any((n)=>gymKey(n)==gymKey(label)&&gymKey(n)!=gymKey(canonical))||
              gymLabels.entries.any((x)=>gymKey(x.key)!=gymKey(canonical)&&
                (gymKey(x.value)==gymKey(label)||gymKey(x.key)==gymKey(label)||gymKey(x.value)==gymKey(canonical))))continue;
          final existing=profiles.names.where((n)=>gymKey(n)==gymKey(canonical)).firstOrNull;
          gymLabels[existing??canonical]=label;
        }catch(_){}
      }
    }
    if(raw['machineDisplayNames'] case final Map entries){
      for(final e in entries.entries){
        if(e.key is! String||e.value is! String||
            !RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$').hasMatch(e.key as String))continue;
        try{machineLabels[e.key as String]=validate(e.value as String);}catch(_){}
      }
    }
    final archivedPhysical=<String>{};
    if(raw['archivedPhysicalMachineIds'] case final List entries){
      for(final e in entries){
        if(e is String&&RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$').hasMatch(e))archivedPhysical.add(e);
      }
    }
    final cardio=CardioEquipment.decodeInventory(raw['cardioEquipment']);
    return GymProfiles(cardioEquipment:cardio,names:profiles.names,habitual:profiles.habitual,
      preferredEquipment:Map.unmodifiable(equipment),machineUnits:Map.unmodifiable(units),machineSpecs:Map.unmodifiable(specs),
      archivedMachineIds:Set.unmodifiable(archived),gymDisplayNames:Map.unmodifiable(gymLabels),
      machineDisplayNames:Map.unmodifiable(machineLabels),archivedPhysicalMachineIds:Set.unmodifiable(archivedPhysical));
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
  Future<void> setCardioEquipment(String gym,CardioEquipment equipment,
      {CardioEquipment? expected})=>_save((p){
    final live=p.cardioEquipment.where((e)=>e.id==equipment.id).firstOrNull;
    if(expected!=null&&(live==null||live.gymId!=expected.gymId||
        live.type!=expected.type||live.displayName!=expected.displayName||
        live.archived!=expected.archived)){
      // A confirmed retry is harmless; a stale change is not.
      if(live==null||live.gymId!=equipment.gymId||live.type!=equipment.type||
          live.displayName!=equipment.displayName||live.archived!=equipment.archived){
        throw StateError('El equipo cambió. Vuelve a abrirlo.');
      }
    }
    if(expected==null&&live!=null&&(live.gymId!=equipment.gymId||
        live.type!=equipment.type||live.displayName!=equipment.displayName||
        live.archived!=equipment.archived)){
      throw StateError('Ya existe otro equipo con esa identidad.');
    }
    return p.withCardioEquipment(gym,equipment);
  });
  Future<void> add(String name,{bool habitual=false})=>_save((p)=>p.add(name,habitual:habitual));
  Future<void> prefer(String? name)=>_save((p)=>p.prefer(name));
  Future<void> remove(String name)=>_save((p)=>p.remove(name));
  Future<void> remember(String gym,Map<String,String> choices,Iterable<Exercise> catalog)=>_save((p)=>p.remember(gym,choices,catalog));
  Future<void> setMachineUnit(String id,WeightUnit? unit)=>_save((p)=>p.withMachineUnit(id,unit));
  Future<void> setMachineSpec(String id,MachineSpec spec)=>_save((p)=>p.withMachineSpec(id,spec));
  Future<void> setMachineArchived(String id,bool archived)=>_save((p)=>p.withMachineArchived(id,archived));
  Future<void> setPhysicalMachineArchived(String gym,String id,bool archived,Iterable<Exercise> catalog)=>_save((p)=>p.withPhysicalMachineArchived(gym,id,archived,catalog));
  Future<void> renameGym(String gym,String label,Iterable<Exercise> catalog)=>_save((p)=>p.renameGym(gym,label,catalog));
  Future<void> renameMachine(String gym,String id,String label,Iterable<Exercise> catalog)=>_save((p)=>p.renameMachine(gym,id,label,catalog));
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
