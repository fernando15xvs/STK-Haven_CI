import 'package:gym_tracker/core/theme/components/app_section_header.dart';
import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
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
  const MuscleHeatmapGrid({super.key,this.onOpenTraining,this.onOpenExercise});
  final VoidCallback? onOpenTraining;
  final ValueChanged<MuscleExerciseContribution>? onOpenExercise;

  @override
  ConsumerState<MuscleHeatmapGrid> createState() => _MuscleHeatmapGridState();
}

class _MuscleHeatmapGridState extends ConsumerState<MuscleHeatmapGrid> {
  bool _showIndirect = false;
  bool _showInactive = false;

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(workoutHistoryProvider);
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
    final report = ref.watch(muscleBalanceReportProvider);

    final canonical=report.classifiedGroups;
    final activeGroups=canonical.where((g)=>g.directSets>0).toList();
    final inactiveGroups=canonical.where((g)=>g.directSets==0).toList();
    final indirectOnly=inactiveGroups.where((g)=>g.estimatedSecondarySets>0).toList();
    final remainingInactive=inactiveGroups.where((g)=>!_showIndirect||g.estimatedSecondarySets==0).toList();
    final unclassified=report.unclassifiedRecordedGroups.where((g)=>g.directSets>0||_showIndirect).toList();
    final colors = AppColors.of(context);
    final maxSets = canonical.fold<int>(
      0, (highest, group) => group.directSets > highest
          ? group.directSets : highest,
    );

