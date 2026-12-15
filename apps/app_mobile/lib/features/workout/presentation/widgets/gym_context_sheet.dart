import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/exercise_increment_control.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/adaptive_action_row.dart';

class GymLaunchChoice{
  final GymSessionSelection? selection;
  final Map<String,String>? rememberedChoices;
  const GymLaunchChoice(this.selection,{this.rememberedChoices});
}

class GymContextSheet{
  static Future<String?> _name(BuildContext context,{required String title})async{
    var name='';
    return showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>
      AlertDialog(scrollable:true,title:Text(title),content:TextFormField(maxLength:80,
        decoration:const InputDecoration(labelText:'Nombre del gimnasio o lugar'),
        onChanged:(v)=>change(()=>name=v)),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
          FilledButton(onPressed:name.trim().isEmpty?null:()=>Navigator.pop(ctx,GymProfiles.validate(name)),
            child:const Text('Continuar'))])));
  }

  /// Null cancels launch; an explicit unclassified choice preserves legacy
  /// behavior. No context is persisted until the real session is created.
  static Future<GymLaunchChoice?> choose(BuildContext context,GymProfiles profiles,
      Routine routine,List<Exercise> catalog)async{
    final pick=await BottomActionSheet.show<(String,String?)>(context:context,title:'¿Dónde vas a entrenar?',
      contentBuilder:(ctx)=>Column(mainAxisSize:MainAxisSize.min,children:[
        Text(routine.name,style:AppTypography.headlineSmall),
        const Text('El lugar no cambia tu programa. Confirma el equipo antes de registrar cargas.'),
        if(profiles.habitual!=null)ListTile(leading:const Icon(Icons.home_outlined),title:Text(profiles.habitual!),
          subtitle:const Text('Gimnasio habitual'),onTap:()=>Navigator.pop(ctx,('saved',profiles.habitual))),
        for(final name in profiles.names.where((n)=>n!=profiles.habitual))
          ListTile(leading:const Icon(Icons.location_on_outlined),title:Text(name),
            onTap:()=>Navigator.pop(ctx,('saved',name))),
        ListTile(leading:const Icon(Icons.add_location_alt_outlined),title:const Text('Visita temporal'),
          subtitle:const Text('Solo para esta sesión'),onTap:()=>Navigator.pop(ctx,('visit',null))),
        ListTile(title:const Text('Sin identificar gimnasio'),
          subtitle:const Text('Conservar la memoria original sin asignar lugar'),
          onTap:()=>Navigator.pop(ctx,('none',null))),
      ]));
    if(pick==null||!context.mounted)return null;
    if(pick.$1=='none')return const GymLaunchChoice(null);
    final name=pick.$1=='visit'?await _name(context,title:'Visita temporal'):pick.$2;
    if(name==null||!context.mounted)return null;
    final baseIds=routine.exercises.map((e)=>EquipmentIdentity.baseId(e.exerciseId)).toSet();
    final chosen=profiles.confirmedPreferences(name,catalog)..removeWhere((id,_)=>!baseIds.contains(id));
    var remember=false;
    final result=await BottomActionSheet.open<GymLaunchChoice>(context:context,builder:(ctx)=>
      StatefulBuilder(builder:(ctx,change)=>AppSheetFrame(title:'Equipamiento de esta sesión',
        onClose:()=>Navigator.pop(ctx),content:Column(mainAxisSize:MainAxisSize.min,
          crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text(name,style:AppTypography.headlineSmall),
            const Text('Confirma que las máquinas seleccionadas están disponibles. Las preferencias guardadas son solo una propuesta. Sin identificar no recupera cargas anteriores.'),
            for(final id in baseIds)
              Builder(builder:(context){
                final definition=catalog.where((e)=>e.id==id).firstOrNull;
                final options=EquipmentIdentity.variantsFor(id,catalog)
                    .where((e)=>EquipmentIdentity.belongsToGym(e,name)).toList();
                return Padding(padding:const EdgeInsets.only(top:12),child:InputDecorator(
                  decoration:InputDecoration(labelText:definition?.name??'Ejercicio'),
                  child:DropdownButtonHideUnderline(child:DropdownButton<String>(
                    isExpanded:true,value:chosen[id]??'',items:[
                      const DropdownMenuItem(value:'',child:Text('Sin identificar')),
                      for(final e in options)DropdownMenuItem(value:e.id,child:Text(e.name,overflow:TextOverflow.ellipsis)),
                    ],onChanged:(v)=>change((){
                      if(v==null||v.isEmpty){chosen.remove(id);}else{chosen[id]=v;}
                    })))));
              }),
            if(profiles.match(name)!=null)CheckboxListTile(contentPadding:EdgeInsets.zero,value:remember,
              title:const Text('Recordar estas máquinas en este gimnasio'),
              subtitle:const Text('Solo para los ejercicios de esta rutina.'),onChanged:(v)=>change(()=>remember=v??false)),
          ]),footer:AdaptiveActionRow(children:[
            OutlinedButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,GymLaunchChoice(GymSessionSelection(gymName:name,
              equipmentByBaseId:Map.unmodifiable(chosen)),rememberedChoices:remember?{for(final id in baseIds)id:chosen[id]??''}:null)),child:const Text('Continuar')),
          ]))));
    return result;
  }
}

