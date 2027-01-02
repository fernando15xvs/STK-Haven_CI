import 'package:gym_tracker/features/cardio/presentation/cardio_log_page.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:gym_tracker/core/theme/components/app_section_header.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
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
            onTap: (_) => FocusManager.instance.primaryFocus?.unfocus(),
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
                        _RetainedProgressTab(child: ProgressSummaryTab(onOpenTraining:onOpenTraining)),
                        _RetainedProgressTab(child: ProgressExercisesPanel(
                          useSharedPeriod: true,
                          onOpenTraining:onOpenTraining,
                          onOpenScopedPerformance: (exercise,gym,mode) =>
                              Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  FocusedExerciseProgressPage(exercise: exercise,initialGymKey:gym,initialModality:mode),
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
                        )),
                        _RetainedProgressTab(child: MuscleHeatmapGrid(onOpenTraining:onOpenTraining,onOpenExercise:(contribution){
                          final catalog=ref.read(exerciseListProvider);
                          final exercise=catalog.where((e)=>e.id==contribution.exerciseId).firstOrNull??
                            Exercise(id:contribution.exerciseId,name:contribution.name,muscleGroup:contribution.muscleSnapshot);
                          Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>FocusedExerciseProgressPage(exercise:exercise)));
                        })),
                        const _RetainedProgressTab(child: BodyMeasurementPage()),
            ],
          ),
        ),
      ),
    );
  }
}

/// Retain visited tab state inside this Progress route, not globally or in
/// storage. Search, expanded cards, map view and scroll position survive tab
/// changes; reactive providers still supply current records and settings.
class _RetainedProgressTab extends StatefulWidget {
  const _RetainedProgressTab({required this.child});
  final Widget child;

  @override
  State<_RetainedProgressTab> createState() => _RetainedProgressTabState();
}

class _RetainedProgressTabState extends State<_RetainedProgressTab>
    with AutomaticKeepAliveClientMixin<_RetainedProgressTab> {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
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
          title:'Sin registros de fuerza',description:'Aquí podrás consultar las sesiones de fuerza registradas.',
          actionLabel:'Ir a Entrenar',onAction:onOpenTraining,
          features:const ['Volumen de entrenamiento','Consistencia','Calendario de actividad']),
        SizedBox(height: AppUiTokens.of(context).sectionGap),
        const _CardioHistoryAccess(),
      ]);
    }
    final comparison='Respecto al período anterior: ${AppDateText.short(filter.previousStartDateAt(now))} – ${AppDateText.short(filter.previousEndDateAt(now))}';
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
        AppSectionHeader(
          title: 'Tu progreso',
          trailing: const CompactProgressPeriodSelector(),
        ),
        if(metrics.workoutCount==0) ...[
          SizedBox(height:AppUiTokens.of(context).itemGap),
          AppEmptyState(icon:Icons.calendar_today_outlined,title:'Sin actividad en este período',
            description:'Selecciona otro período para consultar tus entrenamientos anteriores.'),
          SizedBox(height:AppUiTokens.of(context).sectionGap),
          OutlinedButton.icon(onPressed:()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>const ActivityHistoryPage())),icon:const Icon(Icons.history),label:const Text('Ver historial de actividad')),
        ] else ...[
        SizedBox(height: AppUiTokens.of(context).itemGap),
        PremiumCard(
          child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text('Volumen registrado',style:AppTypography.headlineSmall),
            SizedBox(height:AppUiTokens.of(context).itemGap/2),
            if(!metrics.hasRecordedMassVolume)
              Text('Sin datos de carga registrada',style:AppTypography.bodyLarge.copyWith(color:AppColors.of(context).textSecondary))
            else
              ProgressVolumeHeadline(
                volumeKg:metrics.totalVolume,
                weightUnit:settings.weightUnit,
                trailing:metrics.volumePercentChange==null?null:_TrendBadge(value:metrics.volumePercentChange!),
              ),
            if(metrics.contextualVolume)Padding(padding:EdgeInsets.only(top:AppUiTokens.of(context).itemGap/2),
              child:Text('Suma de cargas anotadas, no una medida equivalente de resistencia entre máquinas. Consulta cada equipamiento para comparar rendimiento.',style:AppTypography.bodySmall.copyWith(color:AppColors.of(context).textSecondary))),
            if(metrics.volumePercentChange!=null) ...[
              SizedBox(height:AppUiTokens.of(context).itemGap/2),
              Text(comparison,style:AppTypography.bodySmall.copyWith(color:AppColors.of(context).textSecondary)),
            ],
            SizedBox(height:AppUiTokens.of(context).itemGap),
            Semantics(header:true,child:Text('Tendencia de volumen',
              style:AppTypography.labelMedium.copyWith(color:AppColors.of(context).textSecondary))),
            SizedBox(height:AppUiTokens.of(context).itemGap/2),
            VolumeChart(data:metrics.volumeChartData,weightUnit:settings.weightUnit,
              period:filter,windowStart:filter.startDateAt(now),windowEnd:now.toLocal()),
          ]),
        ),
        SizedBox(height: AppUiTokens.of(context).sectionGap),
        _ConsistencyCard(metrics: metrics, comparison: comparison),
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
        SizedBox(height: AppUiTokens.of(context).sectionGap),
        const _CardioHistoryAccess(),
      ],
    );
  }


}

/// Cardio has its own retrospective history; strength coverage never gates it.
class _CardioHistoryAccess extends StatelessWidget {
  const _CardioHistoryAccess();

  @override
  Widget build(BuildContext context) => PremiumCard(
    key: const ValueKey('progress_open_cardio_history'),
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.directions_walk, color: AppColors.of(context).primary),
      title: const Text('Historial de cardio'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => CardioLogPage.show(context),
    ),
  );
}

class _ConsistencyCard extends StatelessWidget {
  final DashboardMetrics metrics;
  final String comparison;
  const _ConsistencyCard({required this.metrics,required this.comparison});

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
                      'Consistencia',
                      style: AppTypography.headlineSmall,
                    ),
                    Text(
                      'Ritmo de entrenamiento',
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ),
              ),

            ],
          ),
          SizedBox(height:AppUiTokens.of(context).itemGap),
          ProgressConsistencyMetrics(
            workoutsPerWeek: metrics.workoutsPerWeek,
            averageSessionMinutes: metrics.averageSessionMinutes,
            hasRecordedDuration: metrics.recordedDurationCount == null || metrics.recordedDurationCount! > 0,
          ),
          if(metrics.workoutFrequencyPercentChange!=null)...[
            SizedBox(height:AppUiTokens.of(context).itemGap),
            Wrap(spacing:AppSpacing.sm,runSpacing:AppSpacing.xs,crossAxisAlignment:WrapCrossAlignment.center,children:[
              _TrendBadge(value:metrics.workoutFrequencyPercentChange!),
              Text(comparison,style:AppTypography.bodySmall.copyWith(color:AppColors.of(context).textSecondary)),
            ]),
          ],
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
    final statusColor = palette.textSecondary;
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

