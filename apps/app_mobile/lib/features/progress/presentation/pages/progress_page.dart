import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart';
import 'package:core/features/progress/application/progress_insight_calculator.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/progress_insights_panel.dart';
import 'package:gym_tracker/features/progress/presentation/pages/progress_intelligence_page.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/muscle_heatmap_grid.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/volume_chart.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/calendar_heatmap_card.dart';
import 'package:gym_tracker/features/progress/presentation/pages/activity_history_page.dart';
import 'package:gym_tracker/features/exercises/presentation/pages/exercise_detail_page.dart';
import 'package:gym_tracker/features/progress/presentation/pages/focused_exercise_progress_page.dart';
import 'package:gym_tracker/features/exercises/presentation/pages/exercise_history_page.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/progress_volume_headline.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/progress_consistency_metrics.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/compact_progress_period_selector.dart';
import 'package:gym_tracker/features/progress/presentation/pages/body_measurement_page.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';

class ProgressPage extends ConsumerWidget {
  const ProgressPage({super.key, this.summaryAnchorKey,this.onOpenTraining});
  final VoidCallback? onOpenTraining;

  /// A descendant anchor lets Home open Resumen on the retained tab without
  /// recreating Progreso or resetting its shared period/filter state.
  final Key? summaryAnchorKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        // Zero-height toolbar keeps the TabBar below the system safe area
        // without a duplicate Progreso heading above it.
        appBar: AppBar(
          toolbarHeight: 0,
          automaticallyImplyLeading: false,
          elevation: 0,
          bottom: TabBar(
            labelColor: AppColors.of(context).primary,
            unselectedLabelColor: AppColors.of(context).textSecondary,
            labelStyle: AppTypography.labelLarge,
            unselectedLabelStyle: AppTypography.labelLarge,
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.label,
            indicator: UnderlineTabIndicator(
              borderSide: BorderSide(
                color: AppColors.of(context).primary,
                width: 3,
              ),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(3),
                topRight: Radius.circular(3),
              ),
            ),
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            splashFactory: NoSplash.splashFactory,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            tabs: const [
              Tab(text: 'Resumen'),
              Tab(text: 'Ejercicios'),
              Tab(text: 'Músculos'),
              Tab(text: 'Medidas'),
            ],
          ),
        ),
        // The shared period menu lives in each analytical tab's scrollable
        // heading. No fixed selector can reduce the TabBarView viewport.
        body: Builder(
          key: summaryAnchorKey,
          builder: (context) => TabBarView(
            children: [
                        ProgressSummaryTab(onOpenTraining:onOpenTraining),
                        ProgressExercisesPanel(
                          useSharedPeriod: true,
                          onOpenTraining:onOpenTraining,
                          onOpenPerformance: (exercise) =>
                              Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  FocusedExerciseProgressPage(exercise: exercise),
                            ),
                          ),
                          onOpenExercise: (exercise) =>
                              Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ExerciseDetailPage(exercise: exercise),
                            ),
                          ),
                          onOpenHistory: (exercise) =>
                              Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ExerciseHistoryPage(exercise: exercise),
                            ),
                          ),
                        ),
                        MuscleHeatmapGrid(onOpenTraining:onOpenTraining),
                        const BodyMeasurementPage(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Resumen is a focused overview; full workout details remain in Historial.
class ProgressSummaryTab extends ConsumerWidget {
  const ProgressSummaryTab({super.key,this.onOpenTraining});
  final VoidCallback? onOpenTraining;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metrics = ref.watch(progressMetricsProvider);
    final filter = ref.watch(timeFilterProvider);
    final history = ref.watch(workoutHistoryProvider);
    final settings = ref.watch(settingsProvider);
    final exercises = ref.watch(exerciseListProvider);
    final now = ref.watch(progressObservationClockProvider);
    final hasHistory=history.any((s)=>isRecordedTrainingActivityAsOf(s,now));
    if(metrics.workoutCount==0&&!hasHistory){
      return ListView(padding:AppUiTokens.of(context).pageInsets(),children:[
        AppEmptyState(key:const ValueKey('progress_summary_empty'),icon:Icons.insights_outlined,
          title:'Tu progreso empieza aquí',description:'Completa tu primer entrenamiento para descubrir cómo evolucionas.',
          actionLabel:'Ir a Entrenar',onAction:onOpenTraining,
          features:const ['Volumen de entrenamiento','Consistencia','Calendario de actividad']),
      ]);
    }
    final insights = ProgressInsightCalculator.calculate(
      history: history,
      exercises: exercises,
      from: filter.startDateAt(now),
      now: now,
      periodKey: filter.label,
    );

    return ListView(
      padding: SecondaryScreenInsets.scrollPadding(context,AppUiTokens.of(context).pageInsets()),
      children: [
        Row(
          children: [
            Expanded(child: Text('Tu progreso',
                style: AppTypography.headlineMedium)),
            const CompactProgressPeriodSelector(),
          ],
        ),
        if(metrics.workoutCount==0) ...[
          SizedBox(height:AppUiTokens.of(context).itemGap),
          AppEmptyState(icon:Icons.calendar_today_outlined,title:'Sin actividad en este período',
            description:'Selecciona otro período para consultar tus entrenamientos anteriores.'),
          SizedBox(height:AppUiTokens.of(context).sectionGap),
          OutlinedButton.icon(onPressed:()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>const ActivityHistoryPage())),icon:const Icon(Icons.history),label:const Text('Ver historial de actividad')),
        ] else ...[
        const SizedBox(height: AppSpacing.md),
        Text(
          'VOLUMEN TOTAL',
          style: AppTypography.labelMedium.copyWith(letterSpacing: 1.2),
        ),
        const SizedBox(height: AppSpacing.sm),
        ProgressVolumeHeadline(
          volumeKg: metrics.totalVolume,
          weightUnit: settings.weightUnit,
          trailing: metrics.volumePercentChange == null
              ? null
              : _TrendBadge(value: metrics.volumePercentChange!),
        ),
        const SizedBox(height: AppSpacing.xl),
        Semantics(
          header: true,
          child: Text(
            'TENDENCIA DE VOLUMEN',
            style: AppTypography.labelMedium.copyWith(
              color: AppColors.of(context).textSecondary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        PremiumCard(
          child: VolumeChart(
            data: metrics.volumeChartData,
            weightUnit: settings.weightUnit,
            period: filter,
            windowStart:filter.startDateAt(now),
            windowEnd:now.toLocal(),
          ),
        ),
        SizedBox(height: AppUiTokens.of(context).sectionGap),
        _ConsistencyCard(metrics: metrics),
        SizedBox(height: AppUiTokens.of(context).sectionGap),
        CalendarHeatmapCard(
          snapshot: metrics.calendarHeatmap,
          periodLabel: filter.label,
          onOpenHistory:()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>const ActivityHistoryPage())),
          onOpenMonth:(month)=>ActivityHistoryPage.openMonth(context,month),
          onDaySelected:(day)=>ActivityHistoryPage.openDay(context,day,ref.read(activityHistoryProvider),settings.weightUnit),
        ),
        SizedBox(height: AppUiTokens.of(context).sectionGap),
        ProgressInsightsPanel(insights: insights),
        ],
      ],
    );
  }


}

