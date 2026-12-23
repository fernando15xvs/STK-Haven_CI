import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/workout_set_record_status.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';

/// Presents recorded vs unperformed historical sets without inventing failure.
class ExerciseHistorySetRow extends StatelessWidget {
  final WorkoutSet set;
  final WeightUnit weightUnit;
  /// Only supply when the set has an explicitly recorded skip/failure action.
  /// A historical false `completed` value does NOT provide that evidence.
  final WorkoutSetOutcomeEvidence? recordedOutcome;
  final bool unilateral;
  final RecordedSeriesModality? modality;

  const ExerciseHistorySetRow({
    super.key,
    required this.set,
    required this.weightUnit,
    this.recordedOutcome,
    this.unilateral=false,
    this.modality,
  });

  String _sideText(WorkoutSide side){
    final weight=side==WorkoutSide.left?set.leftWeight:set.rightWeight;
    final reps=side==WorkoutSide.left?set.leftReps:set.rightReps;
    final rir=side==WorkoutSide.left?set.leftRir:set.rightRir;
    final label=side==WorkoutSide.left?set.leftResistanceLabel:set.rightResistanceLabel;
    return '${label!=null?'Ajuste $label':weight==null?'Sin carga registrada':FitnessFormatter.formatWeight(weight,weightUnit)} × ${reps==null?'Sin reps':reps} · RIR ${rir??'Sin registrar'}';
  }
  bool _hasSideResult(WorkoutSide side){
    final weight=side==WorkoutSide.left?set.leftWeight:set.rightWeight;
    final reps=side==WorkoutSide.left?set.leftReps:set.rightReps;
    final label=side==WorkoutSide.left?set.leftResistanceLabel:set.rightResistanceLabel;
    return set.completedForSide(side)&&reps!=null&&reps>0&&
        (label!=null||(weight!=null&&weight.isFinite&&weight>=0));
  }
  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final status = WorkoutSetRecordStatusPolicy.fromSet(
      set,
      recordedOutcome: recordedOutcome,
    );
    final bySide=modality==RecordedSeriesModality.unilateralBySide||
        (modality==null&&(set.hasDetailedSideData||set.leftOmitted||set.rightOmitted));
    if(bySide){
      return Padding(padding:const EdgeInsets.only(bottom:AppSpacing.sm),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        for(final side in WorkoutSide.values)...[
          Text('${side.label} · ${set.completedForSide(side)?'Completada':set.omittedForSide(side)?'Omitida':'Pendiente'}',style:AppTypography.labelMedium),
          Text(set.completedForSide(side)?_sideText(side):set.omittedForSide(side)?'Sin registro':'Sin carga registrada × Sin reps · RIR Sin registrar',
            style:AppTypography.bodyMedium.copyWith(color:_hasSideResult(side)?palette.primary:palette.textSecondary)),
        ],
        if(set.resolution==SeriesResolution.partial)Text('Serie parcial',style:AppTypography.labelMedium.copyWith(color:palette.textSecondary))
        else if(status==WorkoutSetRecordStatus.skipped||status==WorkoutSetRecordStatus.failed)Text(status.label,style:AppTypography.labelMedium.copyWith(color:status==WorkoutSetRecordStatus.failed?palette.error:palette.warning)),
        Divider(color:palette.decorativeCardBorder),
      ]));
    }
    final hasResult=set.completed&&set.reps>0&&(set.resistanceLabel!=null||(set.weight.isFinite&&set.weight>=0));
    final shared=modality==RecordedSeriesModality.unilateralShared||(modality==null&&unilateral);
    final value =
        '${set.resistanceLabel==null?FitnessFormatter.formatWeight(set.weight, weightUnit):'Ajuste ${set.resistanceLabel}'} × ${set.reps}';

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
      child: Row(
        children: [
          Flexible(
            child: Text(
              hasResult?(shared?'Compartido · $value':set.recordingMode!=null?'Bilateral · $value':value):(set.recordingMode!=null?'Bilateral · Sin registro':'Sin registro'),
              key: const ValueKey('history_set_value'),
              style: AppTypography.monoMedium.copyWith(
                color: hasResult
                    ? palette.primary
                    : palette.textSecondary,
                // A pending set was not necessarily attempted or failed.
                decoration: TextDecoration.none,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (status != WorkoutSetRecordStatus.completed) ...[
            const SizedBox(width: AppSpacing.xs),
            DecoratedBox(
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: AppRadius.sm_,
                border: Border.all(color: palette.decorativeCardBorder),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: AppSpacing.xxs,
                ),
                child: Text(
                  status.label,
                  key: ValueKey('history_set_status_${status.name}'),
                  style: AppTypography.labelMedium.copyWith(
                    color: switch (status) {
                      WorkoutSetRecordStatus.skipped => palette.warning,
                      WorkoutSetRecordStatus.failed => palette.error,
                      _ => palette.textSecondary,
                    },
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
