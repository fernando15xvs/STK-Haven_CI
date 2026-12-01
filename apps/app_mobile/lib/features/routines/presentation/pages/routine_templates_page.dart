import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/domain/models/routine_template.dart';
import 'package:core/features/routines/application/routine_template_service.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/app_search_field.dart';
import 'package:gym_tracker/features/programs/presentation/pages/training_programs_page.dart';

/// One catalog, two template types. Existing program-template route is
/// retained as an embedded view so creation rules never fork.
class RoutineTemplatesPage extends ConsumerStatefulWidget {
  const RoutineTemplatesPage({super.key, this.initialPrograms = false});
  final bool initialPrograms;
  @override
  ConsumerState<RoutineTemplatesPage> createState()=>_RoutineTemplatesPageState();
}

class _RoutineTemplatesPageState extends ConsumerState<RoutineTemplatesPage> {
  String _level='Todos';
  bool _creating=false;
  late bool _programs;
  final _search=TextEditingController();

  @override
  void initState(){super.initState();_programs=widget.initialPrograms;}
  @override
  void dispose(){_search.dispose();super.dispose();}

  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    final templates=ref.watch(routineTemplateServiceProvider).templates;
    final query=_search.text.trim().toLowerCase();
    final visible=templates.where((t)=>(_level=='Todos'||t.level==_level)&&
        '${t.name} ${t.sourceProgramName} ${t.description}'.toLowerCase().contains(query)).toList();
    return Scaffold(
      appBar:AppBar(title:const Text('Plantillas')),
      body:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Padding(padding:ui.pageInsets(top:AppSpacing.xs,bottom:ui.itemGap),
          child:SegmentedButton<bool>(segments:const [
            ButtonSegment(value:false,label:Text('Rutinas')),
            ButtonSegment(value:true,label:Text('Programas')),
          ],selected:{_programs},onSelectionChanged:_creating?null:(value)=>setState(()=>_programs=value.single))),
        Expanded(child:_programs?const TrainingProgramsPage(templatesOnly:true,embedded:true):
          ListView(
            keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
            padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets(top:0,bottom:ui.sectionGap)),
            children:[
              AppSearchField(controller:_search,hint:'Buscar plantilla',onChanged:(_)=>setState((){})),
              SizedBox(height:ui.itemGap),
              SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(children:[
                for(final level in ['Todos','Principiante','Intermedio','Avanzado'])
                  Padding(padding:const EdgeInsets.only(right:AppSpacing.xs),child:ChoiceChip(
                    label:Text(level),selected:_level==level,onSelected:(_)=>setState(()=>_level=level))),
              ])),
              SizedBox(height:ui.sectionGap),
              if(visible.isEmpty)const Text('No hay plantillas con estos filtros.',textAlign:TextAlign.center),
              for(final template in visible)
                Padding(padding:EdgeInsets.only(bottom:ui.itemGap),child:PremiumCard(
                  padding:ui.compactCardInsets,
                  onTap:_creating?null:()=>_preview(template),
                  child:Row(children:[
                    Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      Text(template.name,style:AppTypography.headlineMedium),
                      Text('${template.level} · ${template.exerciseCount} ejercicios',
                        style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
                      Text(template.sourceProgramName,style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
                    ])),
                    const Icon(Icons.chevron_right),
                  ]),
                )),
            ],
          )),
      ]),
    );
  }

  Future<void> _preview(RoutineTemplate template) async {
    if(_creating)return;
    setState(()=>_creating=true);
    try{
      final names={for(final e in ref.read(exerciseListProvider))e.id:e.name};
      final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        scrollable:true,title:Text(template.name),
        content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(template.description),
          const SizedBox(height:AppSpacing.md),
          for(final exercise in template.exercises)ListTile(dense:true,contentPadding:EdgeInsets.zero,
            title:Text(names[exercise.exerciseId]??'Ejercicio no disponible'),
            subtitle:Text('${exercise.targetSets} series · ${exercise.targetRepsMin}–${exercise.targetRepsMax} reps')),
          const Text('Se creará una rutina editable. Los días sugeridos no modifican tu programa.'),
        ]),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Usar plantilla'))],
      ));
      if(confirmed!=true||!mounted)return;
      final routine=await ref.read(routineTemplateServiceProvider).createFromTemplate(template);
      if(!mounted)return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Se creó “${routine.name}”.')));
      Navigator.of(context).pop(routine);
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo crear la rutina.')));
    }finally{if(mounted)setState(()=>_creating=false);}
  }
}
