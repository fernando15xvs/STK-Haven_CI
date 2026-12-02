import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:core/features/exercises/application/canonical_muscle_projection.dart';
import 'package:gym_tracker/core/theme/components/app_search_field.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'dart:math' as math;

import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/core/utils/weight_converter.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/progress/application/exercise_progress_calculator.dart';
import 'package:core/features/progress/application/exercise_progress_sort.dart';
import 'package:core/features/progress/application/progress_analytics_cache.dart' as analytics;
import 'package:core/features/progress/application/progress_metrics_service.dart' show progressObservationClockProvider;
import 'package:gym_tracker/features/progress/presentation/widgets/progress_timeline.dart';
import 'package:core/features/progress/application/unilateral_progress_summary.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/metric_tile.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/layout/keyboard_field_navigation.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/progress_chart_style.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum ProgressPeriod {
  days30('30 días', 30),
  days90('90 días', 90),
  all('Todo', null);

  const ProgressPeriod(this.label, this.days);
  final String label;
  final int? days;
}

/// Compatibility route for existing links; the actual mobile entry is the
/// Progreso > Ejercicios tab, which uses the same shared panel.
class ProgressIntelligencePage extends StatelessWidget {
  const ProgressIntelligencePage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Progreso por ejercicio')),
    body: const ProgressExercisesPanel(),
  );
}

class ProgressExercisesPanel extends ConsumerStatefulWidget {
  const ProgressExercisesPanel({
    super.key,
    this.onOpenExercise,
    this.onOpenHistory,
    this.onOpenPerformance,
    this.initialExerciseId,
    this.useSharedPeriod = false,
    this.onOpenTraining,
  });

  final ValueChanged<Exercise>? onOpenExercise;
  final ValueChanged<Exercise>? onOpenHistory;
  /// Dedicated detailed chart route; the main list stays compact.
  final ValueChanged<Exercise>? onOpenPerformance;

  /// When set, only this exercise is shown, with 'Todo' selected initially.
  /// Used by the technical ficha's "Ver mi rendimiento" action.
  final String? initialExerciseId;

  /// True only inside the main Progreso tab. Standalone/focused routes keep
  /// their own "Todo" option for lifetime exercise exploration.
  final bool useSharedPeriod;
  final VoidCallback? onOpenTraining;

  @override
  ConsumerState<ProgressExercisesPanel> createState() =>
      _ProgressExercisesPanelState();
}

