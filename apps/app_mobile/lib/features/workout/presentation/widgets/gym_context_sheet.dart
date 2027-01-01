import 'package:core/features/cardio/domain/cardio_record.dart';
import 'package:gym_tracker/features/cardio/presentation/cardio_log_page.dart' show cardioMachineLabel;
import 'package:uuid/uuid.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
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
import 'package:gym_tracker/features/exercises/presentation/pages/exercise_library_page.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/theme/components/app_menu_label.dart';

class GymLaunchChoice{
  final GymSessionSelection? selection;
  final Map<String,String>? rememberedChoices;
  const GymLaunchChoice(this.selection,{this.rememberedChoices});
}

class GymContextSheet{
  static Future<String?> _name(BuildContext context,{required String title,String initialValue=''})async{
    var name=initialValue;
    return showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>
      AlertDialog(scrollable:true,title:Text(title),content:TextFormField(initialValue:initialValue,maxLength:80,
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
        if(profiles.habitual!=null)ListTile(leading:const Icon(Icons.home_outlined),title:Text(profiles.displayGym(profiles.habitual!)),
          subtitle:const Text('Gimnasio habitual'),onTap:()=>Navigator.pop(ctx,('saved',profiles.habitual))),
        for(final name in profiles.names.where((n)=>n!=profiles.habitual))
          ListTile(leading:const Icon(Icons.location_on_outlined),title:Text(profiles.displayGym(name)),
            onTap:()=>Navigator.pop(ctx,('saved',name))),
        ListTile(leading:const Icon(Icons.add_location_alt_outlined),title:const Text('Visita temporal'),
          subtitle:const Text('Solo para esta sesión'),onTap:()=>Navigator.pop(ctx,('visit',null))),
        ListTile(title:const Text('Sin identificar gimnasio'),
          subtitle:const Text('Conservar la memoria original sin asignar lugar'),
          onTap:()=>Navigator.pop(ctx,('none',null))),
      ]));
    if(pick==null||!context.mounted)return null;
    if(pick.$1=='none')return const GymLaunchChoice(null);
    final input=pick.$1=='visit'?await _name(context,title:'Visita temporal'):pick.$2;
    if(input==null||!context.mounted)return null;
    final name=profiles.canonicalGym(input);
    if(routine.isFreeSession)return GymLaunchChoice(GymSessionSelection(gymName:name));
    final confirmed=pick.$1=='saved'&&name==profiles.habitual
      ?profiles.confirmedRoutineSelection(name,routine,catalog):null;
    if(confirmed!=null){
      final decision=await BottomActionSheet.show<String>(context:context,title:'Equipamiento confirmado',
        contentBuilder:(ctx)=>Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(profiles.displayGym(name),style:AppTypography.headlineSmall),
          for(final id in confirmed.equipmentBySlot.values)
            Text(profiles.equipmentDisplayName(catalog.firstWhere((e)=>e.id==id),name,catalog)),
          const SizedBox(height:12),
          AdaptiveActionRow(children:[
            OutlinedButton(onPressed:()=>Navigator.pop(ctx,'review'),child:const Text('Revisar máquinas')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,'confirm'),child:const Text('Confirmar')),
          ]),
        ]));
      if(!context.mounted||decision==null)return null;
      if(decision=='confirm')return GymLaunchChoice(confirmed);
    }
    final defaults=profiles.confirmedPreferences(name,catalog);
    final selected=<int,String>{};
    final replacements=<int,String>{};
    final omitted=<int>{};
    final slots=routine.exercises.asMap();
    final baseCounts=<String,int>{};
    for(final re in routine.exercises){
      final id=EquipmentIdentity.baseId(re.exerciseId);
      baseCounts[id]=(baseCounts[id]??0)+1;
    }
    for(final e in slots.entries){
      final id=EquipmentIdentity.baseId(e.value.exerciseId);
      selected[e.key]=defaults[id]??'';
    }
    var remember=false;
    final result=await BottomActionSheet.open<GymLaunchChoice>(context:context,builder:(ctx)=>
      StatefulBuilder(builder:(ctx,change)=>AppSheetFrame(title:'Adaptar sesión',
        onClose:()=>Navigator.pop(ctx),content:Column(mainAxisSize:MainAxisSize.min,
          crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text(profiles.displayGym(name),style:AppTypography.headlineSmall),
            const Text('Confirma las máquinas disponibles. Puedes sustituir u omitir un movimiento sin modificar la rutina. Las alternativas por músculo no implican equivalencia mecánica.'),
            for(final entry in slots.entries)
              Builder(builder:(context){
                final slot=entry.key;
                final base=EquipmentIdentity.baseId(entry.value.exerciseId);
                final original=catalog.where((e)=>e.id==base).firstOrNull;
                final movement=replacements[slot]??base;
                final definition=catalog.where((e)=>e.id==movement).firstOrNull;
                final options=EquipmentIdentity.variantsFor(movement,catalog)
                    .where((e)=>EquipmentIdentity.belongsToGym(e,name)&&!profiles.isArchived(e.id)).toList();
                final alternatives=catalog.where((e)=>!EquipmentIdentity.isVariant(e.id)&&e.id!=base&&
                  original!=null&&e.muscleGroup.trim().toLowerCase()==original.muscleGroup.trim().toLowerCase()).toList()
                  ..sort((a,b)=>a.name.compareTo(b.name));
                return Padding(padding:const EdgeInsets.only(top:12),child:Column(
                  crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                    Text('${slot+1}. ${original?.name??'Ejercicio'}',style:AppTypography.labelLarge),
                    if(omitted.contains(slot))const Text('Omitido en esta sesión')
                    else ...[
                      if(replacements.containsKey(slot))Text('Alternativa: ${definition?.name??'Ejercicio'}'),
                      AppSelectFormField<String>(key:ValueKey('gym_slot_${slot}_$movement'),value:options.any((e)=>e.id==selected[slot])?selected[slot]:'',
                        isExpanded:true,decoration:const InputDecoration(labelText:'Equipamiento'),
                        items:[const DropdownMenuItem(value:'',child:Text('Sin identificar')),
                          for(final e in options)DropdownMenuItem(value:e.id,child:Text(profiles.equipmentDisplayName(e,name,catalog),overflow:TextOverflow.ellipsis))],
                        onChanged:(v)=>change(()=>selected[slot]=v??'')),
                    ],
                    Wrap(spacing:8,children:[
                      if(!omitted.contains(slot)&&alternatives.isNotEmpty)TextButton(onPressed:()async{
                        final id=await showDialog<String>(context:ctx,builder:(dialog)=>SimpleDialog(
                          title:const Text('Alternativas por grupo muscular'),
                          children:[for(final e in alternatives)SimpleDialogOption(onPressed:()=>Navigator.pop(dialog,e.id),child:Text(e.name))]));
                        if(id!=null&&ctx.mounted)change((){replacements[slot]=id;selected[slot]='';});
                      },child:const Text('Sustituir')),
                      TextButton(onPressed:()=>change((){
                        if(omitted.contains(slot)||replacements.containsKey(slot)){
                          omitted.remove(slot);replacements.remove(slot);selected[slot]=defaults[base]??'';
                        }else{omitted.add(slot);selected[slot]='';}
                      }),child:Text(omitted.contains(slot)||replacements.containsKey(slot)?'Restaurar original':'Omitir')),
                    ]),
                  ]));
              }),
            if(profiles.match(name)!=null)CheckboxListTile(contentPadding:EdgeInsets.zero,value:remember,
              title:const Text('Recordar máquinas de movimientos originales'),
              subtitle:const Text('No guarda sustituciones, omisiones ni movimientos repetidos.'),onChanged:(v)=>change(()=>remember=v??false)),
          ]),footer:AdaptiveActionRow(children:[
            OutlinedButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
            FilledButton(onPressed:slots.entries.any((e)=>!omitted.contains(e.key)&&e.value.phase==RoutineExercisePhase.main)?()=>Navigator.pop(ctx,GymLaunchChoice(GymSessionSelection(gymName:name,
              equipmentBySlot:Map.unmodifiable(selected),replacementBySlot:Map.unmodifiable(replacements),omittedSlots:Set.unmodifiable(omitted)),
              rememberedChoices:remember?{for(final e in slots.entries)
                if(!omitted.contains(e.key)&&!replacements.containsKey(e.key)&&baseCounts[EquipmentIdentity.baseId(e.value.exerciseId)]==1)
                  EquipmentIdentity.baseId(e.value.exerciseId):selected[e.key]??''}:null)):null,child:const Text('Continuar')),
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
  Future<void> _add()=>_run(()async{
    final epoch=WorkoutOperationGuard.captureStorageEpoch();
    final name=await GymContextSheet._name(context,title:'Añadir gimnasio');
    if(name==null||!mounted)return;
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    await ref.read(gymProfilesProvider.notifier).add(name,
      habitual:ref.read(gymProfilesProvider).names.isEmpty);
  });
  Future<void> _rename(String name)=>_run(()async{
    final epoch=WorkoutOperationGuard.captureStorageEpoch();
    final label=await GymContextSheet._name(context,title:'Renombrar gimnasio',
      initialValue:ref.read(gymProfilesProvider).displayGym(name));
    if(label==null||!mounted)return;
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    await ref.read(gymProfilesProvider.notifier).renameGym(name,label,ref.read(exerciseListProvider));
  });
  Future<void> _remove(String name)=>_run(()async{
    final epoch=WorkoutOperationGuard.captureStorageEpoch();
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text('Quitar ${ref.read(gymProfilesProvider).displayGym(name)}'),content:const Text('Solo se elimina el acceso guardado. El historial y las máquinas registradas se conservan.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Quitar'))]));
    if(confirmed!=true||!mounted)return;
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    await ref.read(gymProfilesProvider.notifier).remove(name);
  });
  @override Widget build(BuildContext context){
    final profiles=ref.watch(gymProfilesProvider);
    final catalog=ref.watch(exerciseListProvider);
    final ui=AppUiTokens.of(context);
    return Scaffold(appBar:AppBar(title:const Text('Gimnasios'),actions:[
      if(profiles.names.isNotEmpty) IconButton(tooltip:'Añadir gimnasio',onPressed:_busy?null:_add,icon:const Icon(Icons.add)),
    ]),
      body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
        if(profiles.names.isEmpty) PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Icon(Icons.location_on_outlined,size:36,color:AppColors.of(context).primary),
          SizedBox(height:ui.itemGap),
          Text('No tienes gimnasios guardados',style:AppTypography.headlineSmall,textAlign:TextAlign.center),
          Text('Puedes guardar un lugar y su equipamiento. Elegir una visita no cambia el gimnasio habitual.',
            textAlign:TextAlign.center,style:AppTypography.bodySmall),
          SizedBox(height:ui.itemGap),
          FilledButton.icon(onPressed:_busy?null:_add,icon:const Icon(Icons.add),label:const Text('Añadir gimnasio')),
        ])),
        for(final name in [if(profiles.habitual!=null && profiles.names.contains(profiles.habitual)) profiles.habitual!, ...profiles.names.where((n)=>n!=profiles.habitual)])...[
          PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            ListTile(contentPadding:EdgeInsets.zero,leading:Icon(profiles.habitual==name?Icons.home_outlined:Icons.location_on_outlined),
              title:Text(profiles.displayGym(name)),subtitle:Text(profiles.habitual==name?'Habitual':'Guardado'),
              trailing:AppContextMenu<String>(tooltip:'Opciones de gimnasio',enabled:!_busy,
                onSelected:(action){
                  if(action=='rename'){_rename(name);}
                  else if(action=='habitual'){_run(()=>ref.read(gymProfilesProvider.notifier).prefer(profiles.habitual==name?null:name));}
                  else if(action=='remove'){_remove(name);}
                },
                itemBuilder:(_)=>[
                  PopupMenuItem(value:'habitual',child:AppMenuLabel(icon:Icons.home_outlined,label:profiles.habitual==name?'Quitar como habitual':'Establecer como habitual')),
                  const PopupMenuItem(value:'rename',child:AppMenuLabel(icon:Icons.edit_outlined,label:'Renombrar')),
                  const PopupMenuItem(value:'remove',child:AppMenuLabel(icon:Icons.close,label:'Quitar acceso')),
                ])),
            Text('${profiles.inventory(name,catalog).where((g)=>g.registrations.any((e)=>!profiles.isArchived(e.id))).length + profiles.cardioInventory(name).length} máquinas disponibles',style:AppTypography.bodySmall),
            Align(alignment:Alignment.centerLeft,child:TextButton.icon(icon:const Icon(Icons.settings_outlined),
              label:const Text('Equipamiento'),onPressed:_busy?null:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>GymEquipmentPage(gym:name))))),
          ])),
          SizedBox(height:ui.itemGap),
        ],
      ]));
  }
}


