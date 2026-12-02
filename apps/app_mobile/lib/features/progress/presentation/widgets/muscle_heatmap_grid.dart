import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:gym_tracker/core/theme/components/metric_tile.dart';
import 'package:core/features/progress/application/muscle_balance_calculator.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/compact_progress_period_selector.dart';

/// Kept under the historical name for navigation/backup compatibility.
/// All muscle analytics now live in this single Balance Muscular tab.
class MuscleHeatmapGrid extends ConsumerStatefulWidget {
  const MuscleHeatmapGrid({super.key,this.onOpenTraining});
  final VoidCallback? onOpenTraining;

  @override
  ConsumerState<MuscleHeatmapGrid> createState() => _MuscleHeatmapGridState();
}

class _MuscleHeatmapGridState extends ConsumerState<MuscleHeatmapGrid> {
  bool _showIndirect = false;
  bool _showInactive = false;

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(workoutHistoryProvider);
    final exercises = ref.watch(exerciseListProvider);
    final period = ref.watch(timeFilterProvider);
    final now = ref.watch(progressObservationClockProvider);
    final hasHistory=history.any((s)=>isRecordedTrainingActivityAsOf(s,now));
    if(!hasHistory){
      return ListView(padding:AppUiTokens.of(context).pageInsets(),children:[
        AppEmptyState(key:const ValueKey('progress_muscles_empty'),icon:Icons.accessibility_new,
          title:'Conoce tu balance muscular',description:'Descubre cómo distribuyes el trabajo entre tus grupos musculares.',
          actionLabel:'Ir a Entrenar',onAction:widget.onOpenTraining,
          features:const ['Series directas','Trabajo indirecto','Frecuencia muscular']),
      ]);
    }
    final report = MuscleBalanceCalculator.calculate(
      history: history,
      exercises: exercises,
      from: period.startDateAt(now),
      now: now,
    );

    final activeGroups = report.groups.where((g) => g.directSets > 0).toList();
    final inactiveGroups = report.groups.where((g) => g.directSets == 0).toList();
    final colors = AppColors.of(context);
    final maxSets = report.groups.fold<int>(
      0, (highest, group) => group.directSets > highest
          ? group.directSets : highest,
    );

    return ListView(
      padding: SecondaryScreenInsets.scrollPadding(context,AppUiTokens.of(context).pageInsets()),
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Balance muscular', style: AppTypography.headlineLarge),
              const SizedBox(height: 4),
              Text('Series efectivas por grupo',
                style: AppTypography.bodyMedium.copyWith(
                  color: colors.textSecondary)),
            ],
          )),
          const SizedBox(width: 8),
          const KeyedSubtree(
            key: ValueKey('muscle_shared_period'),
            child: CompactProgressPeriodSelector(),
          ),
        ]),
        const SizedBox(height: AppSpacing.md),
        if(!report.hasRecordedWork) AppEmptyState(icon:Icons.calendar_today_outlined,title:'Sin series efectivas en este período',description:'Selecciona otro período para consultar el trabajo registrado.') else ...[
        _SummaryCard(
          total: report.totalDirectSets,
          active: activeGroups.length,
          inactive: inactiveGroups.length,
        ),
        if (report.groups.any((group) =>
            group.canonicalGroupId == null &&
            (group.directSets > 0 || group.estimatedSecondarySets > 0))) ...[
          SizedBox(height:AppUiTokens.of(context).itemGap),
          PremiumCard(padding:AppUiTokens.of(context).compactCardInsets,child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Icon(Icons.info_outline,color:colors.textSecondary),
            SizedBox(width:AppUiTokens.of(context).itemGap),
            const Expanded(child:Text('Hay etiquetas antiguas por clasificar. Se muestran por separado '
              'sin asignarlas a un músculo específico ni alterar tus registros.')),
          ])),
        ],
        SizedBox(height:AppUiTokens.of(context).itemGap),
        SwitchListTile.adaptive(
          key:const ValueKey('muscle_indirect_toggle'),
          contentPadding:EdgeInsets.zero,
          title:const Text('Mostrar trabajo indirecto'),
          value:_showIndirect,onChanged:(value)=>setState(()=>_showIndirect=value),
          secondary:Tooltip(message:'Estimación: 0,5 por serie secundaria. Los registros antiguos sin clasificación secundaria usan el catálogo actual. No se suma al trabajo directo.',child:Icon(Icons.info_outline,color:colors.textSecondary)),
        ),
        Text('Barras relativas al grupo más trabajado; no son objetivos.',style:AppTypography.bodySmall),
        SizedBox(height:AppUiTokens.of(context).itemGap),
        Row(children: [
          Expanded(child: Text('Grupos trabajados',
            style: AppTypography.headlineMedium)),
          Text('${activeGroups.length}',
            style: AppTypography.monoMedium.copyWith(
              color: colors.primary)),
        ]),
        const SizedBox(height: 9),
        if (report.groups.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text(
              'No hay grupos musculares identificados. '
              'Añade ejercicios para construir tu balance.',
              textAlign: TextAlign.center)))
        else ...[
          for (final muscle in activeGroups)
            Padding(
              padding: EdgeInsets.only(bottom: AppUiTokens.of(context).itemGap),
              child: _MuscleCard(
                key: ValueKey('muscle_${muscle.name.toLowerCase()}'),
                muscle: muscle,
                maxSets: maxSets,
                showIndirect: _showIndirect,
                recentWeekStart:report.recentWeekStart,previousWeekStart:report.previousWeekStart)),
          if (inactiveGroups.isNotEmpty) ...[
            OutlinedButton.icon(
              key: const ValueKey('muscle_inactive_toggle'),
              onPressed: () => setState(() => _showInactive = !_showInactive),
              icon: Icon(_showInactive
                ? Icons.expand_less : Icons.expand_more),
              label: Text(_showInactive
                ? 'Ocultar grupos sin trabajo directo (${inactiveGroups.length})'
                : 'Ver grupos sin trabajo directo (${inactiveGroups.length})'),
            ),
            if (_showInactive) ...[
              const SizedBox(height: 8),
              for (final muscle in inactiveGroups)
                Padding(
                  padding: EdgeInsets.only(bottom: AppUiTokens.of(context).itemGap),
                  child: _MuscleCard(
                    key: ValueKey('muscle_${muscle.name.toLowerCase()}'),
                    muscle: muscle,
                    maxSets: maxSets,
                    showIndirect: _showIndirect,
                    recentWeekStart:report.recentWeekStart,previousWeekStart:report.previousWeekStart)),
            ],
          ],
        ],
        if (report.sessionsWithComparablePlan > 0) ...[
          const SizedBox(height: 9),
          const Text(
            'Realizadas / registradas: compara series efectivas con las '
            'series guardadas en cada sesión, incluidas las pendientes. '
            'No reconstruye el plan original ni incluye sesiones no iniciadas.',
          ),
        ],
        ],
      ],
    );
  }
}

