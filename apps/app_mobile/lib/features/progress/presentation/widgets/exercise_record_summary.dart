import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/progress/application/exercise_progress_calculator.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/metric_tile.dart';

/// Recorded evidence has an accent, missing evidence is neutral. This is not
/// a positive/negative assessment of the recorded result.
Color recordedValueColor(BuildContext context,bool available){
  final colors=AppColors.of(context);
  return available?colors.primary:colors.textSecondary;
}
String recordedExercisePair(ExerciseSessionPerformance session,WeightUnit unit){
  final weight=session.recordedWeight,reps=session.recordedReps;
  if(weight==null||reps==null)return 'Sin datos de carga y reps';
  if(weight==0)return 'Sin carga externa · $reps reps';
  return '${FitnessFormatter.formatWeight(weight,unit).replaceAll('.',',')} × $reps reps';
}

String recordedSidePair(RecordedSidePerformance? side,WeightUnit unit){
  if(side==null)return 'Sin datos';
  if(side.weight==0)return 'Sin carga externa · ${side.reps} reps';
  return '${FitnessFormatter.formatWeight(side.weight,unit).replaceAll('.',',')} × ${side.reps} reps';
}
class ExerciseSidePairs extends StatelessWidget {
  const ExerciseSidePairs({super.key,required this.session,required this.unit});
  final ExerciseSessionPerformance session;
  final WeightUnit unit;
  @override
  Widget build(BuildContext context)=>AppMetricGroup(minTileWidth:116,children:[
    for(final (label,data) in [('Izquierda',session.leftRecorded),('Derecha',session.rightRecorded)])
      CompactMetricValue(label:label,spokenLabel:label,value:recordedSidePair(data,unit),
        valueColor:recordedValueColor(context,data!=null)),
  ]);
}
class ExerciseRecordSummary extends StatelessWidget {
  const ExerciseRecordSummary({super.key,required this.name,required this.muscle,
    required this.session,required this.unit,required this.onTap});
  final String name,muscle;
  final ExerciseSessionPerformance session;
  final WeightUnit unit;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context),colors=AppColors.of(context);
    return PremiumCard(onTap:onTap,child:Column(
      crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(name,style:AppTypography.headlineSmall),
            SizedBox(height:ui.itemGap/2),
            Text('$muscle · ${AppDateText.short(session.date)}',style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
          ])),
          Icon(Icons.chevron_right_rounded,color:colors.textSecondary),
        ]),
        SizedBox(height:ui.itemGap),
        Text(session.usesLimitingSide?'Última sesión · Por lado':session.wasUnilateral?'Última sesión · Registro compartido':'Última sesión · Carga máxima',
          style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
        SizedBox(height:ui.itemGap/2),
        if(session.usesLimitingSide)ExerciseSidePairs(session:session,unit:unit)
        else Text(recordedExercisePair(session,unit),style:AppTypography.headlineSmall.copyWith(color:recordedValueColor(context,session.hasRecordedPair))),
      ]));
  }
}
