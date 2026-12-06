import 'package:gym_tracker/core/theme/components/app_section_header.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:gym_tracker/core/theme/components/app_history_picker.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/exercise_record_summary.dart';
import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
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
    this.nameInAppBar=false,
    this.onOpenSession,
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
  final bool nameInAppBar;
  final void Function(Exercise,String)? onOpenSession;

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

  static const _directoryOrders=[ExerciseProgressOrder.recent,ExerciseProgressOrder.alphabetical,ExerciseProgressOrder.sessions];
  bool _filterOpen=false;
  Future<void> _openCompactFilters(List<String> muscles) async {
    if(_filterOpen)return;
    _filterOpen=true;
    MobileKeyboard.dismiss();
    var order=_order;
    String? muscle=muscles.contains(_muscle)?_muscle:null;
    try{
      final result=await BottomActionSheet.open<({ExerciseProgressOrder order,String? muscle})>(
        context:context,builder:(_)=>StatefulBuilder(builder:(ctx,update)=>AppFilterSheet(
          title:'Filtrar ejercicios',activeCount:(order==ExerciseProgressOrder.recent?0:1)+(muscle==null?0:1),
          resetEnabled:order!=ExerciseProgressOrder.recent||muscle!=null,
          onReset:()=>update((){order=ExerciseProgressOrder.recent;muscle=null;}),
          onApply:()=>Navigator.pop(ctx,(order:order,muscle:muscle)),
          content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text('Ordenar por',style:AppTypography.labelMedium),
            SizedBox(height:AppUiTokens.of(ctx).itemGap/2),
            Wrap(spacing:AppSpacing.xs,runSpacing:AppSpacing.xxs,children:[
              for(final option in _directoryOrders)
                AppFilterChoice(key:ValueKey('progress_order_${option.name}'),label:Text(option.label),
                  selected:order==option,onSelected:(_)=>update(()=>order=option)),
            ]),
            SizedBox(height:AppUiTokens.of(ctx).itemGap),
            AppFilterField<String?>(compact:true,label:'Grupo muscular',value:muscle,
              options:[const DropdownMenuItem<String?>(value:null,child:Text('Todos los músculos')),
                for(final group in muscles)DropdownMenuItem<String?>(value:group,child:Text(group,overflow:TextOverflow.ellipsis))],
              onChanged:(v)=>update(()=>muscle=v)),
          ]),
        )));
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
    _muscle=selectedMuscle;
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
      firstSessionCount:a.trend.sessionCount,secondSessionCount:b.trend.sessionCount,
    ));

    if(entries.isEmpty&&widget.useSharedPeriod&&widget.initialExerciseId==null){
      return ListView(padding:AppUiTokens.of(context).pageInsets(),children:[
        AppEmptyState(key:const ValueKey('progress_exercises_empty'),icon:Icons.fitness_center,
          title:'Tus ejercicios registrados',description:'Tus ejercicios aparecerán aquí cuando registres tus primeras series efectivas.',
          actionLabel:'Ir a Entrenar',onAction:widget.onOpenTraining,
          features:const ['Evolución de fuerza','Récords personales','Historial de sesiones']),
      ]);
    }
    if(widget.initialExerciseId!=null){
      final ui=AppUiTokens.of(context);
      final entry=entries.isEmpty?null:entries.first;
      final lifetime=analyticsCache.trend(analytics.ExerciseAnalyticsRequest(
        widget.initialExerciseId!,period:analytics.ProgressPeriod(to:endExclusive,maxChartPoints:48)));
      final historicalExercise=exercises.where((e)=>e.id==widget.initialExerciseId).firstOrNull;
      return ListView(
        key:const ValueKey('focused_exercise_scroll'),
        padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets(top:ui.itemGap,bottom:ui.sectionGap)),
        children:[
          const AppSectionHeader(title:'Evolución y sesiones'),
          SizedBox(height:ui.itemGap),
          if(entry==null)...[
            _periodField(_period,(v)=>setState(()=>_period=v)),
            const Padding(padding:EdgeInsets.symmetric(vertical:24),child:Text('No hay series efectivas en este período.')),
            if(historicalExercise!=null&&widget.onOpenHistory!=null)TextButton.icon(
              onPressed:()=>widget.onOpenHistory!(historicalExercise),icon:const Icon(Icons.history),label:const Text('Ver historial completo')),
          ]else _ExerciseInsightCard(
            entry:entry,unit:settings.weightUnit,lifetime:lifetime,
            permanentlyExpanded:true,nameInAppBar:widget.nameInAppBar,
            period:_period,onPeriodChanged:(v)=>setState(()=>_period=v),
            onOpenHistory:widget.onOpenHistory,onOpenExercise:widget.onOpenExercise,
            onOpenSession:widget.onOpenSession==null?null:(id)=>widget.onOpenSession!(entry.exercise,id)),
        ]);
    }
    Widget directoryHeader()=>Padding(
            padding:AppUiTokens.of(context).pageInsets(bottom:AppSpacing.xs),
            child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              AppSectionHeader(title:'Tus ejercicios',subtitle:'${entries.length} ejercicios con historial'),
              SizedBox(height:AppUiTokens.of(context).itemGap),
              Row(children:[
                Expanded(child:AppSearchField(key:const ValueKey('progress_exercises_search'),
                  controller:_compactSearchController,focusNode:_searchFocus,showClear:false,
                  hint:'Buscar ejercicio',onChanged:(value)=>setState(()=>_search=value))),
                AppFilterButton(key:const ValueKey('progress_exercises_toggle_filters'),
                  count:(_order==ExerciseProgressOrder.recent?0:1)+(selectedMuscle==null?0:1),
                  onPressed:()=>_openCompactFilters(muscles)),
              ]),
              KeyboardFieldNavigation(fields:[_searchFocus]),
              if(_order==ExerciseProgressOrder.recent&&selectedMuscle==null)
                Text('Recientes · Todos los músculos${search.isEmpty?'':' · ${matching.length} resultados'}',style:AppTypography.bodySmall.copyWith(color:AppColors.of(context).textSecondary))
              else ...[
                AppFilterSummaryBar(labels:[if(_order!=ExerciseProgressOrder.recent)_order.label,if(selectedMuscle!=null)selectedMuscle],
                  onRemove:(i)=>setState((){if(i==0&&_order!=ExerciseProgressOrder.recent){_order=ExerciseProgressOrder.recent;}else{_muscle=null;}})),
                Text('${matching.length} ejercicios',style:AppTypography.bodySmall),
              ],
            ]),
          );
    // The primary route scrolls header, filters and results together. The
    // compatibility panel retains its existing expandable-card controls.
    if(widget.useSharedPeriod&&widget.onOpenPerformance!=null) {
      final ui=AppUiTokens.of(context);
      return ListView.builder(
        key:const ValueKey('progress_exercise_directory'),
        keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
        padding:SecondaryScreenInsets.scrollPadding(context,EdgeInsets.only(bottom:ui.sectionGap)),
        itemCount:matching.isEmpty?2:matching.length+1,
        itemBuilder:(context,index) {
          if(index==0)return directoryHeader();
          if(matching.isEmpty)return Padding(padding:ui.pageInsets(),child:AppEmptyState(
            icon:Icons.search_off,title:'Sin coincidencias',description:'Cambia la búsqueda o los filtros.',
            actionLabel:'Restablecer filtros',onAction:(){_compactSearchController.clear();setState((){_search='';_order=ExerciseProgressOrder.recent;_muscle=null;});}));
          final entry=matching[index-1];
          return Padding(padding:ui.pageInsets(top:0,bottom:ui.itemGap),child:ExerciseRecordSummary(
            key:ValueKey('progress_exercise_${entry.exercise.id}'),name:entry.exercise.name,
            muscle:groupFor(entry.exercise),session:entry.trend.latestSession!,unit:settings.weightUnit,
            onTap:()=>widget.onOpenPerformance!(entry.exercise)));
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.useSharedPeriod && widget.initialExerciseId == null)
          directoryHeader()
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
              AppFilterField<ExerciseProgressOrder>(controlKey:const ValueKey('progress_exercises_sort'),
                compact:true,label:'Orden',value:_order,options:[
                  for(final option in ExerciseProgressOrder.values)DropdownMenuItem(value:option,
                    child:Text(option.label,overflow:TextOverflow.ellipsis))],
                onChanged:(next){if(next!=null)setState(()=>_order=next);}),
              SizedBox(height:AppUiTokens.of(context).itemGap),
              AppFilterField<String?>(controlKey:const ValueKey('progress_exercises_muscle'),
                compact:true,label:'Grupo muscular',value:selectedMuscle,options:[
                  const DropdownMenuItem<String?>(value:null,child:Text('Todos los músculos')),
                  for(final group in muscles)DropdownMenuItem<String?>(value:group,child:Text(group,overflow:TextOverflow.ellipsis))],
                onChanged:(v)=>setState(()=>_muscle=v)),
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
                            key:ValueKey('insight_card_${entry.exercise.id}'),
                            entry: entry,
                            unit: settings.weightUnit,
                            lifetime: lifetime,
                            onOpenExercise: widget.onOpenExercise,
                            onOpenHistory: widget.onOpenHistory,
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

Widget _periodField(ProgressPeriod period,ValueChanged<ProgressPeriod> onChanged)=>AppFilterField<ProgressPeriod>(
  compact:true,controlKey:const ValueKey('progress_exercise_period'),label:'Período',value:period,
  options:[for(final option in ProgressPeriod.values)DropdownMenuItem(value:option,child:Text(option.label))],
  onChanged:(v){if(v!=null)onChanged(v);});

class _ExerciseInsightCard extends StatelessWidget {
  const _ExerciseInsightCard({
    super.key,
    required this.entry,
    required this.unit,
    required this.lifetime,
    this.onOpenExercise,
    this.onOpenHistory,
    this.permanentlyExpanded = false,
    this.nameInAppBar=false,
    this.period,this.onPeriodChanged,this.onOpenSession,
  });

  final _ProgressEntry entry;
  final WeightUnit unit;
  final ExerciseProgressTrend lifetime;
  final ValueChanged<Exercise>? onOpenExercise;
  final ValueChanged<Exercise>? onOpenHistory;
  final bool permanentlyExpanded,nameInAppBar;
  final ProgressPeriod? period;
  final ValueChanged<ProgressPeriod>? onPeriodChanged;
  final ValueChanged<String>? onOpenSession;

  @override
  Widget build(BuildContext context) {
    final trend = entry.trend;
    final latest = trend.latestSession!;
    final comparison = trend.latestComparison;
    // Do not claim an e1RM trend when either observation has no estimate.
    final recordedDelta = comparison?.comparableWeightDelta;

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

          SizedBox(height:AppUiTokens.of(context).itemGap),
          _SelectableExerciseTrend(trend: trend, unit: unit,
            exerciseName:entry.exercise.name,period:period,onPeriodChanged:onPeriodChanged,onOpenSession:onOpenSession),

          SizedBox(height:AppUiTokens.of(context).sectionGap),
          _ExerciseRecords(trend:trend,lifetime:lifetime,unit:unit),
          SizedBox(height:AppUiTokens.of(context).sectionGap),
          PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text('Comparación entre sesiones',style:AppTypography.headlineSmall),
            if(comparison==null)const Text('Sin sesión anterior comparable.')
            else ...[
              Text('${AppDateText.short(comparison.latest.date)} frente al ${AppDateText.short(comparison.previous.date)}',style:AppTypography.bodySmall),
              SizedBox(height:AppUiTokens.of(context).itemGap),
              _Delta(label:'Carga',value:_weightDelta(comparison.comparableWeightDelta,unit)),
              _Delta(label:'Reps con carga máxima',value:_signed(comparison.comparableRepsDelta?.toDouble(),0)),
              _Delta(label:'RIR medio',value:_signed(comparison.rirDelta,1)),
              _Delta(label:'e1RM estimado',value:_weightDelta(comparison.comparableEstimated1RmDelta,unit)),
              _Delta(label:'Volumen',value:_volumeDelta(comparison.comparableVolumeDelta,unit)),
              Text('Las variaciones describen los registros, no una recomendación de carga.',style:AppTypography.bodySmall),
            ],
          ])),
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
                    '${_date(session.date)} · ${recordedExercisePair(session,unit)}${session.averageRir == null ? '' : ' · RIR ${session.averageRir!.toStringAsFixed(1)}'}',
                  ),
                  trailing: Text(
                    session.estimated1RM>0?FitnessFormatter.formatWeight(session.estimated1RM,unit).replaceAll('.',','):'Sin estimación',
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
                PremiumCard(key:ValueKey('progress_exercise_${entry.exercise.id}'),child:Column(
                  crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                    if(!nameInAppBar)Text(entry.exercise.name,style:AppTypography.headlineMedium),
                    Text('${entry.exercise.muscleGroup} · ${lifetime.sessionCount} sesiones registradas',style:AppTypography.bodySmall),
                    SizedBox(height:AppUiTokens.of(context).itemGap),
                    Text(latest.usesLimitingSide?'Última sesión · Referencia por lado':'Última sesión del período · Carga registrada',style:AppTypography.bodySmall),
                    Text(recordedExercisePair(latest,unit),style:AppTypography.headlineMedium.copyWith(color:AppColors.of(context).primary)),
                    Text('${AppDateText.short(latest.date)} · ${latest.routineName.isEmpty?'Entrenamiento libre':latest.routineName}',style:AppTypography.bodySmall),
                    Text(comparison==null?'Sin comparación':'Carga vs. anterior: ${_weightDelta(comparison.comparableWeightDelta,unit)}',style:AppTypography.bodySmall),
                  ])),
                Padding(
                  padding: EdgeInsets.only(top:AppUiTokens.of(context).itemGap,bottom:AppUiTokens.of(context).cardPadding),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: details,
                  ),
                ),
              ],
            )
          : ExpansionTile(
              key: ValueKey('progress_exercise_${entry.exercise.id}'),
              tilePadding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 4),
              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        leading: const Icon(Icons.history_rounded),
        title: Text(
          entry.exercise.name,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        shape:const Border(),collapsedShape:const Border(),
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
              'Última sesión: ${recordedExercisePair(latest,unit)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              recordedDelta == null
                  ? 'Sin comparación'
                  : 'Carga vs. anterior: ${_weightDelta(recordedDelta, unit)}',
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

  static String _date(DateTime value)=>AppDateText.full(value);

  static String _signed(double? value,int decimals){
    if(value==null||!value.isFinite)return 'Sin comparación';
    final magnitude=value.abs().toStringAsFixed(decimals);
    if(double.parse(magnitude)==0)return 'Sin cambio';
    return '${value<0?'-':'+'}${magnitude.replaceAll('.',',')}';
  }
  static String _weightDelta(double? kg,WeightUnit unit)=>kg==null||!kg.isFinite?'Sin comparación':FitnessFormatter.formatWeightChange(kg,unit);
  static String _volumeDelta(double? kg,WeightUnit unit){
    if(kg==null||!kg.isFinite)return 'Sin comparación';
    if(WeightConverter.displayWeight(kg.abs(),unit).toStringAsFixed(1)=='0.0')return 'Sin cambio';
    return '${kg<0?'-':'+'}${FitnessFormatter.formatRecordedVolume(kg.abs(),unit)}';
  }
}

