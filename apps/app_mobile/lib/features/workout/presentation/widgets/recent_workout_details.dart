import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/workout_summary_snapshot.dart';
import 'package:core/features/workout/application/workout_set_record_status.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/components/app_summary_metrics.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:core/core/utils/fitness_formatter.dart';

class RecentWorkoutDetails {
  const RecentWorkoutDetails._();
  static Future<void> show(BuildContext context,WorkoutSession session,WeightUnit unit,
      {Future<bool> Function(String)? onSaveNote}) =>
    Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>_WorkoutDetailPage(
      session:session,unit:unit,onSaveNote:onSaveNote)));
}

class _WorkoutDetailPage extends StatefulWidget {
  const _WorkoutDetailPage({required this.session,required this.unit,this.onSaveNote});
  final WorkoutSession session;
  final WeightUnit unit;
  final Future<bool> Function(String)? onSaveNote;
  @override
  State<_WorkoutDetailPage> createState()=>_WorkoutDetailPageState();
}

class _WorkoutDetailPageState extends State<_WorkoutDetailPage> {
  WorkoutSession get session=>widget.session;
  WeightUnit get unit=>widget.unit;
  late String _notes=session.notes;
  bool _editing=false;

  Future<void> _editNote() async {
    if(_editing||widget.onSaveNote==null)return;
    setState(()=>_editing=true);
    var draft=_notes;
    try {
      final saved=await showDialog<String>(context:context,barrierDismissible:false,
        builder:(ctx){
          var saving=false;
          String? error;
          return StatefulBuilder(builder:(ctx,refresh)=>PopScope(canPop:!saving,child:AlertDialog(
            scrollable:true,title:const Text('Editar nota del entrenamiento'),
            content:TextFormField(initialValue:draft,maxLines:4,maxLength:1000,
              enabled:!saving,onChanged:(value)=>draft=value,
              decoration:InputDecoration(labelText:'Nota de sesión',errorText:error)),
            actions:[
              TextButton(onPressed:saving?null:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
              FilledButton(onPressed:saving?null:()async{
                refresh((){saving=true;error=null;});
                try{
                  final ok=await widget.onSaveNote!(draft);
                  if(!ctx.mounted)return;
                  if(ok){Navigator.pop(ctx,draft.trim());return;}
                  refresh((){saving=false;error='El entrenamiento ya no existe.';});
                }catch(_){
                  if(ctx.mounted)refresh((){saving=false;error='No se pudo guardar. Reintenta.';});
                }
              },child:Text(saving?'Guardando…':'Guardar')),
            ],
          )));
        });
      if(mounted&&saved!=null)setState(()=>_notes=saved);
    }finally{if(mounted)setState(()=>_editing=false);}
  }

  @override
  Widget build(BuildContext context){
    final colors=AppColors.of(context),ui=AppUiTokens.of(context);
    final snapshot=WorkoutSummarySnapshot.fromSession(session);
    final mins=session.durationSeconds~/60;
    final duration=FitnessFormatter.formatDurationMinutes(mins);
    return Scaffold(appBar:AppBar(title:const Text('Detalle de entrenamiento')),
      body:SafeArea(top:false,bottom:false,child:ListView.builder(
        padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),
        itemCount:session.exercises.length+1,
        itemBuilder:(context,index){
          if(index==0)return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text(session.routineNameSnapshot.isEmpty?'Entrenamiento libre':session.routineNameSnapshot,style:AppTypography.headlineLarge),
            Text(AppDateText.full(session.finishedAt),style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
            SizedBox(height:ui.itemGap),
            PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text(snapshot.isComplete?'Sesión finalizada':'Registro de entrenamiento',style:AppTypography.labelMedium),
              SizedBox(height:ui.itemGap),
              AppSummaryMetrics(metrics:[
                AppSummaryMetric(icon:Icons.schedule,label:'Duración registrada',value:duration),
                AppSummaryMetric(icon:Icons.format_list_numbered,label:'Series efectivas',
                  value:'${snapshot.completedWorkingSets}/${snapshot.plannedWorkingSets}'),
              ]),
              if(_notes.trim().isNotEmpty)...[
                SizedBox(height:ui.itemGap),Text('Nota de sesión',style:AppTypography.labelMedium),Text(_notes)],
              if(widget.onSaveNote!=null)...[
                SizedBox(height:ui.itemGap),
                TextButton.icon(key:const ValueKey('train_edit_session_note'),onPressed:_editing?null:_editNote,
                  icon:const Icon(Icons.edit_outlined),label:const Text('Editar nota')),
              ],
            ])),
            SizedBox(height:ui.sectionGap),
            Text('Ejercicios (${session.exercises.length})',style:AppTypography.headlineSmall),
            if(session.exercises.isEmpty)const Text('No hay ejercicios registrados.'),
            SizedBox(height:ui.itemGap),
          ]);
          final exercise=session.exercises[index-1];
          return Padding(padding:EdgeInsets.only(bottom:ui.itemGap),child:PremiumCard(
            padding:EdgeInsets.zero,child:_ExerciseDetail(exercise:exercise,unit:unit,
              key:PageStorageKey('detail_${session.id}_$index'))));
        })));
  }
}