class GymProfilesPage extends ConsumerStatefulWidget{
  const GymProfilesPage({super.key});
  @override ConsumerState<GymProfilesPage> createState()=>_GymProfilesPageState();
}
class _GymProfilesPageState extends ConsumerState<GymProfilesPage>{
  bool _busy=false;
  Future<void> _run(Future<void> Function() action)async{
    if(_busy)return;
    setState(()=>_busy=true);
    try{await action();}catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo guardar el cambio.')));
    }finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _add()async{
    final name=await GymContextSheet._name(context,title:'Añadir gimnasio');
    if(name==null||!mounted)return;
    await _run(()=>ref.read(gymProfilesProvider.notifier).add(name,
      habitual:ref.read(gymProfilesProvider).names.isEmpty));
  }
  Future<void> _remove(String name)async{
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text('Quitar $name'),content:const Text('Solo se elimina el acceso guardado. El historial y las máquinas registradas se conservan.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Quitar'))]));
    if(confirmed==true&&mounted)await _run(()=>ref.read(gymProfilesProvider.notifier).remove(name));
  }
  @override Widget build(BuildContext context){
    final profiles=ref.watch(gymProfilesProvider);
    final ui=AppUiTokens.of(context);
    return Scaffold(appBar:AppBar(title:const Text('Gimnasios')),
      body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
        const Text('Guarda los lugares que utilizas. El habitual aparece primero antes de iniciar una sesión; puedes elegir una visita sin cambiarlo.'),
        SizedBox(height:ui.itemGap),
        if(profiles.names.isEmpty)const Text('No tienes gimnasios guardados.'),
        for(final name in profiles.names)...[
          ListTile(contentPadding:EdgeInsets.zero,leading:Icon(profiles.habitual==name?Icons.home_outlined:Icons.location_on_outlined),
            title:Text(name),subtitle:Text(profiles.habitual==name?'Habitual':'Toca para marcar como habitual'),
            onTap:_busy?null:()=>_run(()=>ref.read(gymProfilesProvider.notifier).prefer(name)),
            trailing:IconButton(tooltip:'Quitar $name',onPressed:_busy?null:()=>_remove(name),icon:const Icon(Icons.close))),
          Align(alignment:Alignment.centerLeft,child:TextButton.icon(icon:const Icon(Icons.settings_outlined),
            label:const Text('Equipamiento'),onPressed:_busy?null:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>GymEquipmentPage(gym:name))))),
          const Divider(height:1),
        ],
        if(profiles.habitual!=null)
          TextButton(onPressed:_busy?null:()=>_run(()=>ref.read(gymProfilesProvider.notifier).prefer(null)),
            child:const Text('No definir gimnasio habitual')),
        FilledButton.icon(onPressed:_busy?null:_add,icon:const Icon(Icons.add),label:const Text('Añadir gimnasio')),
      ]));
  }
}