/// One record surface for the period and lifetime, with estimates explicitly
/// secondary. The original Core observation and its date stay together.
class _ExerciseRecords extends StatefulWidget {
  const _ExerciseRecords({required this.trend,required this.lifetime,required this.unit});
  final ExerciseProgressTrend trend,lifetime;
  final WeightUnit unit;
  @override
  State<_ExerciseRecords> createState()=>_ExerciseRecordsState();
}
class _ExerciseRecordsState extends State<_ExerciseRecords> {
  bool _historical=false;
  @override
  Widget build(BuildContext context) {
    final ui=AppUiTokens.of(context);
    final source=_historical?widget.lifetime:widget.trend;
    final best=source.bestRecordedLoadSession;
    final estimate=source.bestRecorded1RM;
    final estimateAt=source.bestRecorded1RMAt;
    return PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text('Registros del ejercicio',style:AppTypography.headlineSmall),
      SizedBox(height:ui.itemGap),
      LayoutBuilder(builder:(context,limits)=>SegmentedButton<bool>(
        key:const ValueKey('progress_records_scope'),
        direction:limits.maxWidth<240||MediaQuery.textScalerOf(context).scale(14)>19?Axis.vertical:Axis.horizontal,
        segments:const [
          ButtonSegment(value:false,label:Text('Del período')),
          ButtonSegment(value:true,label:Text('Históricos')),
        ],
        selected:{_historical},showSelectedIcon:false,
        onSelectionChanged:(value)=>setState(()=>_historical=value.single),
      )),
      SizedBox(height:ui.itemGap),
      Text(best?.usesLimitingSide==true?'Mayor referencia por lado':'Mayor carga registrada',style:AppTypography.bodySmall),
      Text(best==null?'Sin datos':recordedExercisePair(best,widget.unit),key:const ValueKey('progress_best_recorded_pair'),
        style:AppTypography.headlineMedium.copyWith(color:AppColors.of(context).primary)),
      if(best!=null)Text(AppDateText.full(best.date),style:AppTypography.bodySmall),
      SizedBox(height:ui.itemGap),
      _MetricGrid(children:[
        _Metric(label:'Reps máximas',value:source.maxRecordedReps>0?'${source.maxRecordedReps} reps':'Sin datos'),
        _Metric(label:'Volumen máx. por serie',value:source.hasRecordedSetVolume?FitnessFormatter.formatRecordedVolume(source.bestSetVolume,widget.unit):'Sin datos'),
        _Metric(label:'Sesiones',value:'${source.sessionCount}'),
      ]),
      if(estimate>0)...[
        SizedBox(height:ui.itemGap),
        const Divider(),
        Text(_historical?'Mejor e1RM histórico':'e1RM estimado del período',style:AppTypography.bodySmall),
        Text(FitnessFormatter.formatWeight(estimate,widget.unit).replaceAll('.',','),style:AppTypography.bodyMedium),
        Text(estimateAt==null?'Estimación matemática':'Estimación · ${AppDateText.full(estimateAt)}',style:AppTypography.bodySmall),
      ],
    ]));
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context)=>AppMetricGroup(
    minTileWidth:132, children:children,
  );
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
  const _Delta({super.key,required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(padding:EdgeInsets.symmetric(vertical:AppUiTokens.of(context).itemGap/2),child:Row(
      crossAxisAlignment:CrossAxisAlignment.start,children:[Expanded(child:Text(label,style:AppTypography.bodySmall)),
        SizedBox(width:AppUiTokens.of(context).itemGap),Flexible(child:Text(value,textAlign:TextAlign.end,style:AppTypography.bodySmall))]));
  }
}