/// Display-unit preference is not a mechanical conversion or historical edit.
class MachineSettingsSheet{
  static Future<MachineSpec?> _classify(BuildContext context,MachineSpec original)async{
    var kind=original.kind,mode=original.measurement;
    var pattern=original.pattern,model=original.model,notes=original.notes;
    return showDialog<MachineSpec>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(
      scrollable:true,title:const Text('Características de la máquina'),
      content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        AppSelectFormField<ResistanceKind>(value:kind,isExpanded:true,decoration:const InputDecoration(labelText:'Tipo de resistencia'),
          items:[for(final item in ResistanceKind.values)DropdownMenuItem(value:item,child:Text(item.label))],
          onChanged:(v)=>change(()=>kind=v??original.kind)),
        AppSelectFormField<MachineMeasurement>(value:mode,isExpanded:true,decoration:const InputDecoration(labelText:'Medición real'),
          items:[for(final item in MachineMeasurement.values)DropdownMenuItem(value:item,child:Text(item.label))],
          onChanged:(v)=>change(()=>mode=v??original.measurement)),
        TextFormField(initialValue:pattern,maxLength:100,decoration:const InputDecoration(labelText:'Patrón de movimiento (opcional)'),onChanged:(v)=>pattern=v),
        TextFormField(initialValue:model,maxLength:120,decoration:const InputDecoration(labelText:'Marca y modelo (opcional)'),onChanged:(v)=>model=v),
        TextFormField(initialValue:notes,maxLength:500,maxLines:3,decoration:const InputDecoration(labelText:'Ajustes y observaciones'),onChanged:(v)=>notes=v),
        const Text('Cambiar la modalidad crea una identidad de registro separada. No convierte datos anteriores.'),
      ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,MachineSpec(kind:kind,measurement:mode,pattern:pattern,model:model,notes:notes)),
          child:const Text('Guardar'))])));
  }
  static Future<void> show(BuildContext context,String id,String name)async{
    if(!GymProfiles.namedMachine(id))return;
    final int epoch;
    try{epoch=WorkoutOperationGuard.captureStorageEpoch();}catch(_){return;}
    await BottomActionSheet.open<void>(context:context,builder:(ctx)=>Consumer(builder:(ctx,ref,_){
      final profiles=ref.watch(gymProfilesProvider);
      final profileUnit=ref.watch(settingsProvider.select((s)=>s.weightUnit));
      final canonical=EquipmentIdentity.machineId(id);
      final selected=profiles.machineUnits[canonical];
      final spec=profiles.specFor(id);
      return AppSheetFrame(title:'Configuración de máquina',onClose:()=>Navigator.pop(ctx),
        content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(name,style:AppTypography.headlineSmall),
          ListTile(contentPadding:EdgeInsets.zero,title:const Text('Características de la máquina'),
            subtitle:Text('${spec.kind.label} · ${spec.measurement.label}${spec.pattern.isEmpty?'':' · ${spec.pattern}'}'),trailing:const Icon(Icons.chevron_right),
            onTap:()async{
              final edited=await _classify(ctx,spec);
              if(edited==null||!ctx.mounted)return;
              try{WorkoutOperationGuard.requireStorageEpoch(epoch);
                await ref.read(gymProfilesProvider.notifier).setMachineSpec(canonical,edited);}
              catch(_){if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content:Text('No se pudo guardar la configuración.')));}
            }),
          const Text('La modalidad de registro se aplica al seleccionar de nuevo la máquina. Nunca modifica series ya registradas.'),
          if(spec.measurement==MachineMeasurement.mass)...[
          const Text('Selecciona la unidad real indicada por esta máquina.'),
          AppSelectFormField<String>(key:ValueKey(selected?.name??'profile'),value:selected?.name??'profile',
            decoration:const InputDecoration(labelText:'Unidad de entrada'),
            items:[DropdownMenuItem(value:'profile',child:Text('Perfil (${profileUnit.label})')),
              const DropdownMenuItem(value:'kg',child:Text('Kilogramos')),
              const DropdownMenuItem(value:'lb',child:Text('Libras'))],
            onChanged:(value)async{
              try{WorkoutOperationGuard.requireStorageEpoch(epoch);
                await ref.read(gymProfilesProvider.notifier).setMachineUnit(id,
                value=='kg'?WeightUnit.kg:value=='lb'?WeightUnit.lb:null);}
              catch(_){if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content:Text('No se pudo guardar la unidad.')));}
            }),
          const SizedBox(height:8),
          ExerciseIncrementControl(exerciseId:canonical),
          ]else const Text('Los niveles o ajustes se anotarán como texto, no como masa. No generan comparaciones de carga ni récords de fuerza.'),
        ]));
    }));
  }
}


