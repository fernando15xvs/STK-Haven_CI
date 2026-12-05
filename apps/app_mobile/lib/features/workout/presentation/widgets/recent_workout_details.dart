import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/workout_summary_snapshot.dart';
import 'package:core/features/workout/application/workout_set_record_status.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:core/core/utils/fitness_formatter.dart';

class RecentWorkoutDetails {
  const RecentWorkoutDetails._();
  static Future<void> show(BuildContext context,WorkoutSession session,WeightUnit unit) =>
    Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>_WorkoutDetailPage(session:session,unit:unit)));
}

class _WorkoutDetailPage extends StatelessWidget {
  const _WorkoutDetailPage({required this.session,required this.unit});
  final WorkoutSession session;
  final WeightUnit unit;
  @override
  Widget build(BuildContext context){
    final colors=AppColors.of(context),ui=AppUiTokens.of(context);
    final snapshot=WorkoutSummarySnapshot.fromSession(session);
    final mins=session.durationSeconds~/60;
    final duration=mins>=60?'${mins~/60} h ${mins%60} min':'$mins min';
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
              Wrap(spacing:ui.sectionGap,runSpacing:ui.itemGap,children:[
                Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text(duration,style:AppTypography.headlineMedium),const Text('Duración registrada')]),
                Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text('${snapshot.completedWorkingSets}/${snapshot.plannedWorkingSets}',style:AppTypography.headlineMedium),
                  const Text('Series efectivas')]),
              ]),
              if(session.notes.trim().isNotEmpty)...[
                SizedBox(height:ui.itemGap),Text('Nota de sesión',style:AppTypography.labelMedium),Text(session.notes)],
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