class _ExerciseDetail extends StatelessWidget{
  const _ExerciseDetail({super.key,required this.exercise,required this.unit});
  final WorkoutExercise exercise;
  final WeightUnit unit;
  String status(WorkoutSet set){
    final state=WorkoutSetRecordStatusPolicy.fromSet(set);
    return state==WorkoutSetRecordStatus.pending&&(set.leftCompleted||set.rightCompleted)?'Parcial':state.label;
  }
  @override
  Widget build(BuildContext context){
    final colors=AppColors.of(context),ui=AppUiTokens.of(context);
    final working=exercise.sets.where((s)=>s.setType==WorkoutSetType.working).toList();
    final done=working.where((s)=>s.completed).length;
    final outline = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ui.cardRadius));
    return ExpansionTile(key:PageStorageKey('sets_${exercise.instanceId}'),
      // PremiumCard owns the border. ExpansionTile must not paint its default
      // full-width top/bottom border when expanded.
      shape: outline,
      collapsedShape: outline,
      clipBehavior: Clip.antiAlias,
      iconColor: colors.primary,
      collapsedIconColor: colors.textSecondary,
      tilePadding:EdgeInsets.symmetric(horizontal:ui.compactPadding),
      childrenPadding:EdgeInsets.fromLTRB(ui.compactPadding,0,ui.compactPadding,ui.compactPadding),
      leading:Icon(working.isNotEmpty&&done==working.length?Icons.check_circle_outline:Icons.list_alt,
        color:working.isNotEmpty&&done==working.length?colors.primary:colors.textSecondary),
      title:Text(exercise.exerciseNameSnapshot,style:AppTypography.bodyMedium),
      subtitle:Text('$done/${working.length} series efectivas',style:AppTypography.bodySmall),
      children:[
        for(final (i,set) in exercise.sets.indexed) ...[
          Divider(height:1, color:colors.surfaceBorder),
          Padding(padding:EdgeInsets.symmetric(vertical:AppSpacing.sm),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Wrap(alignment:WrapAlignment.spaceBetween,spacing:AppSpacing.sm,children:[
              Text('${i+1} · ${set.setType.label}',style:AppTypography.labelMedium),
              Text(status(set),style:AppTypography.bodySmall.copyWith(color:set.completed?colors.primary:colors.textSecondary))]),
            if(set.completed||set.leftCompleted||set.rightCompleted)
              Text(FitnessFormatter.formatRecordedSet(set,unit),style:AppTypography.bodyMedium)
            else const Text('Sin resultado completado'),
          ])),
        ],
        if(exercise.notes.trim().isNotEmpty)Text(exercise.notes),
      ]);
  }
}
