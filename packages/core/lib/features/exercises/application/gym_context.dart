import 'package:hive/hive.dart';
import 'package:riverpod/riverpod.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';

/// User-named places; immutable normalized identity so old machine records
/// remain associated. Removing a shortcut never removes historical records.
class GymProfiles {
  static const key='gym_profiles_v1';
  final List<String> names;
  final String? habitual;
  const GymProfiles({this.names=const [],this.habitual});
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
      habitual:habitual?chosen:this.habitual);
  }
  GymProfiles remove(String name)=>GymProfiles(names:List.unmodifiable(names.where((n)=>n!=name)),
    habitual:habitual==name?null:habitual);
  GymProfiles prefer(String? name){
    if(name!=null&&!names.contains(name))throw ArgumentError('Gimnasio no disponible.');
    return GymProfiles(names:names,habitual:name);
  }
  Map<String,dynamic> toJson()=>{'names':names,'habitual':habitual};
  factory GymProfiles.fromJson(Object? raw){
    if(raw is! Map)return const GymProfiles();
    var profiles=const GymProfiles();
    for(final n in (raw['names'] is List?raw['names'] as List:const [])){
      if(n is! String)continue;
      try{profiles=profiles.add(n);}catch(_){}
    }
    final preferred=raw['habitual'];
    return preferred is String?profiles.prefer(profiles.match(preferred)):profiles;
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
    if(ref.mounted)state=next;
  }
  Future<void> add(String name,{bool habitual=false})=>_save((p)=>p.add(name,habitual:habitual));
  Future<void> prefer(String? name)=>_save((p)=>p.prefer(name));
  Future<void> remove(String name)=>_save((p)=>p.remove(name));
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