class GymEquipmentPage extends ConsumerStatefulWidget{
  final String gym;
  const GymEquipmentPage({super.key,required this.gym});
  @override ConsumerState<GymEquipmentPage> createState()=>_GymEquipmentPageState();
}
class _GymEquipmentPageState extends ConsumerState<GymEquipmentPage>{
  bool _busy=false;
  Future<void> _editCardio({CardioEquipment? existing,bool? archive})async{
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final epoch=WorkoutOperationGuard.captureStorageEpoch();
      final profiles=ref.read(gymProfilesProvider);
      CardioEquipment? result;
      if(existing!=null&&archive!=null){
        result=existing.copyWith(archived:archive);
      }else{
        var label=existing?.displayName??'';
        var type=existing?.type;
        final form=GlobalKey<FormState>();
        result=await showDialog<CardioEquipment>(context:context,
          builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(
            scrollable:true,title:Text(existing==null?'Registrar equipo de cardio':'Renombrar equipo'),
            content:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,children:[
              AppFilterField<CardioMachineType>(label:'Tipo de máquina',value:type,
                options:[for(final t in CardioMachineType.values.where((t)=>t!=CardioMachineType.outdoor))
                  DropdownMenuItem(value:t,child:Text(cardioMachineLabel(t)))],
                onChanged:existing==null?(v)=>change(()=>type=v):null),
              SizedBox(height:AppUiTokens.of(ctx).itemGap),
              TextFormField(initialValue:label,maxLength:80,
                decoration:const InputDecoration(labelText:'Nombre de la máquina'),
                onChanged:(value)=>label=value,
                validator:(value){
                  try{GymProfiles.validate(value??'');return null;}
                  on ArgumentError{return 'Escribe un nombre válido.';}
                }),
            ])),
            actions:[
              TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
              FilledButton(onPressed:type==null?null:(){
                if(form.currentState?.validate()!=true)return;
                final equipment=existing?.copyWith(displayName:label)??CardioEquipment(
                  id:const Uuid().v4(),gymId:GymProfiles.gymKey(profiles.canonicalGym(widget.gym)),
                  type:type!,displayName:label);
                Navigator.pop(ctx,equipment);
              },child:const Text('Guardar')),
            ],
          )));
      }
      if(result==null||!mounted)return;
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      await ref.read(gymProfilesProvider.notifier).setCardioEquipment(widget.gym,result,expected:existing);
    }on ArgumentError{
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Revisa el nombre del equipo; puede existir otro igual.')));
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo confirmar el cambio de equipo.')));
    }finally{if(mounted)setState(()=>_busy=false);}
  }

  Future<void> _register()async{
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final epoch=WorkoutOperationGuard.captureStorageEpoch();
      final exercise=await Navigator.of(context).push<Exercise>(MaterialPageRoute(
        builder:(_)=>const ExerciseLibraryPage(isSelectionMode:true,baseMovementOnly:true)));
      if(!mounted||exercise==null)return;
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      final profiles=ref.read(gymProfilesProvider);
      final catalog=ref.read(exerciseListProvider);
      final groups=profiles.inventory(widget.gym,catalog);
      var machine='';
      final name=await showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>
        AlertDialog(scrollable:true,title:const Text('Registrar máquina'),content:Column(mainAxisSize:MainAxisSize.min,children:[
          Text(exercise.name),Text(profiles.displayGym(widget.gym)),
          if(groups.isNotEmpty)...[
            const Text('Vincular una máquina registrada'),
            for(final group in groups)
              ListTile(title:Text(profiles.displayMachine(group)),
                onTap:()=>Navigator.pop(ctx,group.identityLabel)),
            const Divider(),
          ],
          TextFormField(maxLength:80,decoration:const InputDecoration(labelText:'Identificación de una máquina'),
            onChanged:(v)=>change(()=>machine=v)),
        ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
          FilledButton(onPressed:machine.trim().isEmpty?null:()=>Navigator.pop(ctx,machine.trim()),child:const Text('Registrar'))])));
      if(!mounted||name==null)return;
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      final liveProfiles=ref.read(gymProfilesProvider);
      final canonical=liveProfiles.canonicalMachine(widget.gym,name,ref.read(exerciseListProvider));
      final id=EquipmentIdentity.idFor(exercise.id,widget.gym,canonical);
      if(ref.read(gymProfilesProvider).isArchived(id)){
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Esta máquina está archivada. Puedes reactivarla desde su registro.')));
        return;
      }
      final saved=await ref.read(exerciseListProvider.notifier).registerEquipment(exercise.id,widget.gym,canonical);
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      if(mounted)await MachineSettingsSheet.show(context,saved.id,saved.name);
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo registrar la máquina.')));
    }finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _renameMachine(GymMachineGroup group)async{
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final epoch=WorkoutOperationGuard.captureStorageEpoch();
      final label=await GymContextSheet._name(context,title:'Renombrar máquina',
        initialValue:ref.read(gymProfilesProvider).displayMachine(group));
      if(!mounted||label==null)return;
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      await ref.read(gymProfilesProvider.notifier).renameMachine(widget.gym,group.id,label,ref.read(exerciseListProvider));
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo guardar el nombre.')));
    }finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _archivePhysical(GymMachineGroup group,bool archived)async{
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final epoch=WorkoutOperationGuard.captureStorageEpoch();
      final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:Text(archived?'¿Archivar máquina?':'¿Reactivar máquina?'),
        content:Text(archived?'Todos sus movimientos quedarán fuera de nuevas selecciones. No se borra su historial.':
          'Los registros archivados individualmente seguirán archivados.'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirmar'))]));
      if(!mounted||confirmed!=true)return;
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      await ref.read(gymProfilesProvider.notifier).setPhysicalMachineArchived(widget.gym,group.id,archived,ref.read(exerciseListProvider));
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo guardar el cambio.')));
    }finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _archive(Exercise machine,bool archived)async{
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final epoch=WorkoutOperationGuard.captureStorageEpoch();
      final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:Text(archived?'¿Archivar registro?':'¿Reactivar registro?'),
        content:Text(archived?'Se ocultará de las nuevas selecciones. No se borran registros ni se modifican rutinas existentes.':'Volverá a estar disponible para nuevas selecciones.'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(archived?'Archivar':'Reactivar'))]));
      if(!mounted||confirmed!=true)return;
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      await ref.read(gymProfilesProvider.notifier).setMachineArchived(machine.id,archived);
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo guardar el cambio.')));
    }finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _prefer(Exercise machine,bool remove)async{
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final epoch=WorkoutOperationGuard.captureStorageEpoch();
      final catalog=ref.read(exerciseListProvider);
      final profiles=ref.read(gymProfilesProvider);
      if(profiles.match(widget.gym)==null||profiles.isArchived(machine.id)||
          !catalog.any((e)=>e.id==machine.id&&EquipmentIdentity.belongsToGym(e,widget.gym))){
        throw StateError('El equipamiento ya no está disponible.');
      }
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      await ref.read(gymProfilesProvider.notifier).remember(widget.gym,
        {EquipmentIdentity.baseId(machine.id):remove?'':machine.id},catalog);
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo guardar la preferencia.')));
    }finally{if(mounted)setState(()=>_busy=false);}
  }
  @override Widget build(BuildContext context){
    final catalog=ref.watch(exerciseListProvider);
    final profiles=ref.watch(gymProfilesProvider);
    final fallback=ref.watch(settingsProvider.select((s)=>s.weightUnit));
    final groups=profiles.inventory(widget.gym,catalog);
    final cardio=profiles.cardioInventory(widget.gym,includeArchived:true);
    final baseNames={for(final e in catalog)if(!EquipmentIdentity.isVariant(e.id))e.id:e.name};
    final preferred=profiles.confirmedPreferences(widget.gym,catalog);
    final ui=AppUiTokens.of(context);
    Widget row(Exercise machine)=>ListTile(contentPadding:EdgeInsets.zero,title:Text(baseNames[EquipmentIdentity.baseId(machine.id)]??machine.name),
      subtitle:Text('${profiles.specFor(machine.id).measurement==MachineMeasurement.mass?profiles.unitFor(machine.id,fallback).label.toUpperCase():profiles.specFor(machine.id).measurement.label} · ${profiles.specFor(machine.id).kind.label}${preferred.containsValue(machine.id)?' · Preferida':''}'),
      trailing:AppContextMenu<String>(
        tooltip:'Opciones de equipamiento',enabled:!_busy&&!profiles.isPhysicalArchived(EquipmentIdentity.physicalMachineKey(machine.id)??''),onSelected:(action){
          if(action=='archive'||action=='restore'){_archive(machine,action=='archive');}
          else{_prefer(machine,action=='clear');}
        },itemBuilder:(_)=>[
          if(!profiles.isArchived(machine.id))PopupMenuItem(
            value:preferred.containsValue(machine.id)?'clear':'prefer',
            child:AppMenuLabel(
              icon:preferred.containsValue(machine.id)?Icons.star_border:Icons.star,
              label:preferred.containsValue(machine.id)?'Quitar preferencia':'Marcar como preferida')),
          PopupMenuItem(value:profiles.isArchived(machine.id)?'restore':'archive',
            child:AppMenuLabel(
              icon:profiles.isArchived(machine.id)?Icons.unarchive_outlined:Icons.archive_outlined,
              label:profiles.isArchived(machine.id)?'Reactivar registro':'Archivar registro')),
        ]),
      onTap:_busy?null:()=>MachineSettingsSheet.show(context,machine.id,machine.name));
    return Scaffold(appBar:AppBar(title:const Text('Equipamiento')),
      body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
        Text(profiles.displayGym(widget.gym),style:AppTypography.headlineSmall),
        SizedBox(height:ui.itemGap),
        FilledButton.icon(key:const ValueKey('gym_register_machine'),onPressed:_busy?null:_register,icon:const Icon(Icons.add),label:const Text('Registrar máquina de fuerza')),
        SizedBox(height:ui.itemGap),
        if(groups.isEmpty)const Text('No hay máquinas de fuerza registradas.'),
        for(final group in groups)...[
          PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            ListTile(contentPadding:EdgeInsets.zero,title:Text(profiles.displayMachine(group),style:AppTypography.headlineSmall),
              subtitle:Text('${group.registrations.length} registros de movimiento${profiles.isPhysicalArchived(group.id)?' · Archivada':''}'),
              trailing:AppContextMenu<String>(tooltip:'Opciones de máquina',enabled:!_busy,
                onSelected:(action){
                  if(action=='rename'){_renameMachine(group);}
                  else{_archivePhysical(group,action=='archive');}
                },
                itemBuilder:(_)=>[
                  const PopupMenuItem(value:'rename',child:AppMenuLabel(icon:Icons.edit_outlined,label:'Renombrar máquina')),
                  PopupMenuItem(value:profiles.isPhysicalArchived(group.id)?'restore':'archive',
                    child:AppMenuLabel(icon:profiles.isPhysicalArchived(group.id)?Icons.unarchive_outlined:Icons.archive_outlined,
                      label:profiles.isPhysicalArchived(group.id)?'Reactivar máquina':'Archivar máquina')),
                ])),
            for(final machine in group.registrations.where((e)=>!profiles.isArchived(e.id)))row(machine),
            if(group.registrations.any((e)=>profiles.isArchived(e.id)))...[
              Text('Registros archivados',style:AppTypography.labelLarge),
              for(final machine in group.registrations.where((e)=>profiles.isArchived(e.id)))row(machine),
            ],
          ])),
          SizedBox(height:ui.itemGap),
        ],
        SizedBox(height:ui.sectionGap),
        Text('Equipamiento de cardio',style:AppTypography.headlineSmall),
        SizedBox(height:ui.itemGap),
        OutlinedButton.icon(onPressed:_busy?null:()=>_editCardio(),
          icon:const Icon(Icons.add),label:const Text('Registrar equipo de cardio')),
        if(cardio.isEmpty)const Text('No hay equipos de cardio registrados.'),
        if(cardio.isNotEmpty)PremiumCard(child:Column(children:[
          for(final item in cardio)ListTile(
            contentPadding:EdgeInsets.zero,title:Text(item.displayName),
            subtitle:Text('${cardioMachineLabel(item.type)}${item.archived?" · Archivado":""}'),
            trailing:AppContextMenu<String>(tooltip:'Opciones de equipo de cardio',enabled:!_busy,
              onSelected:(value){
                if(value=='rename'){_editCardio(existing:item);}
                if(value=='archive'){_editCardio(existing:item,archive:!item.archived);}
              },
              itemBuilder:(_)=>[
                const PopupMenuItem(value:'rename',child:AppMenuLabel(icon:Icons.edit_outlined,label:'Renombrar equipo')),
                PopupMenuItem(value:'archive',child:AppMenuLabel(
                  icon:item.archived?Icons.unarchive_outlined:Icons.archive_outlined,
                  label:item.archived?'Reactivar equipo':'Archivar equipo')),
              ]),
          ),
        ])),
      ]));
  }
}