    Widget groupCard(MuscleBalanceItem muscle)=>Padding(
      key:ValueKey('muscle_row_${muscle.name.toLowerCase()}'),
      padding:EdgeInsets.only(bottom:AppUiTokens.of(context).itemGap),
      child:_MuscleCard(key:ValueKey('muscle_${muscle.name.toLowerCase()}'),muscle:muscle,maxSets:maxSets,
        showIndirect:_showIndirect,recentWeekStart:report.recentWeekStart,previousWeekStart:report.previousWeekStart,
        onOpenExercise:widget.onOpenExercise));
    return ListView(
      padding: SecondaryScreenInsets.scrollPadding(context,AppUiTokens.of(context).pageInsets()),
      children: [
        const AppSectionHeader(
          title: 'Balance muscular',
          subtitle: 'Series efectivas por grupo',
          trailing: KeyedSubtree(
            key: ValueKey('muscle_shared_period'),
            child: CompactProgressPeriodSelector(),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if(!report.hasRecordedWork) AppEmptyState(icon:Icons.calendar_today_outlined,title:'Sin series efectivas en este período',description:'Selecciona otro período para consultar el trabajo registrado.') else ...[
        _SummaryCard(
          total: report.totalDirectSets,
          active: activeGroups.length,
          inactive: inactiveGroups.length,
        ),
        if(report.unclassifiedDirectSets>0)...[
          SizedBox(height:AppUiTokens.of(context).itemGap),
          Text('${report.classifiedDirectSets} ${report.classifiedDirectSets==1?'serie clasificada':'series clasificadas'} · ${report.unclassifiedDirectSets} por clasificar',
            key:const ValueKey('muscle_classification_totals'),style:AppTypography.bodySmall),
        ],
        SizedBox(height:AppUiTokens.of(context).itemGap),
        PremiumCard(padding:EdgeInsets.zero,child:ExpansionTile(
          key:const ValueKey('muscle_classification_info'),shape:const Border(),collapsedShape:const Border(),
          title:const Text('Sobre la clasificación muscular'),leading:Icon(Icons.info_outline,color:colors.textSecondary),
          childrenPadding:AppUiTokens.of(context).compactCardInsets,
          children:const [Text('Cada serie directa pertenece a una sola categoría. Las etiquetas ambiguas se conservan sin inferir anatomía. Los contadores de grupos incluyen únicamente categorías reconocidas. El trabajo indirecto es una estimación separada.')],
        )),
        SizedBox(height:AppUiTokens.of(context).itemGap),
        SwitchListTile.adaptive(
          key:const ValueKey('muscle_indirect_toggle'),
          contentPadding:EdgeInsets.zero,
          title:const Text('Mostrar trabajo indirecto'),
          value:_showIndirect,onChanged:(value)=>setState(()=>_showIndirect=value),
          secondary:Tooltip(message:'Estimación: 0,5 por serie secundaria. Los registros antiguos sin clasificación secundaria usan el catálogo actual. No se suma al trabajo directo.',child:Icon(Icons.info_outline,color:colors.textSecondary)),
        ),
        if(activeGroups.isNotEmpty)Text('Barras relativas al grupo con más series directas registradas; no son objetivos.',style:AppTypography.bodySmall),
        SizedBox(height:AppUiTokens.of(context).itemGap),
        Text('Grupos trabajados',style:AppTypography.headlineSmall),
        SizedBox(height:AppUiTokens.of(context).itemGap),
        if(activeGroups.isEmpty)const Text('Sin series directas clasificadas en este período.'),
        for(final muscle in activeGroups)groupCard(muscle),
        if(_showIndirect&&indirectOnly.isNotEmpty)...[
          SizedBox(height:AppUiTokens.of(context).itemGap),
          Text('Solo trabajo indirecto',style:AppTypography.headlineSmall),
          Text('Sin series directas registradas',style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
          SizedBox(height:AppUiTokens.of(context).itemGap),
          for(final muscle in indirectOnly)groupCard(muscle),
        ],
        if(unclassified.isNotEmpty)...[
          SizedBox(height:AppUiTokens.of(context).itemGap),
          Text('Registros por clasificar',style:AppTypography.headlineSmall),
          const Text('Hay etiquetas antiguas por clasificar. Se conservan sin asignarlas a un músculo específico.'),
          SizedBox(height:AppUiTokens.of(context).itemGap),
          for(final muscle in unclassified)groupCard(muscle),
        ],
        if(remainingInactive.isNotEmpty)...[
          OutlinedButton.icon(key:const ValueKey('muscle_inactive_toggle'),
            onPressed:()=>setState(()=>_showInactive=!_showInactive),
            icon:Icon(_showInactive?Icons.expand_less:Icons.expand_more),
            label:Text(_showInactive?'Ocultar grupos sin trabajo directo (${remainingInactive.length})':'Ver grupos sin trabajo directo (${remainingInactive.length})')),
          if(_showInactive)...[
            SizedBox(height:AppUiTokens.of(context).itemGap),
            for(final muscle in remainingInactive)groupCard(muscle),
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
    final longest = [total,active,inactive].map((v)=>v.toString().length)
      .reduce((a,b)=>a>b?a:b);
    final minimum=84.0+(longest>4?(longest-4)*13.0:0);
    return PremiumCard(
      key: const ValueKey('muscle_summary'),
      padding: AppUiTokens.of(context).compactCardInsets,
      child: AppMetricGroup(
        preferredColumns: 3, minTileWidth: minimum, gap: AppSpacing.xs.toDouble(),
        children: [
          SizedBox(key:const ValueKey('muscle_summary_direct'),
            child:_Metric(label:'Series registradas',value:'$total')),
          SizedBox(key:const ValueKey('muscle_summary_active'),
            child:_Metric(label:'Trabajados',value:'$active')),
          SizedBox(key:const ValueKey('muscle_summary_inactive'),
            child:_Metric(label:'Sin trabajo directo',value:'$inactive')),
        ],
      ),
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
    required this.showIndirect,required this.recentWeekStart,required this.previousWeekStart,this.onOpenExercise,
  });
  final MuscleBalanceItem muscle;
  final int maxSets;
  final bool showIndirect;
  final DateTime recentWeekStart,previousWeekStart;
  final ValueChanged<MuscleExerciseContribution>? onOpenExercise;

  static int _compareContribution(MuscleExerciseContribution a,MuscleExerciseContribution b){
    final count=b.recordedSets.compareTo(a.recordedSets);
    if(count!=0)return count;
    final name=a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return name!=0?name:a.exerciseId.compareTo(b.exerciseId);
  }
  Widget _contributionRow(BuildContext context,MuscleExerciseContribution item,{bool indirect=false})=>ListTile(
    key:ValueKey('muscle_contribution_${muscle.name}_${indirect?'indirect':'direct'}_${item.exerciseId}'),
    contentPadding:EdgeInsets.zero,
    title:Text(item.name,style:AppTypography.bodyMedium),
    subtitle:Text(indirect?'${item.estimatedSecondarySets.toStringAsFixed(1).replaceAll('.',',')} series equivalentes estimadas':'${item.recordedSets} ${item.recordedSets==1?'serie':'series'} directas',style:AppTypography.bodySmall),
    trailing:onOpenExercise==null?null:Icon(Icons.chevron_right,color:AppColors.of(context).primary),
    onTap:onOpenExercise==null?null:()=>onOpenExercise!(item),
  );

  String _date(DateTime? value) => value == null
      ? 'Sin registros'
      : DateFormat('dd/MM/yyyy').format(value.toLocal());

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final contribution=muscle.directContributions.toList()..sort(_compareContribution);
    final secondary=muscle.secondaryContributions.toList()..sort(_compareContribution);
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
        title: LayoutBuilder(builder:(context,limits){
          final name=Text(unclassified?'${muscle.name} · por clasificar':muscle.name,
            style:AppTypography.headlineSmall.copyWith(color:colors.textPrimary));
          final count=Text('${muscle.directSets} ${muscle.directSets==1?'serie':'series'}',
            style:AppTypography.monoMedium.copyWith(color:muscle.directSets==0?colors.textSecondary:colors.primary));
          if(limits.maxWidth<160||MediaQuery.textScalerOf(context).scale(14)>20){
            return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[name,count]);
          }
          return Row(children:[Expanded(child:name),SizedBox(width:AppUiTokens.of(context).itemGap/2),count]);
        }),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if(!unclassified&&muscle.directSets>0)LinearProgressIndicator(
                value: maxSets <= 0 ? 0 : muscle.directSets / maxSets,
                minHeight: 6,
                backgroundColor: colors.primary.withValues(alpha: 0.11),
                valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                borderRadius: BorderRadius.circular(6),
              ),
              const SizedBox(height: 7),
              Text('${muscle.trainingDays} ${muscle.trainingDays==1?'día':'días'} con trabajo directo',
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
            label: 'Último trabajo directo',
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
            for(final item in contribution)_contributionRow(context,item),
          if(showIndirect&&secondary.isNotEmpty)...[
            Divider(color:colors.surfaceBorder),
            Text('Ejercicios que aportaron trabajo indirecto',style:AppTypography.labelLarge),
            for(final item in secondary)_contributionRow(context,item,indirect:true),
          ],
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