class _ProgressExercisesPanelState extends ConsumerState<ProgressExercisesPanel> {
  ProgressPeriod _period = ProgressPeriod.days90;
  ExerciseProgressOrder _order = ExerciseProgressOrder.recent;
  String? _muscle;
  String _search = '';
  bool _filtersExpanded = false;
  final _searchFocus = FocusNode();
  final TextEditingController _compactSearchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.initialExerciseId != null) _period = ProgressPeriod.all;
    // Main Progreso uses a compact filter drawer; keep standalone routes'
    // filters visible to preserve their established controls.
    _filtersExpanded =
        !widget.useSharedPeriod && widget.initialExerciseId == null;
  }

  @override
  void dispose() {
    _searchFocus.dispose();
    _compactSearchController.dispose();
    super.dispose();
  }

  bool _filterOpen=false;
  Future<void> _openCompactFilters(List<String> muscles) async {
    if(_filterOpen)return;
    _filterOpen=true;
    MobileKeyboard.dismiss();
    var order=_order;
    String? muscle=muscles.contains(_muscle)?_muscle:null;
    try{
      final result=await BottomActionSheet.show<({ExerciseProgressOrder order,String? muscle})>(
        context:context,title:'Filtrar ejercicios',
        contentBuilder:(_)=>StatefulBuilder(builder:(ctx,update)=>Column(
          crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text('Ordenar por',style:AppTypography.labelMedium),
            SizedBox(height:AppUiTokens.of(ctx).itemGap/2),
            Wrap(spacing:AppSpacing.xs,runSpacing:AppSpacing.xxs,children:[
              for(final option in ExerciseProgressOrder.values)
                ChoiceChip(key:ValueKey('progress_order_${option.name}'),
                  label:Text(option.label),selected:order==option,onSelected:(_)=>update(()=>order=option)),
            ]),
            if(order==ExerciseProgressOrder.improvement||order==ExerciseProgressOrder.decline)
              Text('Mejora y descenso comparan el e1RM de las dos últimas sesiones registradas. No se ordenan por el récord histórico.',style:AppTypography.bodySmall),
            SizedBox(height:AppUiTokens.of(ctx).itemGap),
            AppFilterField<String?>(label:'Grupo muscular',value:muscle,
              options:[const DropdownMenuItem<String?>(value:null,child:Text('Todos los músculos')),
                for(final group in muscles)DropdownMenuItem<String?>(value:group,child:Text(group,overflow:TextOverflow.ellipsis))],
              onChanged:(v)=>update(()=>muscle=v)),
            Align(alignment:Alignment.centerRight,child:TextButton(onPressed:()=>update((){order=ExerciseProgressOrder.recent;muscle=null;}),child:const Text('Restablecer'))),
          ],
        )),
        footerBuilder:(ctx)=>FilledButton(onPressed:()=>Navigator.pop(ctx,(order:order,muscle:muscle)),child:const Text('Aplicar filtros')),
      );
      if(result!=null&&mounted)setState((){_order=result.order;_muscle=result.muscle;});
    }finally{_filterOpen=false;}
  }

  @override
  Widget build(BuildContext context) {
    final analyticsCache = ref.watch(analytics.progressAnalyticsCacheProvider);
    final exercises = analyticsCache.recordedExercises(ref.watch(exerciseListProvider));
    final settings = ref.watch(settingsProvider);
    final clock = ref.watch(progressObservationClockProvider);
    // Keep a stable observation instant; the directory shows ALL real history.
    final minute = clock.toLocal();
    final endExclusive = clock.add(const Duration(microseconds: 1));
    // Only standalone and focused routes retain their own local period.
    // The main Ejercicios directory never reads the shared tab period.
    final from = widget.useSharedPeriod
        ? null
        : _period.days == null
            ? null
            : DateTime(minute.year, minute.month, minute.day - _period.days! + 1);

    final entries = <_ProgressEntry>[];
    for (final exercise in exercises) {
      if (widget.initialExerciseId != null &&
          exercise.id != widget.initialExerciseId) {
        continue;
      }
      final trend = analyticsCache.trend(analytics.ExerciseAnalyticsRequest(
        exercise.id,
        period: analytics.ProgressPeriod(
          from: from,
          to: endExclusive,
          maxChartPoints: settings.performanceMode == PerformanceMode.savings
              ? 48 : 120,
        ),
      ));
      if (trend.hasRecordedWork) {
        entries.add(_ProgressEntry(exercise: exercise, trend: trend));
      }
    }
    final groups=<String,String>{};
    String groupFor(Exercise exercise){
      final projection=CanonicalMuscleProjector.resolve(exercise.muscleGroup);
      if(projection==null)return 'Sin clasificar';
      return groups.putIfAbsent(projection.key,()=>projection.reportGroupId==null?'Por clasificar · ${projection.label}':projection.label);
    }
    final muscles = entries.map((entry)=>groupFor(entry.exercise)).toSet().toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    // Fall back to "Todos" when a muscle no longer has recorded work.
    final selectedMuscle = muscles.contains(_muscle) ? _muscle : null;
    final search = normalizeProgressSearch(_search);
    final matching = entries.where((entry) =>
        normalizeProgressSearch(entry.exercise.name).contains(search) &&
        (selectedMuscle == null ||
            groupFor(entry.exercise) == selectedMuscle))
        .toList();
    matching.sort((a, b) => compareExerciseProgress(
      order: _order,
      firstName: a.exercise.name,
      firstDate: a.trend.lastPerformedAt,
      firstChange: a.trend.latestComparison?.comparableEstimated1RmDelta,
      secondName: b.exercise.name,
      secondDate: b.trend.lastPerformedAt,
      secondChange: b.trend.latestComparison?.comparableEstimated1RmDelta,
    ));

    if(entries.isEmpty&&widget.useSharedPeriod&&widget.initialExerciseId==null){
      return ListView(padding:AppUiTokens.of(context).pageInsets(),children:[
        AppEmptyState(key:const ValueKey('progress_exercises_empty'),icon:Icons.fitness_center,
          title:'Supera tus propios registros',description:'Tus ejercicios aparecerán aquí cuando registres tus primeras series efectivas.',
          actionLabel:'Ir a Entrenar',onAction:widget.onOpenTraining,
          features:const ['Evolución de fuerza','Récords personales','Historial de sesiones']),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.useSharedPeriod && widget.initialExerciseId == null)
          Padding(
            padding:AppUiTokens.of(context).pageInsets(top:AppSpacing.sm,bottom:AppSpacing.xs),
            child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              Row(children:[
                Expanded(child:AppSearchField(key:const ValueKey('progress_exercises_search'),
                  controller:_compactSearchController,focusNode:_searchFocus,showClear:false,
                  hint:'Buscar ejercicio',onChanged:(value)=>setState(()=>_search=value))),
                IconButton(key:const ValueKey('progress_exercises_toggle_filters'),tooltip:'Filtros de ejercicios',
                  onPressed:()=>_openCompactFilters(muscles),
                  icon:Badge(isLabelVisible:_order!=ExerciseProgressOrder.recent||selectedMuscle!=null,smallSize:7,child:const Icon(Icons.tune_rounded))),
              ]),
              KeyboardFieldNavigation(fields:[_searchFocus]),
              Text('${_order.label} · ${selectedMuscle??'Todos los músculos'} · ${matching.length}',
                style:AppTypography.bodySmall),
            ]),
          )
        else if (widget.initialExerciseId == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Rendimiento por ejercicio',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (widget.useSharedPeriod)
                  Tooltip(
                    message: 'Los registros se atribuyen a la fecha de finalización de cada sesión.',
                    child: Icon(
                      Icons.info_outline,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(width: 8),
                TextButton.icon(
                  key: const ValueKey('progress_exercises_toggle_filters'),
                  onPressed: () =>
                      setState(() => _filtersExpanded = !_filtersExpanded),
                  icon: Icon(_filtersExpanded
                      ? Icons.filter_alt_off_outlined
                      : Icons.tune_rounded),
                  label: Text(_filtersExpanded ? 'Ocultar' : 'Filtros'),
                ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Evolución y sesiones',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                DropdownButton<ProgressPeriod>(
                  value: _period,
                  isDense: true,
                  items: [
                    for (final period in ProgressPeriod.values)
                      DropdownMenuItem(
                        value: period,
                        child: Text(period.label),
                      ),
                  ],
                  onChanged: (period) {
                    if (period != null) setState(() => _period = period);
                  },
                ),
              ],
            ),
          ),
        if (widget.initialExerciseId == null && !widget.useSharedPeriod)
          Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: AppSearchField(
            key: const ValueKey('progress_exercises_search'),
            controller: _compactSearchController,
            hint: 'Buscar ejercicio',
            onChanged: (value) => setState(() => _search = value),
          ),
        ),
        if (widget.initialExerciseId == null &&
            !widget.useSharedPeriod && _filtersExpanded)
          Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: 62, child: Text('Orden')),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButton<ExerciseProgressOrder>(
                      key: const ValueKey('progress_exercises_sort'),
                      isExpanded: true,
                      isDense: true,
                      value: _order,
                      items: [
                        for (final option in ExerciseProgressOrder.values)
                          DropdownMenuItem(
                            value: option,
                            child: Text(option.label,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (next) {
                        if (next != null) setState(() => _order = next);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const SizedBox(width: 62, child: Text('Músculo')),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButton<String?>(
                      key: const ValueKey('progress_exercises_muscle'),
                      isExpanded: true,
                      isDense: true,
                      value: selectedMuscle,
                      hint: const Text('Todos'),
                      selectedItemBuilder: (context) => [
                        const Text('Todos', overflow: TextOverflow.ellipsis),
                        for (final group in muscles)
                          Text(group, maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ],
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null, child: Text('Todos los músculos')),
                        for (final group in muscles)
                          DropdownMenuItem<String?>(
                            value: group, child: Text(group)),
                      ],
                      onChanged: (selected) =>
                          setState(() => _muscle = selected),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? const Center(child: Padding(
                  padding: EdgeInsets.all(28),
                  child: Text('Todavía no hay series efectivas registradas.',
                      textAlign: TextAlign.center)))
              : matching.isEmpty
                  ? ListView(padding:AppUiTokens.of(context).pageInsets(),children:[AppEmptyState(icon:Icons.search_off,title:'Sin coincidencias',description:'Cambia la búsqueda o los filtros.',actionLabel:'Restablecer filtros',onAction:(){_compactSearchController.clear();setState((){_search='';_order=ExerciseProgressOrder.recent;_muscle=null;});})])
                  : ListView.builder(
                      padding: SecondaryScreenInsets.scrollPadding(context, AppUiTokens.of(context).pageInsets(top:4,bottom:32)),
                      itemCount: matching.length,
                      itemBuilder: (context, index) {
                        final entry = matching[index];
                        // Query lifetime evidence only for visible cards.
                        // The analytics index caches this across list rebuilds.
                        // A filter-period peak is NOT an all-time PR.
                        final lifetime = widget.useSharedPeriod && widget.initialExerciseId == null
                            ? entry.trend : analyticsCache.trend(
                          analytics.ExerciseAnalyticsRequest(
                            entry.exercise.id,
                            period: analytics.ProgressPeriod(
                              from: null,
                              to: endExclusive,
                              maxChartPoints: 48,
                            ),
                          ),
                        );
                        return Padding(
                          padding: EdgeInsets.only(bottom: AppUiTokens.of(context).itemGap),
                          child: _ExerciseInsightCard(
                            entry: entry,
                            unit: settings.weightUnit,
                            historicalPeak: lifetime.bestRecorded1RM,
                            historicalPeakAt: lifetime.bestRecorded1RMAt,
                            lifetime: lifetime,
                            onOpenExercise: widget.onOpenExercise,
                            onOpenHistory: widget.onOpenHistory,
                            onOpenPerformance: widget.onOpenPerformance,
                            compact: widget.useSharedPeriod &&
                                widget.initialExerciseId == null &&
                                widget.onOpenPerformance != null,
                            initiallyExpanded: widget.initialExerciseId != null,
                            permanentlyExpanded: widget.initialExerciseId != null,
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

class _ProgressEntry {
  const _ProgressEntry({required this.exercise, required this.trend});
  final Exercise exercise;
  final ExerciseProgressTrend trend;
}

class _ExerciseInsightCard extends StatelessWidget {
  const _ExerciseInsightCard({
    required this.entry,
    required this.unit,
    required this.historicalPeak,
    required this.historicalPeakAt,
    required this.lifetime,
    this.onOpenExercise,
    this.onOpenHistory,
    this.onOpenPerformance,
    this.compact = false,
    this.initiallyExpanded = false,
    this.permanentlyExpanded = false,
  });

  final _ProgressEntry entry;
  final WeightUnit unit;
  final double historicalPeak;
  final DateTime? historicalPeakAt;
  final ExerciseProgressTrend lifetime;
  final ValueChanged<Exercise>? onOpenExercise;
  final ValueChanged<Exercise>? onOpenHistory;
  final ValueChanged<Exercise>? onOpenPerformance;
  final bool compact;
  final bool initiallyExpanded;
  final bool permanentlyExpanded;

  int get _maxReps {
    var best = 0;
    for (final session in entry.trend.sessions) {
      if (math.max(session.maxReps,session.bestReps) > best) best = math.max(session.maxReps,session.bestReps);
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final trend = entry.trend;
    final latest = trend.latestSession!;
    final comparison = trend.latestComparison;
    // Do not claim an e1RM trend when either observation has no estimate.
    final estimatedDelta = comparison != null &&
            comparison.latest.estimated1RM > 0 &&
            comparison.previous.estimated1RM > 0
        ? comparison.estimated1RmDelta
        : null;

    // The main Progreso list is a directory, not a second performance page.
    // Keep full charts, dates, records and history in the focused route.
    if (compact) {
      return PremiumCard(
        padding: EdgeInsets.zero,
        child: ListTile(
          key: ValueKey('progress_exercise_${entry.exercise.id}'),
          contentPadding: EdgeInsets.symmetric(
            horizontal: AppUiTokens.of(context).cardPadding, vertical: 2),
          minVerticalPadding: 4,
          onTap: onOpenPerformance == null
              ? null
              : () => onOpenPerformance!(entry.exercise),
          leading: Icon(Icons.insights_outlined, color: AppColors.of(context).primary),
          title: Text(
            entry.exercise.name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: Text(
            '${_date(latest.date)} · ${entry.exercise.muscleGroup}\n'
            '${trend.current1RM > 0 ? 'e1RM ${ProgressChartStyle.measurement(WeightConverter.displayWeight(trend.current1RM,unit),unit)}' : 'Sin e1RM'}',
            maxLines: 3,
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
        ),
      );
    }

    final unilateral = UnilateralProgressCalculator.fromTrend(trend);
    final records = UnilateralProgressCalculator.fromTrend(lifetime);

    // The focused route has exactly one exercise: its data must never collapse.
    // Legacy multi-card contexts retain ExpansionTile behavior.
    final details = <Widget>[

          if (onOpenHistory != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: ValueKey('progress_open_history_${entry.exercise.id}'),
                onPressed: () => onOpenHistory!(entry.exercise),
                icon: const Icon(Icons.history_rounded),
                label: const Text('Ver historial completo'),
              ),
            ),

          // The chart is the primary task of this screen: show it BEFORE
          // secondary PR/compare tiles so it can be reached immediately.
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'TENDENCIAS',
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 7),
          _SelectableExerciseTrend(trend: trend, unit: unit),

          const SizedBox(height:16),
          Text('Máximos y registros',style:AppTypography.headlineSmall),
          Text('Máximos del período, salvo récord histórico.',style:AppTypography.bodySmall),
          const SizedBox(height:8),
          _MetricGrid(children: [
              if (historicalPeak > 0)
                Tooltip(
                  message: historicalPeakAt == null
                      ? 'Máximo registrado de este ejercicio'
                      : 'Mejor registro: ${_date(historicalPeakAt!)}',
                  child: _Metric(
                    label: 'Mejor e1RM histórico',
                    value: FitnessFormatter.formatWeight(historicalPeak, unit),
                  ),
                ),
              _Metric(
                label: 'Carga máxima',
                value: FitnessFormatter.formatWeight(trend.maxWeight, unit),
              ),
              _Metric(label: 'Reps máximas', value: '$_maxReps reps'),
              _Metric(
                label: 'Volumen máx. por serie',
                value: FitnessFormatter.formatVolume(trend.bestSetVolume, unit),
              ),
              _Metric(label: 'Sesiones', value: '${trend.sessionCount}'),
            ]),
          if (comparison != null) ...[
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'ÚLTIMA VS ANTERIOR',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                _Delta(
                  label: 'Peso',
                  value: _weightDelta(comparison.weightDelta, unit),
                ),
                _Delta(
                  label: 'Reps',
                  value: _signed(comparison.repsDelta.toDouble(), 0),
                ),
                if (comparison.rirDelta != null)
                  _Delta(
                    label: 'RIR',
                    value: _signed(comparison.rirDelta!, 1),
                  ),
                _Delta(
                  label: 'Volumen',
                  value: '${comparison.volumeDelta>0?'+':''}${FitnessFormatter.formatVolume(comparison.volumeDelta,unit)}',
                ),
              ],
            ),
          ],
          if (unilateral.hasComparison || records.hasHistoricalRecords) ...[
            SizedBox(height:AppUiTokens.of(context).sectionGap),
            Text('Rendimiento por lado',style:AppTypography.headlineSmall),
            Text(unilateral.observedAt==null?'Sin desglose en el período':'Última sesión con desglose · ${_date(unilateral.observedAt!)}',style:AppTypography.bodySmall),
            SizedBox(height:AppUiTokens.of(context).itemGap),
            _SideComparison(summary:unilateral,records:records,unit:unit),
            if(unilateral.estimated1RmDifferencePercent!=null)
              Text('Diferencia de e1RM: ${unilateral.estimated1RmDifferencePercent!.toStringAsFixed(1).replaceAll('.',',')} % · respecto al mayor valor.',
                style:AppTypography.bodySmall),
            SizedBox(height:AppUiTokens.of(context).itemGap),
            _SideTrend(trend:trend,unit:unit),
          ],
          if (trend.hasPlateauSignal) ...[
            const SizedBox(height: 10),
            const _InfoMessage(
              icon: Icons.info_outline_rounded,
              text:
                  'Señal informativa: las últimas tres estimaciones de 1RM están dentro de un rango aproximado del 2%. Observa técnica, recuperación y contexto antes de cambiar el plan.',
            ),
          ],
          // Legacy routes without navigation retain the session preview.
          // In mobile, the user opens the same records from the exercise ficha.
          if (onOpenExercise == null && onOpenHistory == null) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'SESIONES RECIENTES',
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          ...trend.sessions.reversed.take(5).map(
                (session) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    session.routineName.isEmpty
                        ? 'Entrenamiento libre'
                        : session.routineName,
                  ),
                  subtitle: Text(
                    '${_date(session.date)} · ${FitnessFormatter.formatWeight(session.bestWeight, unit)} × ${session.bestReps}${session.averageRir == null ? '' : ' · RIR ${session.averageRir!.toStringAsFixed(1)}'}',
                  ),
                  trailing: Text(
                    FitnessFormatter.formatWeight(session.estimated1RM, unit),
                  ),
                ),
              ),
          ],
          if (onOpenExercise != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => onOpenExercise!(entry.exercise),
                icon: const Icon(Icons.menu_book_outlined),
                label: const Text('Técnica y ficha del ejercicio'),
              ),
            ),
    ];
    final content = permanentlyExpanded
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  key: ValueKey('progress_exercise_${entry.exercise.id}'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 4),
        title: Text(
          entry.exercise.name,
          style: AppTypography.headlineMedium,
        ),
        // A closed card must answer when the exercise was trained and
        // whether the latest measured strength changed, at large text sizes.
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [


            Text(
              '${_date(latest.date)} · ${latest.routineName.isEmpty ? 'Entrenamiento libre' : latest.routineName}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              trend.current1RM > 0
                  ? 'Último e1RM: ${FitnessFormatter.formatWeight(trend.current1RM, unit)}'
                  : 'Última sesión sin e1RM',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              estimatedDelta == null
                  ? 'Sin comparación'
                  : 'Vs. anterior: ${_weightDelta(estimatedDelta, unit)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        trailing: trend.hasPlateauSignal
            ? const Tooltip(
                message: 'Tres observaciones recientes dentro de un rango estrecho',
                child: Icon(Icons.horizontal_rule_rounded),
              )
            : null,
                ),
                Padding(
                  padding: AppUiTokens.of(context).pageInsets(top:0,bottom:AppUiTokens.of(context).cardPadding).copyWith(left:AppUiTokens.of(context).cardPadding,right:AppUiTokens.of(context).cardPadding),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: details,
                  ),
                ),
              ],
            )
          : ExpansionTile(
              key: ValueKey('progress_exercise_${entry.exercise.id}'),
              initiallyExpanded: initiallyExpanded,
              tilePadding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 4),
              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        leading: const Icon(Icons.insights_rounded),
        title: Text(
          entry.exercise.name,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        // A closed card must answer when the exercise was trained and
        // whether the latest measured strength changed, at large text sizes.
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [


            Text(
              '${_date(latest.date)} · ${latest.routineName.isEmpty ? 'Entrenamiento libre' : latest.routineName}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              trend.current1RM > 0
                  ? 'Último e1RM: ${FitnessFormatter.formatWeight(trend.current1RM, unit)}'
                  : 'Última sesión sin e1RM',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              estimatedDelta == null
                  ? 'Sin comparación'
                  : 'Vs. anterior: ${_weightDelta(estimatedDelta, unit)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        trailing: trend.hasPlateauSignal
            ? const Tooltip(
                message: 'Tres observaciones recientes dentro de un rango estrecho',
                child: Icon(Icons.horizontal_rule_rounded),
              )
            : null,
              children: details,
            );
    return permanentlyExpanded ? content : PremiumCard(padding:EdgeInsets.zero,child:content);
  }

  static String _date(DateTime value) {
    final date = value.toLocal();
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  static String _signed(double value, int decimals) {
    final sign = value > 0 ? '+' : '';
    return '$sign${value.toStringAsFixed(decimals)}';
  }

  static String _weightDelta(double kg, WeightUnit unit) {
    final converted = WeightConverter.displayWeight(kg.abs(), unit);
    final sign = kg > 0 ? '+' : kg < 0 ? '-' : '';
    return '$sign${converted.toStringAsFixed(1)} ${unit.label}';
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context)=>LayoutBuilder(builder:(context,box){
    final gap=AppUiTokens.of(context).itemGap;
    final scale=MediaQuery.textScalerOf(context).scale(14)/14;
    final columns=box.maxWidth>=132*scale*2+gap?2:1;
    final width=(box.maxWidth-gap*(columns-1))/columns;
    return Wrap(spacing:gap,runSpacing:gap,children:[
      for(final child in children)SizedBox(width:width,child:child),
    ]);
  });
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(constraints:const BoxConstraints(minWidth:100),
      child:CompactMetricValue(label:label,spokenLabel:label,value:value));
  }
}

class _Delta extends StatelessWidget {
  const _Delta({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Text('$label $value', style: Theme.of(context).textTheme.bodySmall);
  }
}


/* A full-size, selectable session chart. The latest session is selected
 * initially; touches and a date picker expose all four recorded metrics. */
class _SelectableExerciseTrend extends StatefulWidget {
  const _SelectableExerciseTrend({
    required this.trend,
    required this.unit,
  });
  final ExerciseProgressTrend trend;
  final WeightUnit unit;

  @override
  State<_SelectableExerciseTrend> createState() =>
      _SelectableExerciseTrendState();
}

class _SelectableExerciseTrendState extends State<_SelectableExerciseTrend> {
  ExerciseTrendMetric selected = ExerciseTrendMetric.estimatedOneRm;
  String? _selectedSessionId;
  bool _zoomed = false;
  final ScrollController _chartScroll = ScrollController();

  @override
  void dispose() {
    _chartScroll.dispose();
    super.dispose();
  }

  double? _value(ExerciseSessionPerformance session) => switch (selected) {
    ExerciseTrendMetric.weight => session.bestWeight,
    ExerciseTrendMetric.repetitions => session.bestReps.toDouble(),
    ExerciseTrendMetric.rir => session.averageRir,
    ExerciseTrendMetric.volume => session.volume,
    ExerciseTrendMetric.estimatedOneRm =>
      session.estimated1RM > 0 ? session.estimated1RM : null,
  };

  String _date(DateTime value) {
    final local = value.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  String _sessionLabel(ExerciseSessionPerformance session) {
    final local = session.date.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final name = session.routineName.isEmpty
        ? 'Entrenamiento libre'
        : session.routineName;
    return '${_date(session.date)} · $hour:$minute · $name';
  }

  String _weight(double value) =>
      FitnessFormatter.formatWeight(value, widget.unit)
          .replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final sessions = widget.trend.sessions;
    if (sessions.isEmpty) {
      return const Text('No hay sesiones con series efectivas');
    }

    // Session IDs remain stable after switching metric/period.
    final selectedId = sessions.any(
      (s) => s.sessionId == _selectedSessionId,
    ) ? _selectedSessionId! : sessions.last.sessionId;
    final detail = sessions.firstWhere((s) => s.sessionId == selectedId);
    // Missing RIR is NOT zero; never fabricate a chart point.
    final allPlotted = sessions.where((s) => _value(s)?.isFinite == true).toList();
    final sampled = ExerciseProgressCalculator.chartSampleIndices(allPlotted.map((s)=>_value(s)!).toList(),widget.trend.chartPointLimit,selected:allPlotted.indexWhere((s)=>s.sessionId==selectedId));
    final plotted=sampled.map((i)=>allPlotted[i]).toList();
    final weighted = selected == ExerciseTrendMetric.weight ||
        selected == ExerciseTrendMetric.estimatedOneRm || selected == ExerciseTrendMetric.volume;
    final values = plotted.map((s) => (
      date: s.date, value: weighted
        ? WeightConverter.displayWeight(_value(s)!,widget.unit) : _value(s)!,
    )).toList(growable: false);
    final axisUnit = selected==ExerciseTrendMetric.volume ? '${widget.unit.label}·reps' : weighted ? widget.unit.label :
        selected == ExerciseTrendMetric.repetitions ? 'reps' : 'RIR';
    final highlight = plotted.indexWhere((s) => s.sessionId == selectedId);
    final scheme = Theme.of(context).colorScheme;
    final scale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Métrica del gráfico',
            style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 6),
        DropdownButton<ExerciseTrendMetric>(
          key: const ValueKey('progress_exercise_trend_selector'),
          value: selected,
          isExpanded: true,
          items: [
            for (final metric in ExerciseTrendMetric.values)
              DropdownMenuItem(
                value: metric,
                child: Text(metric.label),
              ),
          ],
          onChanged: (next) {
            if (next != null) {
              setState(() {
                selected = next;
                _zoomed = false;
              });
            }
          },
        ),
        const SizedBox(height: 12),
        if (plotted.isEmpty)
          Text(
            'Sin datos de ${selected.label} registrados',
            style: Theme.of(context).textTheme.bodyMedium,
          )
        else ...[
          Row(children:[
            Expanded(child: Text('Toca un punto para ver la sesión · $axisUnit${plotted.length<allPlotted.length?' · muestra reducida':''}',
              style:AppTypography.bodySmall)),
            if(values.length>1)
              IconButton(key:const ValueKey('progress_exercise_chart_zoom'),
                tooltip:_zoomed?'Ver gráfico completo':'Ampliar gráfico',
                onPressed:()=>setState(()=>_zoomed=!_zoomed),
                icon:Icon(_zoomed?Icons.zoom_out:Icons.zoom_in)),
          ]),
          const SizedBox(height:6),
          LayoutBuilder(builder:(context,constraints){
            final chartWidth = ProgressTimelineGeometry.chartWidth(constraints.maxWidth, values.length, zoomed:_zoomed);
            final geometry=ProgressTimelineGeometry(values,
              leftInset:ProgressTimelineGeometry.leftInsetFor(context));
            final plot=Column(children:[
              GestureDetector(
                behavior:HitTestBehavior.opaque,
                onTapUp:(event){
                  final index=geometry.nearest(event.localPosition,
                    Size(chartWidth,180));
                  setState(()=>_selectedSessionId=plotted[index].sessionId);
                },
                child:Semantics(
                  label:'Gráfico de ${selected.label} por sesión, $axisUnit. Selecciona un punto o la sesión inferior.',
                  child:SizedBox(width:chartWidth,height:180,
                    child:CustomPaint(
                      key:const ValueKey('progress_exercise_trend_plot'),
                      painter:ProgressTimelinePainter(
                        geometry:geometry,selectedPointIndex:highlight,
                        lineColor:AppColors.of(context).primary,
                        gridColor:ProgressChartStyle.gridColor(context),
                        surface:AppColors.of(context).surface,
                        axisStyle:ProgressChartStyle.axisText(context).copyWith(fontSize:12),
                        scaler:MediaQuery.textScalerOf(context),
                      )))),
              ),
              const SizedBox(height:4),
              Row(children:[
                Expanded(child:Text(_date(plotted.first.date),style:AppTypography.labelSmall)),
                if(plotted.length>1)Expanded(child:Text(_date(plotted.last.date),
                  textAlign:TextAlign.end,style:AppTypography.labelSmall)),
              ]),
            ]);
            if(!_zoomed)return plot;
            return SingleChildScrollView(
              key:const ValueKey('progress_exercise_trend_scroll'),
              controller:_chartScroll,scrollDirection:Axis.horizontal,
              child:SizedBox(width:chartWidth,child:plot));
          }),
        ],
        const SizedBox(height: 16),
        Text('Sesión seleccionada',
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        DropdownButton<String>(
          key: const ValueKey('progress_exercise_session_selector'),
          value: selectedId,
          isExpanded: true,
          items: [
            for (final session in sessions.reversed)
              DropdownMenuItem(
                value: session.sessionId,
                child: Text(
                  _sessionLabel(session),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (id) {
            if (id != null) setState(() => _selectedSessionId = id);
          },
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns =
                constraints.maxWidth >= (148.0 * scale * 2 + 8);
            final tileWidth = twoColumns
                ? (constraints.maxWidth - 8) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SizedBox(
                  width: tileWidth,
                  child: _SessionValueTile(
                    label: 'Peso máximo',
                    value: _weight(detail.bestWeight),
                    key: const ValueKey('progress_session_weight'),
                  ),
                ),
                SizedBox(
                  width: tileWidth,
                  child: _SessionValueTile(
                    label: 'Reps con peso máximo',
                    value: '${detail.bestReps}',
                    key: const ValueKey('progress_session_reps'),
                  ),
                ),
                SizedBox(
                  width: tileWidth,
                  child: _SessionValueTile(
                    label: 'RIR medio',
                    value: detail.averageRir == null
                        ? 'Sin registrar'
                        : detail.averageRir!.toStringAsFixed(1)
                            .replaceAll('.', ','),
                    key: const ValueKey('progress_session_rir'),
                  ),
                ),
                SizedBox(
                  width: tileWidth,
                  child: _SessionValueTile(
                    label: 'e1RM máximo',
                    value: detail.estimated1RM > 0
                        ? _weight(detail.estimated1RM)
                        : 'Sin estimación',
                    key: const ValueKey('progress_session_e1rm'),
                  ),
                ),
                SizedBox(width:tileWidth,child:_SessionValueTile(label:'Volumen',value:FitnessFormatter.formatVolume(detail.volume,widget.unit))),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        Text(
          'Resumen de la sesión · ${detail.completedWorkingSets} '
          '${detail.completedWorkingSets == 1 ? 'serie efectiva' : 'series efectivas'}. '
          'Peso y reps corresponden a la serie de mayor carga; RIR es el promedio y e1RM puede proceder de otra serie. El historial muestra cada serie.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _SessionValueTile extends StatelessWidget {
  const _SessionValueTile({super.key, required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return CompactMetricValue(label:label,spokenLabel:label,value:value);
  }
}

class _InfoMessage extends StatelessWidget {
  const _InfoMessage({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}


class _SideComparison extends StatelessWidget {
  const _SideComparison({required this.summary,required this.records,required this.unit});
  final UnilateralProgressSummary summary,records;
  final WeightUnit unit;
  String w(double? v)=>v==null?'—':FitnessFormatter.formatWeight(v,unit);
  String volume(double? v)=>v==null?'—':FitnessFormatter.formatVolume(v,unit);
  @override
  Widget build(BuildContext context){
    final rows=[
      ('', 'Izquierda','Derecha'),
      ('e1RM',w(summary.leftEstimated1RM),w(summary.rightEstimated1RM)),
      ('Volumen',volume(summary.leftVolume),volume(summary.rightVolume)),
      ('Mejor e1RM histórico',w(records.bestLeftEstimated1RM),w(records.bestRightEstimated1RM)),
      ('Volumen máximo histórico',volume(records.bestLeftVolume),volume(records.bestRightVolume)),
    ];
    return Column(children:[
      for(final row in rows)
        Padding(padding:EdgeInsets.symmetric(vertical:AppUiTokens.of(context).compactPadding/2),
          child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Expanded(flex:3,child:Text(row.$1,style:AppTypography.labelSmall)),
            Expanded(flex:3,child:Text(row.$2,textAlign:TextAlign.center,style:AppTypography.bodySmall)),
            Expanded(flex:3,child:Text(row.$3,textAlign:TextAlign.center,style:AppTypography.bodySmall)),
          ])),
      Text('— Sin dato registrado por lado',style:AppTypography.bodySmall),
    ]);
  }
}

class _SideTrend extends StatefulWidget {
  const _SideTrend({required this.trend,required this.unit});
  final ExerciseProgressTrend trend;
  final WeightUnit unit;
  @override
  State<_SideTrend> createState()=>_SideTrendState();
}

class _SideTrendState extends State<_SideTrend>{
  bool _zoomed=false;
  @override
  Widget build(BuildContext context){
    final trend=widget.trend;
    final unit=widget.unit;
    final sessions=trend.sessions;
    if(!sessions.any((s)=>s.leftEstimated1RM!=null||s.rightEstimated1RM!=null))return const Text('Sin estimaciones por lado para graficar.');
    final indices=ExerciseProgressCalculator.chartSampleIndices(sessions.map((s)=>math.max(s.leftEstimated1RM??0,s.rightEstimated1RM??0)).toList(),trend.chartPointLimit);
    final chosen=indices.map((i)=>sessions[i]).toList();
    final points=<({DateTime date,double value})>[];
    final left=<int?>[],right=<int?>[];
    for(final session in chosen){
      if(session.leftEstimated1RM!=null){left.add(points.length);points.add((date:session.date,value:WeightConverter.displayWeight(session.leftEstimated1RM!,unit)));}else{left.add(null);}
      if(session.rightEstimated1RM!=null){right.add(points.length);points.add((date:session.date,value:WeightConverter.displayWeight(session.rightEstimated1RM!,unit)));}else{right.add(null);}
    }
    if(points.isEmpty)return const Text('Sin estimaciones por lado en la muestra.');
    final colors=AppColors.of(context);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[Expanded(child:Text('Evolución de e1RM por lado',style:AppTypography.labelMedium)),
        if(chosen.length>1) IconButton(key:const ValueKey('progress_side_chart_zoom'),
          tooltip:_zoomed?'Ver comparación completa':'Ampliar comparación',
          onPressed:()=>setState(()=>_zoomed=!_zoomed),icon:Icon(_zoomed?Icons.zoom_out:Icons.zoom_in)),
      ]),
      Wrap(spacing:AppSpacing.md,children:[
        Text('━ Izquierda',style:AppTypography.bodySmall.copyWith(color:colors.primary)),
        Text('┄ Derecha',style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
      ]),
      LayoutBuilder(builder:(context,limits){
        final width=ProgressTimelineGeometry.chartWidth(limits.maxWidth,chosen.length,zoomed:_zoomed);
        final plot=SizedBox(width:width,child:Column(children:[
          SizedBox(height:170,width:width,child:Semantics(label:'e1RM por lado en ${unit.label}. Las líneas tienen la misma escala. Los huecos son datos ausentes.',
            child:CustomPaint(key:const ValueKey('progress_side_chart_plot'),painter:SideProgressTimelinePainter(
              geometry:ProgressTimelineGeometry(points,leftInset:ProgressTimelineGeometry.leftInsetFor(context),
                rangeStart:chosen.first.date,rangeEnd:chosen.last.date),
              left:left,right:right,lineColor:colors.primary,otherColor:colors.textSecondary,
              gridColor:ProgressChartStyle.gridColor(context),surface:colors.surface,
              axisStyle:ProgressChartStyle.axisText(context),scaler:MediaQuery.textScalerOf(context),
            )))),
          Row(children:[Expanded(child:Text(_ExerciseInsightCard._date(chosen.first.date),style:AppTypography.labelSmall)),
            if(chosen.length>1)Expanded(child:Text(_ExerciseInsightCard._date(chosen.last.date),textAlign:TextAlign.end,style:AppTypography.labelSmall))]),
        ]));
        return _zoomed?SingleChildScrollView(key:const ValueKey('progress_side_chart_scroll'),scrollDirection:Axis.horizontal,child:plot):plot;
      }),
    ]);
  }
}