/// Three independent measurements; reflow rather than squeeze oversized
/// numbers into rigid third-width slots on 320px / accessible text sizes.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.total, required this.active, required this.inactive,
  });
  final int total;
  final int active;
  final int inactive;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.textScalerOf(context).scale(14)/14).clamp(1.0,2.0);
    final longest = [total,active,inactive].map((v)=>v.toString().length)
      .reduce((a,b)=>a>b?a:b);
    final minimum=(84.0+(longest>4?(longest-4)*13.0:0))*scale;
    return PremiumCard(
      key: const ValueKey('muscle_summary'),
      padding: AppUiTokens.of(context).compactCardInsets,
      child: LayoutBuilder(builder:(context,constraints){
        final gap=AppSpacing.xs.toDouble();
        // Prefer three equal columns or three complete rows, never 2+1.
        final horizontal=constraints.maxWidth>=minimum*3+gap*2;
        final width=horizontal?(constraints.maxWidth-gap*2)/3-0.1:constraints.maxWidth;
        return Wrap(spacing:gap,runSpacing:AppSpacing.sm,children:[
          SizedBox(key:const ValueKey('muscle_summary_direct'),width:width,
            child:_Metric(label:'Series directas',value:'$total')),
          SizedBox(key:const ValueKey('muscle_summary_active'),width:width,
            child:_Metric(label:'Trabajados',value:'$active')),
          SizedBox(key:const ValueKey('muscle_summary_inactive'),width:width,
            child:_Metric(label:'Sin trabajo directo',value:'$inactive')),
        ]);
      }),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value,
});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    return CompactMetricValue(label:label,spokenLabel:label,value:value);
  }
}

class _MuscleCard extends StatelessWidget {
  const _MuscleCard({
    super.key, required this.muscle, required this.maxSets,
    required this.showIndirect,required this.recentWeekStart,required this.previousWeekStart,
  });
  final MuscleBalanceItem muscle;
  final int maxSets;
  final bool showIndirect;
  final DateTime recentWeekStart,previousWeekStart;