/* A full-size, selectable session chart. The latest session is selected
 * initially; touches and a date picker expose all four recorded metrics. */
class _SelectableExerciseTrend extends StatefulWidget {
  const _SelectableExerciseTrend({
    required this.trend,
    required this.unit,required this.exerciseName,this.period,this.onPeriodChanged,this.onOpenSession,
  });
  final ExerciseProgressTrend trend;
  final WeightUnit unit;
  final String exerciseName;
  final ProgressPeriod? period;
  final ValueChanged<ProgressPeriod>? onPeriodChanged;
  final ValueChanged<String>? onOpenSession;

  @override
  State<_SelectableExerciseTrend> createState() =>
      _SelectableExerciseTrendState();
}

class _SelectableExerciseTrendState extends State<_SelectableExerciseTrend> {
  ExerciseTrendMetric selected = ExerciseTrendMetric.weight;
  bool _pickerOpen=false;
  String? _selectedSessionId;
  bool _zoomed = false;
  final ScrollController _chartScroll = ScrollController();

  @override
  void dispose() {
    _chartScroll.dispose();
    super.dispose();
  }

  double? _value(ExerciseSessionPerformance session) => switch (selected) {
    ExerciseTrendMetric.weight => session.recordedWeight,
    ExerciseTrendMetric.repetitions => session.recordedReps?.toDouble(),
    ExerciseTrendMetric.rir => session.averageRir,
    ExerciseTrendMetric.volume => session.recordedVolume,
    ExerciseTrendMetric.estimatedOneRm =>
      session.estimated1RM > 0 ? session.estimated1RM : null,
  };

