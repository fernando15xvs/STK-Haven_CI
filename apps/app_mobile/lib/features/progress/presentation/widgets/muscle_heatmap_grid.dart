import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:gym_tracker/features/progress/presentation/pages/anatomy_audit_page.dart';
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
  const MuscleHeatmapGrid({super.key});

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
      padding: AppUiTokens.of(context).pageInsets(top:14,bottom:110),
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
        _SummaryCard(
          total: report.totalDirectSets,
          active: activeGroups.length,
          inactive: inactiveGroups.length,
        ),
        if (report.groups.any((group) =>
            group.canonicalGroupId == null &&
            (group.directSets > 0 || group.estimatedSecondarySets > 0))) ...[
          const SizedBox(height: 10),
          const Text(
            'Hay etiquetas antiguas por clasificar. Se muestran por separado '
            'sin asignarlas a un músculo específico ni alterar tus registros.',
          ),
        ],
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Text('Distribución muscular',
            style: AppTypography.headlineMedium)),
          TextButton.icon(
            key: const ValueKey('open_anatomy_audit'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const AnatomyAuditPage())),
            icon: const Icon(Icons.fact_check_outlined, size: 17),
            label: const Text('Revisar'),
          ),
        ]),
        Text('Ordenado por series directas; barra relativa al grupo '
          'más trabajado.', style: AppTypography.bodySmall.copyWith(
            color: colors.textSecondary)),
        const SizedBox(height: 12),
        PremiumCard(
          padding: EdgeInsets.zero,
          child: SwitchListTile.adaptive(
            key: const ValueKey('muscle_indirect_toggle'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            title: const Text('Mostrar trabajo indirecto'),
            subtitle: const Text(
              'Estimación del catálogo actual: 0,5 por serie, separada del trabajo directo.'),
            value: _showIndirect,
            activeThumbColor: colors.primary,
            onChanged: (value) => setState(() => _showIndirect = value),
          ),
        ),
        const SizedBox(height: 12),
        PremiumCard(
          key: const ValueKey('muscle_week_comparison'),
          padding: AppUiTokens.of(context).compactCardInsets,
          child: Row(children: [
            Icon(Icons.calendar_today_outlined, size: 18, color: colors.primary),
            const SizedBox(width: 9),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Semanas completas',
                  style: AppTypography.bodyMedium),
                Text('Independiente del período',
                  style: AppTypography.bodySmall.copyWith(
                    color: colors.textSecondary)),
              ],
            )),
            Flexible(
              child: Semantics(
                label: 'Semana anterior desde el '
                  '${DateFormat('dd/MM/yyyy').format(report.previousWeekStart)}. '
                  'Semana reciente desde el '
                  '${DateFormat('dd/MM/yyyy').format(report.recentWeekStart)}.',
                child: ExcludeSemantics(
                  child: Text(
                    '${DateFormat('dd/MM').format(report.previousWeekStart)}'
                    ' → ${DateFormat('dd/MM').format(report.recentWeekStart)}',
                    textAlign: TextAlign.end,
                    softWrap: true,
                    style: AppTypography.labelMedium.copyWith(
                      color: colors.textSecondary),
                  ),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 16),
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
          if (!report.hasRecordedWork)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Aún no hay series efectivas en este período. '
                'Cambia el filtro superior para ver otro período.')),
          for (final muscle in activeGroups)
            Padding(
              padding: EdgeInsets.only(bottom: AppUiTokens.of(context).itemGap),
              child: _MuscleCard(
                key: ValueKey('muscle_${muscle.name.toLowerCase()}'),
                muscle: muscle,
                maxSets: maxSets,
                showIndirect: _showIndirect)),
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
                    showIndirect: _showIndirect)),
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
            child:_Metric(label:'Series directas',value:'$total',prominent:true)),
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
    this.prominent = false});
  final String label;
  final String value;
  final bool prominent;
  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      container: true,
      label: '$label: $value',
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value,
                softWrap: true,
                style: AppTypography.headlineLarge.copyWith(
                  color: prominent ? colors.primary : colors.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(label,
                softWrap: true,
                style: AppTypography.bodySmall.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MuscleCard extends StatelessWidget {
  const _MuscleCard({
    super.key, required this.muscle, required this.maxSets,
    required this.showIndirect,
  });
  final MuscleBalanceItem muscle;
  final int maxSets;
  final bool showIndirect;

  String _date(DateTime? value) => value == null
      ? 'Sin registros'
      : DateFormat('dd/MM/yyyy').format(value.toLocal());

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final contribution = muscle.directExerciseSets.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final unclassified = muscle.canonicalGroupId == null;
    return PremiumCard(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        key: ValueKey('muscle_details_${muscle.name.toLowerCase()}'),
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