/// Display-unit preference is not a mechanical conversion or historical edit.
class MachineSettingsSheet{
  static Future<void> show(BuildContext context,String id,String name)async{
    if(!GymProfiles.namedMachine(id))return;
    await BottomActionSheet.open<void>(context:context,builder:(ctx)=>Consumer(builder:(ctx,ref,_){
      final profiles=ref.watch(gymProfilesProvider);
      final profileUnit=ref.watch(settingsProvider.select((s)=>s.weightUnit));
      final selected=profiles.machineUnits[id];
      return AppSheetFrame(title:'Configuración de máquina',onClose:()=>Navigator.pop(ctx),
        content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(name,style:AppTypography.headlineSmall),
          const Text('Selecciona la unidad real indicada por esta máquina. Cambiar la unidad solo modifica la entrada y visualización, no el historial.'),
          DropdownButtonFormField<String>(key:ValueKey(selected?.name??'profile'),value:selected?.name??'profile',
            decoration:const InputDecoration(labelText:'Unidad de entrada'),
            items:[DropdownMenuItem(value:'profile',child:Text('Perfil (${profileUnit.label})')),
              const DropdownMenuItem(value:'kg',child:Text('Kilogramos')),
              const DropdownMenuItem(value:'lb',child:Text('Libras'))],
            onChanged:(value)async{
              try{await ref.read(gymProfilesProvider.notifier).setMachineUnit(id,
                value=='kg'?WeightUnit.kg:value=='lb'?WeightUnit.lb:null);}
              catch(_){if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content:Text('No se pudo guardar la unidad.')));}
            }),
          const SizedBox(height:8),
          ExerciseIncrementControl(exerciseId:id),
          const Text('Si el equipo solo indica niveles o no conoces su unidad, no los registres como kg o lb.'),
        ]));
    }));
  }
}


class GymEquipmentPage extends ConsumerWidget{
  final String gym;
  const GymEquipmentPage({super.key,required this.gym});
  @override Widget build(BuildContext context,WidgetRef ref){
    final catalog=ref.watch(exerciseListProvider);
    final profiles=ref.watch(gymProfilesProvider);
    final fallback=ref.watch(settingsProvider.select((s)=>s.weightUnit));
    final machines=catalog.where((e)=>EquipmentIdentity.belongsToGym(e,gym)).toList()
      ..sort((a,b)=>a.name.compareTo(b.name));
    final preferred=profiles.confirmedPreferences(gym,catalog);
    final ui=AppUiTokens.of(context);
    return Scaffold(appBar:AppBar(title:const Text('Equipamiento')),
      body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
        Text(gym,style:AppTypography.headlineSmall),
        const Text('Configura la unidad indicada por cada máquina. Las preferencias de sesión se confirman al iniciar la rutina.'),
        if(machines.isEmpty)const Padding(padding:EdgeInsets.only(top:16),child:Text('Todavía no hay máquinas identificadas. Puedes registrarlas desde un ejercicio en una sesión.')),
        for(final machine in machines)
          ListTile(contentPadding:EdgeInsets.zero,title:Text(machine.name),
            subtitle:Text('${profiles.unitFor(machine.id,fallback).label.toUpperCase()}${profiles.machineUnits.containsKey(machine.id)?' · Unidad de máquina':' · Unidad del perfil'}${preferred.containsValue(machine.id)?' · Preferida':''}'),
            trailing:const Icon(Icons.chevron_right),
            onTap:()=>MachineSettingsSheet.show(context,machine.id,machine.name)),
      ]));
  }
}