  String _date(DateTime? value) => value == null
      ? 'Sin registros'
      : DateFormat('dd/MM/yyyy').format(value.toLocal());

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final contribution = muscle.directExerciseSets.entries.toList()
      ..sort((a, b) {
        final count=b.value.compareTo(a.value);
        return count==0?a.key.toLowerCase().compareTo(b.key.toLowerCase()):count;
      });
    final unclassified = muscle.canonicalGroupId == null;
    return PremiumCard(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        key: ValueKey('muscle_details_${muscle.name.toLowerCase()}'),
        shape:const Border(),collapsedShape:const Border(),
        tilePadding: AppUiTokens.of(context).compactCardInsets,
        childrenPadding: AppUiTokens.of(context).pageInsets(top:0,
          bottom:AppUiTokens.of(context).cardPadding).copyWith(
            left:AppUiTokens.of(context).cardPadding,right:AppUiTokens.of(context).cardPadding),
        iconColor: colors.primary,
        collapsedIconColor: colors.textSecondary,
        title: Row(children: [
          Expanded(child: Text(
            unclassified ? '${muscle.name} · por clasificar' : muscle.name,
            maxLines: 2,
            style: AppTypography.headlineSmall.copyWith(
              color: colors.textPrimary))),
          const SizedBox(width: 7),
          Text('${muscle.directSets}',
            style: AppTypography.monoLarge.copyWith(
              color: muscle.directSets == 0
                ? colors.textSecondary : colors.primary)),
          const SizedBox(width: 4),
          Text('series', style: AppTypography.bodySmall.copyWith(
            color: colors.textSecondary)),
        ]),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(
                value: maxSets <= 0 ? 0 : muscle.directSets / maxSets,
                minHeight: 6,
                backgroundColor: colors.primary.withValues(alpha: 0.11),
                valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                borderRadius: BorderRadius.circular(6),
              ),
              const SizedBox(height: 7),
              Text('${muscle.trainingDays} días con actividad',
                style: AppTypography.bodySmall.copyWith(
                  color: colors.textSecondary)),
              if (showIndirect && muscle.estimatedSecondarySets > 0) ...[
                const SizedBox(height: 4),
                Text('Indirecto estimado: '
                  '${muscle.estimatedSecondarySets.toStringAsFixed(1).replaceAll('.', ',')} '
                  'series equivalentes (separado)',
                  style: AppTypography.bodySmall.copyWith(
                    color: colors.textSecondary)),
              ],
            ],
          ),
        ),
        children: [
          Divider(height: 14, color: colors.surfaceBorder),
          if (unclassified) ...[
            const _MuscleDetailRow(
              label: 'Clasificación',
              value: 'Etiqueta histórica sin equivalencia segura'),
            const SizedBox(height: 10),
          ],
          _MuscleDetailRow(
            label: 'Último trabajo',
            value: _date(muscle.lastTrainedAt)),
          const SizedBox(height: 9),
          Semantics(
            label:'Semana anterior desde el ${DateFormat('dd/MM/yyyy').format(previousWeekStart)}. Semana reciente desde el ${DateFormat('dd/MM/yyyy').format(recentWeekStart)}.',
            child:ExcludeSemantics(child:Text('${DateFormat('dd/MM').format(previousWeekStart)} → ${DateFormat('dd/MM').format(recentWeekStart)}',
              key:ValueKey('muscle_week_comparison_${muscle.name.toLowerCase()}'),
              style:AppTypography.labelMedium.copyWith(color:colors.textSecondary),softWrap:true)),
          ),
          _MuscleDetailRow(
            label: 'Semanas completas',
            value: '${muscle.previousFullWeekSets}'
              ' → ${muscle.recentFullWeekSets} series'),
          const SizedBox(height: 6),
          _MuscleDetailRow(
            label: 'Frecuencia',
            value: '${muscle.previousFullWeekDays}'
              ' → ${muscle.recentFullWeekDays} días/sem.'),
          if (muscle.plannedSetsInPerformedSessions != null) ...[
            const SizedBox(height: 10),
            _MuscleDetailRow(
              label: 'Realizadas / registradas',
              value: '${muscle.completedSetsInPlannedExercises}'
                '/${muscle.plannedSetsInPerformedSessions} series'),
          ],
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Ejercicios que aportaron trabajo directo',
              style: AppTypography.labelLarge.copyWith(
                color: colors.textPrimary)),
          ),
          const SizedBox(height: 6),
          if (contribution.isEmpty)
            Align(alignment: Alignment.centerLeft,
              child: Text('Ninguno en este período.',
                style: AppTypography.bodySmall.copyWith(
                  color: colors.textSecondary)))
          else
            for (final item in contribution)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  Expanded(child: Text(item.key,
                    style: AppTypography.bodyMedium.copyWith(
                      color: colors.textPrimary))),
                  const SizedBox(width: 10),
                  Text('${item.value} series',
                    style: AppTypography.bodySmall.copyWith(
                      color: colors.textSecondary)),
                ]),
              ),
        ],
      ),
    );
  }
}

class _MuscleDetailRow extends StatelessWidget {
  const _MuscleDetailRow({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Text(label,
        style: AppTypography.bodySmall.copyWith(
          color: colors.textSecondary))),
      const SizedBox(width: 10),
      Flexible(child: Text(value, textAlign: TextAlign.end,
        style: AppTypography.bodySmall.copyWith(
          color: colors.textPrimary, fontWeight: FontWeight.w600))),
    ]);
  }
}
