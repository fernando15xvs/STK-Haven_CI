import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:core/core/constants/curated_exercise_catalog.dart';
import 'package:core/core/constants/muscle_taxonomy_v1.dart';
import 'package:core/features/exercises/application/exercise_library_filter.dart';
import 'muscle_hierarchy_picker.dart';

export 'package:core/features/exercises/application/exercise_library_filter.dart'
    show AdvancedExerciseFilterSelection;

class AdvancedExerciseFilterSheet extends StatefulWidget {
  const AdvancedExerciseFilterSheet({super.key,required this.initialSelection,this.equipmentOptions});
  final AdvancedExerciseFilterSelection initialSelection;
  final List<String>? equipmentOptions;
  @override
  State<AdvancedExerciseFilterSheet> createState()=>_AdvancedExerciseFilterSheetState();
}
class _AdvancedExerciseFilterSheetState extends State<AdvancedExerciseFilterSheet> {
  late ExerciseMovementCategory? _movement;
  late ExerciseMechanics? _mechanics;
  late String _difficulty,_equipment,_muscle;
  late bool _bodyweightOnly,_customOnly,_includeSecondary;
  late ExerciseLateralityFilter _laterality;
  String? _anatomyId;
  bool _advancedOpen=false;
  bool get _unified=>widget.equipmentOptions!=null;
  bool get _hasTarget=>_anatomyId!=null||_muscle!=ExerciseLibraryFilter.allOption;
  @override
  void initState(){
    super.initState();
    _load(widget.initialSelection);
    _advancedOpen=!_unified;
  }
  void _load(AdvancedExerciseFilterSelection value){
    final selection=_unified?value.normalized(widget.equipmentOptions!):value;
    _movement=selection.movementCategory;_mechanics=selection.mechanics;
    _difficulty=selection.difficulty;_bodyweightOnly=selection.bodyweightOnly;
    _equipment=selection.equipment;_laterality=selection.laterality;
    _anatomyId=selection.anatomyId;_muscle=selection.muscle;
    _customOnly=selection.customOnly;_includeSecondary=selection.includeSecondary&&_hasTarget;
  }
  Future<void> _chooseAnatomy()async{
    final result=await MuscleHierarchyPicker.show(context,selectedAnatomyId:_anatomyId,selectedMuscle:_muscle);
    if(!mounted||result==null)return;
    setState((){
      if(result.startsWith('group:')){
        _muscle=result.substring(6);_anatomyId=null;
      }else{
        _muscle=ExerciseLibraryFilter.allOption;_anatomyId=result.isEmpty?null:result;
      }
      if(!_hasTarget)_includeSecondary=false;
    });
  }
  AdvancedExerciseFilterSelection get _selection=>AdvancedExerciseFilterSelection(
    muscle:_muscle,equipment:_equipment,laterality:_laterality,anatomyId:_anatomyId,
    movementCategory:_movement,mechanics:_mechanics,difficulty:_difficulty,
    bodyweightOnly:!_unified&&_bodyweightOnly,customOnly:_customOnly,includeSecondary:_hasTarget&&_includeSecondary);
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context),colors=AppColors.of(context);
    final advancedCount=(_movement==null?0:1)+(_mechanics==null?0:1)+
      (_difficulty==ExerciseLibraryFilter.allOption?0:1)+(!_unified&&_bodyweightOnly?1:0);
    final advancedFields=<Widget>[
      AppFilterField<ExerciseMovementCategory?>(key:const Key('facet_movement'),compact:true,label:'Patrón de movimiento',
        value:_movement,options:[const DropdownMenuItem(value:null,child:Text('Todos los patrones')),
          for(final item in ExerciseMovementCategory.values)DropdownMenuItem(value:item,child:Text(item.labelEs,overflow:TextOverflow.ellipsis))],
        onChanged:(v)=>setState(()=>_movement=v)),
      AppFilterField<ExerciseMechanics?>(key:const Key('facet_mechanics'),compact:true,label:'Tipo de trabajo',
        value:_mechanics,options:[const DropdownMenuItem(value:null,child:Text('Todos los tipos')),
          for(final item in ExerciseMechanics.values)DropdownMenuItem(value:item,child:Text(item.labelEs))],
        onChanged:(v)=>setState(()=>_mechanics=v)),
      AppFilterField<String>(key:const Key('facet_difficulty'),compact:true,label:'Nivel técnico orientativo',
        value:_difficulty,options:[const DropdownMenuItem(value:ExerciseLibraryFilter.allOption,child:Text('Todos los niveles')),
          for(final level in ['Principiante','Intermedio','Avanzado']) DropdownMenuItem(value:level,child:Text(level))],
        onChanged:(v)=>setState(()=>_difficulty=v??ExerciseLibraryFilter.allOption)),
      if(!_unified)AppFilterToggle(key:const Key('facet_bodyweight'),title:'Solo ejercicios con peso corporal',
        subtitle:'Sin pesas, máquinas ni bandas',value:_bodyweightOnly,onChanged:(v)=>setState(()=>_bodyweightOnly=v)),
      Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Icon(Icons.info_outline,size:18,color:colors.textSecondary),SizedBox(width:ui.itemGap/2),
        Expanded(child:Text('La clasificación es orientativa. Los filtros avanzados excluyen ejercicios sin esos datos.',
          style:AppTypography.bodySmall.copyWith(color:colors.textSecondary))),
      ]),
    ];
    return AppFilterSheet(title:_unified?'Filtros':'Filtros avanzados',activeCount:_selection.activeCount,
      resetKey:const Key('facet_clear'),applyKey:const Key('facet_apply'),resetEnabled:_selection.activeCount>0,
      applyLabel:_unified?'Ver ejercicios':'Aplicar filtros',
      onReset:()=>setState(()=>_load(const AdvancedExerciseFilterSelection())),
      onApply:()=>Navigator.pop(context,_selection),
      content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(_unified)...[
          AppFilterSection(title:'Ejercicios',children:[
            AppFilterField<String>(key:const Key('library_equipment'),compact:true,label:'Equipo',value:_equipment,
              options:[for(final item in widget.equipmentOptions!)DropdownMenuItem(value:item,child:Text(item,overflow:TextOverflow.ellipsis))],
              onChanged:(v)=>setState(()=>_equipment=v??ExerciseLibraryFilter.allOption)),
            AppFilterField<ExerciseLateralityFilter>(key:const Key('library_laterality'),compact:true,label:'Ejecución',value:_laterality,
              options:const [DropdownMenuItem(value:ExerciseLateralityFilter.all,child:Text('Todas')),
                DropdownMenuItem(value:ExerciseLateralityFilter.unilateral,child:Text('Unilateral')),
                DropdownMenuItem(value:ExerciseLateralityFilter.bilateral,child:Text('Bilateral')),
                DropdownMenuItem(value:ExerciseLateralityFilter.unspecified,child:Text('No especificada'))],
              onChanged:(v)=>setState(()=>_laterality=v??ExerciseLateralityFilter.all)),
            ListTile(key:const Key('anatomy_picker_open'),contentPadding:EdgeInsets.zero,
              title:const Text('Músculo o región'),subtitle:Text(_anatomyId==null?_muscle:MuscleTaxonomyV1.byId[_anatomyId]?.labelEs??'Todos'),
              trailing:const Icon(Icons.chevron_right),onTap:_chooseAnatomy),
            if(_hasTarget)TextButton(key:const Key('anatomy_picker_reset'),onPressed:()=>setState((){
              _anatomyId=null;_muscle=ExerciseLibraryFilter.allOption;_includeSecondary=false;
            }),child:const Text('Quitar filtro muscular')),
          ]),
          SizedBox(height:ui.itemGap),
          AppFilterSection(title:'Opciones',children:[
            AppFilterToggle(title:'Incluir músculos secundarios',subtitle:_hasTarget?null:'Selecciona primero un músculo',
              value:_includeSecondary,onChanged:_hasTarget?(v)=>setState(()=>_includeSecondary=v):null),
            AppFilterToggle(key:const Key('facet_custom'),title:'Solo personalizados',value:_customOnly,onChanged:(v)=>setState(()=>_customOnly=v)),
          ]),
          SizedBox(height:ui.itemGap),
          AppFilterSection(title:'Filtros avanzados',subtitle:'Patrón, tipo de trabajo y nivel',activeCount:advancedCount,
            expanded:_advancedOpen,onToggle:()=>setState(()=>_advancedOpen=!_advancedOpen),children:advancedFields),
        ]else ...advancedFields,
      ]));
  }
}
