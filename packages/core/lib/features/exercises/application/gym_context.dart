import 'package:hive/hive.dart';
import 'package:riverpod/riverpod.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';

/// User-named places; immutable normalized identity so old machine records
/// remain associated. Removing a shortcut never removes historical records.
class GymProfiles {
  static const key='gym_profiles_v1';
  final List<String> names;
  final String? habitual;
  final Map<String,Map<String,String>> preferredEquipment;
  final Map<String,WeightUnit> machineUnits;
  const GymProfiles({this.names=const [],this.habitual,
    this.preferredEquipment=const {},this.machineUnits=const {}});
  static String gymKey(String name)=>normalize(name).toLowerCase();
  static bool namedMachine(String id){
    if(!EquipmentIdentity.isVariant(id)||EquipmentIdentity.isUnidentified(id))return false;
    try{return EquipmentIdentity.baseId(id).isNotEmpty;}catch(_){return false;}
  }
  WeightUnit unitFor(String id,WeightUnit fallback)=>machineUnits[id]??fallback;
  SettingsState settingsFor(String id,SettingsState settings){
    final unit=unitFor(id,settings.weightUnit);
    return unit==settings.weightUnit?settings:settings.copyWith(weightUnit:unit);
  }
  Map<String,String> confirmedPreferences(String gym,Iterable<Exercise> catalog){
    final saved=preferredEquipment[gymKey(gym)]??const <String,String>{};
    return {for(final e in catalog)
      if(namedMachine(e.id)&&saved[EquipmentIdentity.baseId(e.id)]==e.id&&EquipmentIdentity.belongsToGym(e,gym))
        EquipmentIdentity.baseId(e.id):e.id};
  }
  GymProfiles remember(String gym,Map<String,String> choices,Iterable<Exercise> catalog){
    final valid=validate(gym);
    final filtered=<String,String>{};
    for(final e in catalog){
      if(namedMachine(e.id)&&EquipmentIdentity.belongsToGym(e,valid)){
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
    return GymProfiles(names:names,habitual:habitual,preferredEquipment:Map.unmodifiable(next),machineUnits:machineUnits);
  }
  GymProfiles withMachineUnit(String id,WeightUnit? unit){
    if(!namedMachine(id))throw ArgumentError('Identifica la máquina primero.');
    final next=Map<String,WeightUnit>.from(machineUnits);
    if(unit==null){next.remove(id);}else{next[id]=unit;}
    return GymProfiles(names:names,habitual:habitual,preferredEquipment:preferredEquipment,machineUnits:Map.unmodifiable(next));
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
      habitual:habitual?chosen:this.habitual,preferredEquipment:preferredEquipment,machineUnits:machineUnits);
  }
  GymProfiles remove(String name)=>GymProfiles(names:List.unmodifiable(names.where((n)=>n!=name)),
    habitual:habitual==name?null:habitual,preferredEquipment:preferredEquipment,machineUnits:machineUnits);
  GymProfiles prefer(String? name){
    if(name!=null&&!names.contains(name))throw ArgumentError('Gimnasio no disponible.');
    return GymProfiles(names:names,habitual:name,preferredEquipment:preferredEquipment,machineUnits:machineUnits);
  }
  Map<String,dynamic> toJson()=>{'names':names,'habitual':habitual,'preferredEquipment':preferredEquipment,
    'machineUnits':{for(final e in machineUnits.entries)e.key:e.value.name}};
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
    return GymProfiles(names:profiles.names,habitual:profiles.habitual,
      preferredEquipment:Map.unmodifiable(equipment),machineUnits:Map.unmodifiable(units));
  }
}

final gymProfilesProvider=NotifierProvider<GymProfilesNotifier,GymProfiles>(GymProfilesNotifier.new);

class GymProfilesNotifier extends Notifier<GymProfiles>{
  @override
  GymProfiles build(){
    if(!Hive.isBoxOpen(HiveBoxes.metadata))return const GymProfiles();
    final box=Hive.box<dynamic>(HiveBoxes.metadata);
    final sub=box.watch(key:GymProfiles.key).listen((_){
      if(ref.mounted)state=GymProfiles.fromJson(box.get(GymProfiles.key));
    });
    ref.onDispose(sub.cancel);
    return GymProfiles.fromJson(box.get(GymProfiles.key));
  }
  Future<void> _save(GymProfiles Function(GymProfiles) update)async{
    final box=Hive.box<dynamic>(HiveBoxes.metadata);
    final next=update(GymProfiles.fromJson(box.get(GymProfiles.key)));
    await box.put(GymProfiles.key,next.toJson());
    await box.flush();
    if(ref.mounted)state=GymProfiles.fromJson(box.get(GymProfiles.key));
  }
  Future<void> add(String name,{bool habitual=false})=>_save((p)=>p.add(name,habitual:habitual));
  Future<void> prefer(String? name)=>_save((p)=>p.prefer(name));
  Future<void> remove(String name)=>_save((p)=>p.remove(name));
  Future<void> remember(String gym,Map<String,String> choices,Iterable<Exercise> catalog)=>_save((p)=>p.remember(gym,choices,catalog));
  Future<void> setMachineUnit(String id,WeightUnit? unit)=>_save((p)=>p.withMachineUnit(id,unit));
}

/// Session-only selection. Missing/ambiguous choices are isolated; the
/// template and default gym are not rewritten by a visit.
class GymSessionSelection{
  final String gymName;
  final Map<String,String> equipmentByBaseId;
  const GymSessionSelection({required this.gymName,this.equipmentByBaseId=const {}});
  Exercise resolve(Exercise original,Iterable<Exercise> catalog,String occurrenceKey){
    final name=GymProfiles.validate(gymName);
    final id=EquipmentIdentity.baseId(original.id);
    final selected=equipmentByBaseId[id];
    if(selected!=null){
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
