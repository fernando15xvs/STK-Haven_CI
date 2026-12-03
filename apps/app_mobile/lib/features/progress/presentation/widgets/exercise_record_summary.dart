import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/progress/application/exercise_progress_calculator.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';

String recordedExercisePair(ExerciseSessionPerformance session,WeightUnit unit){
  final weight=session.recordedWeight,reps=session.recordedReps;
  if(weight==null||reps==null)return 'Sin datos de carga y reps';
  if(weight==0)return 'Sin carga externa · $reps reps';
  return '${FitnessFormatter.formatWeight(weight,unit).replaceAll('.',',')} × $reps reps';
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
        const Divider(height:1),
        SizedBox(height:ui.itemGap),
        Text(session.usesLimitingSide?'Última sesión · Referencia por lado':'Última sesión · Carga máxima',
          style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
        SizedBox(height:ui.itemGap/2),
        Text(recordedExercisePair(session,unit),style:AppTypography.headlineSmall),
      ]));
  }
}
