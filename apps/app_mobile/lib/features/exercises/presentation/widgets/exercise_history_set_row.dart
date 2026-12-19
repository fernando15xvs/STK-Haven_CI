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

  const ExerciseHistorySetRow({
    super.key,
    required this.set,
    required this.weightUnit,
    this.recordedOutcome,
    this.unilateral=false,
  });

  String _sideText(WorkoutSide side){
    final weight=side==WorkoutSide.left?set.leftWeight:set.rightWeight;
    final reps=side==WorkoutSide.left?set.leftReps:set.rightReps;
    final rir=side==WorkoutSide.left?set.leftRir:set.rightRir;
    final label=side==WorkoutSide.left?set.leftResistanceLabel:set.rightResistanceLabel;
    return '${label!=null?'Ajuste $label':weight==null?'Sin carga registrada':FitnessFormatter.formatWeight(weight,weightUnit)} × ${reps==null?'Sin reps':reps} · RIR ${rir??'Sin registrar'}';
  }
  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final status = WorkoutSetRecordStatusPolicy.fromSet(
      set,
      recordedOutcome: recordedOutcome,
    );
    if(set.hasDetailedSideData){
      return Padding(padding:const EdgeInsets.only(bottom:AppSpacing.sm),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        for(final side in WorkoutSide.values)...[
          Text('${side.label} · ${set.completedForSide(side)?'Completada':'Pendiente'}',style:AppTypography.labelMedium),
          Text(_sideText(side),style:AppTypography.bodyMedium.copyWith(color:palette.textSecondary)),
        ],
        if(status==WorkoutSetRecordStatus.skipped||status==WorkoutSetRecordStatus.failed)Text(status.label,style:AppTypography.labelMedium.copyWith(color:status==WorkoutSetRecordStatus.failed?palette.error:palette.warning)),
        const Divider(),
      ]));
    }
    final value =
        '${set.resistanceLabel==null?FitnessFormatter.formatWeight(set.weight, weightUnit):'Ajuste ${set.resistanceLabel}'} × ${set.reps}';

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
      child: Row(
        children: [
          Flexible(
            child: Text(
              unilateral?'Compartido · $value':value,
              key: const ValueKey('history_set_value'),
              style: AppTypography.monoMedium.copyWith(
                color: set.completed
                    ? palette.textPrimary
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