class _ConsistencyCard extends StatelessWidget {
  final DashboardMetrics metrics;
  const _ConsistencyCard({required this.metrics});

  @override
  Widget build(BuildContext context) {
    return PremiumCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.of(context).primaryFaded,
                  borderRadius: AppRadius.sm_,
                ),
                child: Icon(
                  Icons.calendar_month_outlined,
                  color: AppColors.of(context).primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CONSISTENCIA',
                      style: AppTypography.labelMedium.copyWith(
                        color: AppColors.of(context).primary,
                      ),
                    ),
                    Text(
                      'Ritmo de entrenamiento',
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ),
              ),
              if (metrics.workoutFrequencyPercentChange != null)
                _TrendBadge(value: metrics.workoutFrequencyPercentChange!),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          ProgressConsistencyMetrics(
            workoutsPerWeek: metrics.workoutsPerWeek,
            averageSessionMinutes: metrics.averageSessionMinutes,
            hasRecordedDuration: metrics.recordedDurationCount == null || metrics.recordedDurationCount! > 0,
          ),
        ],
      ),
    );
  }
}

class _TrendBadge extends StatelessWidget {
  final double value;

  const _TrendBadge({required this.value});

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final stable = value.abs() < 0.05;
    final positive = !stable && value > 0;
    final statusColor = stable || !positive ? palette.textSecondary : palette.primary;
    // Numbers use a Spanish decimal separator and don't rely on the tint
    // alone: semantic label and high-contrast primary text describe the trend.
    final formatted = stable ? '0,0%' : '${positive ? '+' : ''}${value.toStringAsFixed(1).replaceAll('.', ',')}%';
    return Semantics(
      label: '${stable ? 'Sin cambio' : positive ? 'Aumento registrado' : 'Descenso registrado'}: $formatted',
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xxs,
        ),
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: 0.12),
          borderRadius: AppRadius.sm_,
          border: Border.all(color: palette.surfaceBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              stable ? Icons.horizontal_rule : positive ? Icons.trending_up : Icons.trending_down,
              color: statusColor,
              size: 16,
            ),
            const SizedBox(width: AppSpacing.xxs),
            Text(
              formatted,
              key: const ValueKey('progress_trend_percent'),
              style: AppTypography.labelMedium.copyWith(
                color: palette.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