  String _date(DateTime value)=>AppDateText.short(value);

  String _routine(ExerciseSessionPerformance s)=>s.routineName.isEmpty?'Entrenamiento libre':s.routineName;
  Future<void> _pick(String selectedId)async{
    if(_pickerOpen)return;
    _pickerOpen=true;
    try{
      final id=await AppHistoryPicker.show<ExerciseSessionPerformance>(context,picker:AppHistoryPicker<ExerciseSessionPerformance>(
        title:'Seleccionar sesión',contextLabel:widget.exerciseName,items:widget.trend.sessions.reversed.toList(),
        selectedId:selectedId,idOf:(s)=>s.sessionId,dateOf:(s)=>s.date,titleOf:_routine,
        subtitleOf:(s)=>'${s.completedWorkingSets} series · ${recordedExercisePair(s,widget.unit)}',
        searchOf:_routine));
      if(mounted&&id!=null&&widget.trend.sessions.any((s)=>s.sessionId==id))setState(()=>_selectedSessionId=id);
    }finally{_pickerOpen=false;}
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
    _selectedSessionId=selectedId;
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumCard(key:const ValueKey('progress_evolution_card'),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('Evolución',style:AppTypography.headlineSmall),
        if(widget.period!=null&&widget.onPeriodChanged!=null)...[
          SizedBox(height:AppUiTokens.of(context).itemGap),
          _periodField(widget.period!,widget.onPeriodChanged!),
        ],
        SizedBox(height:AppUiTokens.of(context).itemGap),
        AppFilterField<ExerciseTrendMetric>(compact:true,controlKey:const ValueKey('progress_exercise_trend_selector'),
          label:'Métrica del gráfico',value:selected,
          options:[for(final metric in ExerciseTrendMetric.values)DropdownMenuItem(value:metric,
            child:Text(metric==ExerciseTrendMetric.weight?'Carga registrada':metric==ExerciseTrendMetric.estimatedOneRm?'e1RM estimado':metric.label))],
          onChanged:(next){if(next!=null)setState((){selected=next;_zoomed=false;});}),
        if(selected==ExerciseTrendMetric.estimatedOneRm||selected==ExerciseTrendMetric.rir||selected==ExerciseTrendMetric.volume)
          Padding(padding:EdgeInsets.only(top:AppUiTokens.of(context).itemGap/2),
            child:Text(switch(selected){
              ExerciseTrendMetric.estimatedOneRm=>'Estimación matemática, no una carga levantada ni una recomendación.',
              ExerciseTrendMetric.rir=>'RIR: repeticiones en reserva registradas.',
              ExerciseTrendMetric.volume=>'Volumen: carga registrada × repeticiones; no equivale a una carga levantada.',
              _=>'',
            },style:AppTypography.bodySmall)),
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
        ])),
        SizedBox(height:AppUiTokens.of(context).sectionGap),
        Text('Sesión seleccionada',style:AppTypography.headlineSmall),
        SizedBox(height:AppUiTokens.of(context).itemGap),
        PremiumCard(key:const ValueKey('progress_selected_session_card'),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const SizedBox(height: 8),
        ListTile(key:const ValueKey('progress_exercise_session_selector'),contentPadding:EdgeInsets.zero,
          title:Text(AppDateText.full(detail.date),key:ValueKey('progress_selected_${detail.sessionId}')),subtitle:Text('${AppDateText.clock(detail.date.toLocal().hour*60+detail.date.toLocal().minute)} · ${_routine(detail)}'),
          trailing:const Icon(Icons.expand_more),onTap:()=>_pick(selectedId)),
        const SizedBox(height: 10),
        AppMetricGroup(minTileWidth:148, gap:8, children: [
                _SessionValueTile(
                    label: detail.usesLimitingSide?'Referencia de carga por lado':'Peso máximo',
                    value: detail.recordedWeight==null?'Sin datos':_weight(detail.recordedWeight!),
                    key: const ValueKey('progress_session_weight'),
                  ),
                _SessionValueTile(
                    label: detail.usesLimitingSide?'Reps de la referencia':'Reps con peso máximo',
                    value: detail.recordedReps?.toString()??'Sin datos',
                    key: const ValueKey('progress_session_reps'),
                  ),
                _SessionValueTile(
                    label: 'RIR medio',
                    value: detail.averageRir == null
                        ? 'Sin registrar'
                        : detail.averageRir!.toStringAsFixed(1)
                            .replaceAll('.', ','),
                    key: const ValueKey('progress_session_rir'),
                  ),
                _SessionValueTile(label:'Volumen',value:detail.recordedVolume==null?'Sin datos':FitnessFormatter.formatRecordedVolume(detail.recordedVolume!,widget.unit)),
        ]),
        SizedBox(height:AppUiTokens.of(context).itemGap),
        _Delta(key:const ValueKey('progress_session_e1rm'),label:'e1RM estimado',
          value:detail.estimated1RM>0?_weight(detail.estimated1RM):'Sin estimación'),
        if(widget.onOpenSession!=null)TextButton.icon(onPressed:()=>widget.onOpenSession!(selectedId),
          icon:const Icon(Icons.history),label:const Text('Ver series registradas')),
        const SizedBox(height: 8),
        Text(
          'Resumen de la sesión · ${detail.completedWorkingSets} '
          '${detail.completedWorkingSets == 1 ? 'serie efectiva' : 'series efectivas'}. '
          '${detail.usesLimitingSide?'La carga y reps representan la referencia del lado limitante. ':'Carga y reps proceden de la misma serie. '}RIR y e1RM pueden resumir otras series.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        ])),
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
  String volume(double? v)=>v==null?'—':FitnessFormatter.formatRecordedVolume(v,unit);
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
