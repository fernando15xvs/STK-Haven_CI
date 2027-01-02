import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/features/workout/application/equipment_comparison_policy.dart';
import 'package:core/features/exercises/application/gym_context.dart';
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
import 'package:core/domain/models/workout_session.dart';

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
    this.onOpenScopedPerformance,
    this.initialGymKey,this.initialModality,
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
  final void Function(Exercise,String?,RecordedSeriesModality?)? onOpenScopedPerformance;
  final String? initialGymKey;
  final RecordedSeriesModality? initialModality;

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

enum _RecordKind {
  all('Todos'), conventional('Bilaterales'),
  detailed('Unilaterales por lado'), shared('Unilaterales compartidos');
  const _RecordKind(this.label);
  final String label;
  RecordedSeriesModality? get modality=>switch(this){
    _RecordKind.all=>null,
    _RecordKind.conventional=>RecordedSeriesModality.bilateral,
    _RecordKind.detailed=>RecordedSeriesModality.unilateralBySide,
    _RecordKind.shared=>RecordedSeriesModality.unilateralShared,
  };
  ExerciseProgressTrend? scope(ExerciseProgressTrend trend)=>
      modality==null?trend:trend.trendFor(modality!);
}
class _ProgressExercisesPanelState extends ConsumerState<ProgressExercisesPanel> {
  ProgressPeriod _period = ProgressPeriod.days90;
  String? _focusedEquipment;
  String? _focusedGym;
  ExerciseProgressOrder _order = ExerciseProgressOrder.recent;
  String? _muscle;
  String? _gymKey;
  String? _equipmentId;
  _RecordKind _recordKind=_RecordKind.all;
  String _search = '';
  bool _filtersExpanded = false;
  final _searchFocus = FocusNode();
  final TextEditingController _compactSearchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.initialExerciseId != null) _period = ProgressPeriod.all;
    _focusedGym=widget.initialGymKey;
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

  bool get _canOpenPerformance=>widget.onOpenPerformance!=null||widget.onOpenScopedPerformance!=null;
  void _openPerformance(Exercise exercise){
    final scoped=widget.onOpenScopedPerformance;
    if(scoped!=null)scoped(exercise,_gymKey,_recordKind.modality);
    else widget.onOpenPerformance?.call(exercise);
  }

  static const _directoryOrders=[ExerciseProgressOrder.recent,ExerciseProgressOrder.alphabetical,ExerciseProgressOrder.sessions];
  bool _filterOpen=false;
  Future<void> _openCompactFilters(List<String> muscles,Map<String,String> gyms,Map<String,String> equipment) async {
    if(_filterOpen)return;
    _filterOpen=true;
    MobileKeyboard.dismiss();
    var order=_order;
    var kind=_recordKind;
    String? muscle=muscles.contains(_muscle)?_muscle:null;
    String? gym=gyms.containsKey(_gymKey)?_gymKey:null;
    String? machine=equipment.containsKey(_equipmentId)?_equipmentId:null;
    try{
      final result=await BottomActionSheet.open<({ExerciseProgressOrder order,String? muscle,_RecordKind kind,String? gym,String? machine})>(
        context:context,builder:(_)=>StatefulBuilder(builder:(ctx,update)=>AppFilterSheet(
          title:'Filtrar ejercicios',activeCount:(order==ExerciseProgressOrder.recent?0:1)+(muscle==null?0:1)+(kind==_RecordKind.all?0:1)+(gym==null?0:1)+(machine==null?0:1),
          resetEnabled:order!=ExerciseProgressOrder.recent||muscle!=null||kind!=_RecordKind.all||gym!=null||machine!=null,
          onReset:()=>update((){order=ExerciseProgressOrder.recent;muscle=null;kind=_RecordKind.all;gym=null;machine=null;}),
          onApply:()=>Navigator.pop(ctx,(order:order,muscle:muscle,kind:kind,gym:gym,machine:machine)),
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
            if(gyms.length>1||gym!=null)...[
              SizedBox(height:AppUiTokens.of(ctx).itemGap),
              AppFilterField<String?>(controlKey:const ValueKey('progress_exercises_gym'),compact:true,label:'Gimnasio',value:gym,
                options:[const DropdownMenuItem<String?>(value:null,child:Text('Todos los gimnasios')),
                  for(final choice in gyms.entries)DropdownMenuItem<String?>(value:choice.key,child:Text(choice.value,overflow:TextOverflow.ellipsis))],
                onChanged:(v)=>update(()=>gym=v)),
            ],
            if(equipment.length>1||machine!=null)...[
              SizedBox(height:AppUiTokens.of(ctx).itemGap),
              AppFilterField<String?>(controlKey:const ValueKey('progress_exercises_equipment'),compact:true,label:'Equipamiento',value:machine,
                options:[const DropdownMenuItem<String?>(value:null,child:Text('Todo el equipamiento')),
                  for(final choice in equipment.entries)DropdownMenuItem<String?>(value:choice.key,child:Text(choice.value,overflow:TextOverflow.ellipsis))],
                onChanged:(v)=>update(()=>machine=v)),
            ],
            if(_canOpenPerformance)...[
              SizedBox(height:AppUiTokens.of(ctx).itemGap),
              AppFilterSection(title:'Tipo de registro',children:[Wrap(spacing:AppSpacing.xs,runSpacing:AppSpacing.xxs,children:[
                for(final option in _RecordKind.values)AppFilterChoice(key:ValueKey('progress_record_kind_${option.name}'),label:Text(option.label),selected:kind==option,onSelected:(_)=>update(()=>kind=option)),
              ])]),
            ],
          ]),
        )));
      if(result!=null&&mounted)setState((){_order=result.order;_muscle=result.muscle;_recordKind=result.kind;_gymKey=result.gym;_equipmentId=result.machine;});
    }finally{_filterOpen=false;}
  }

  @override
  Widget build(BuildContext context) {
    final analyticsCache = ref.watch(analytics.progressAnalyticsCacheProvider);
    final exercises = analyticsCache.recordedExercises(ref.watch(exerciseListProvider));
    final settings = ref.watch(settingsProvider);
    final profiles=ref.watch(gymProfilesProvider);
    final related=widget.initialExerciseId==null?<Exercise>[]:exercises.where((e)=>EquipmentComparisonPolicy.baseId(e.id)==EquipmentComparisonPolicy.baseId(widget.initialExerciseId!)).toList();
    final focusedId=related.any((e)=>e.id==_focusedEquipment)?_focusedEquipment:related.any((e)=>e.id==widget.initialExerciseId)||related.isEmpty?widget.initialExerciseId:related.first.id;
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
          exercise.id != focusedId) {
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
    final directoryScope=widget.useSharedPeriod&&widget.initialExerciseId==null;
    final recordedGyms=directoryScope?analyticsCache.recordedGymChoices(entries.map((e)=>e.trend)):<String,String>{};
    final visibleGymNames=<String,String>{for(final entry in recordedGyms.entries)
      entry.key:entry.key.isEmpty?entry.value:profiles.displayGym(entry.value)};
    final gymChoices=<String,String>{for(final entry in visibleGymNames.entries)
      entry.key:visibleGymNames.values.where((v)=>v==entry.value).length>1
        ?'${entry.value} (${recordedGyms[entry.key]})':entry.value};
    final exerciseNames={for(final exercise in exercises)exercise.id:exercise.name};
    String equipmentKey(Exercise e)=>GymProfiles.namedMachine(e.id)?EquipmentIdentity.machineId(e.id):'';
    final equipmentChoices=<String,String>{};
    if(directoryScope){
      for(final entry in entries){
        final key=equipmentKey(entry.exercise);
        equipmentChoices.putIfAbsent(key,()=>key.isEmpty?'Sin equipamiento identificado':
          exerciseNames[key]??entry.exercise.name);
      }
    }
    final selectedGym=gymChoices.containsKey(_gymKey)?_gymKey:null;
    final selectedMachine=equipmentChoices.containsKey(_equipmentId)?_equipmentId:null;
    _gymKey=selectedGym;
    _equipmentId=selectedMachine;
    final scopedEntries=<_ProgressEntry>[];
    for(final entry in entries){
      if(selectedMachine!=null&&equipmentKey(entry.exercise)!=selectedMachine)continue;
      if(selectedGym==null){scopedEntries.add(entry);continue;}
      final trend=analyticsCache.trend(analytics.ExerciseAnalyticsRequest(entry.exercise.id,
        gymKey:selectedGym,period:analytics.ProgressPeriod(from:from,to:endExclusive,
          maxChartPoints:settings.performanceMode==PerformanceMode.savings?48:120)));
      if(trend.hasRecordedWork)scopedEntries.add(_ProgressEntry(exercise:entry.exercise,trend:trend));
    }
    final search = normalizeProgressSearch(_search);
    final matching = <_ProgressEntry>[];
    for(final entry in scopedEntries){
      final filtered=_recordKind.scope(entry.trend);
      if(filtered==null||!filtered.hasRecordedWork)continue;
      if(!normalizeProgressSearch(entry.exercise.name).contains(search) ||
          (selectedMuscle!=null&&groupFor(entry.exercise)!=selectedMuscle))continue;
      matching.add(_ProgressEntry(exercise:entry.exercise,trend:filtered));
    }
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
      final focusId=focusedId!;
      final ui=AppUiTokens.of(context);
      final allLifetime=analyticsCache.trend(analytics.ExerciseAnalyticsRequest(
        focusId,period:analytics.ProgressPeriod(to:endExclusive,maxChartPoints:48)));
      final focusGyms=analyticsCache.recordedGymChoices([allLifetime]);
      // Preserve a directory modality filter when opening the detail. An
      // explicit gym choice wins; otherwise prefer its actual latest gym.
      final initialMode=widget.initialModality;
      final modalityGym=initialMode==null?null:
          allLifetime.trendFor(initialMode)?.latestSession?.gymKey;
      final chosenGym=focusGyms.length>1
          ? (focusGyms.containsKey(_focusedGym)?_focusedGym:
              focusGyms.containsKey(modalityGym)?modalityGym:focusGyms.keys.first)
          : null;
      final lifetime=chosenGym==null?allLifetime:analyticsCache.trend(analytics.ExerciseAnalyticsRequest(
        focusId,gymKey:chosenGym,period:analytics.ProgressPeriod(to:endExclusive,maxChartPoints:48)));
      final historicalExercise=exercises.where((e)=>e.id==focusId).firstOrNull;
      final scopedTrend=chosenGym==null?entries.firstOrNull?.trend:analyticsCache.trend(
        analytics.ExerciseAnalyticsRequest(focusId,gymKey:chosenGym,
          period:analytics.ProgressPeriod(from:from,to:endExclusive,
            maxChartPoints:settings.performanceMode==PerformanceMode.savings?48:120)));
      final entry=historicalExercise!=null&&scopedTrend!=null&&scopedTrend.hasRecordedWork
          ? _ProgressEntry(exercise:historicalExercise,trend:scopedTrend):null;
      return ListView(
        key:const ValueKey('focused_exercise_scroll'),
        padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets(top:ui.itemGap,bottom:ui.sectionGap)),
        children:[
          if(related.length>1)...[
            AppFilterField<String>(compact:true,label:'Equipamiento',value:related.any((e)=>e.id==focusId)?focusId:related.first.id,
              options:[for(final e in related)DropdownMenuItem(value:e.id,child:Text(e.name,overflow:TextOverflow.ellipsis))],
              onChanged:(v)=>setState((){_focusedEquipment=v;_focusedGym=null;})),
            const Text('Cada equipamiento conserva su propia evolución.'),
            SizedBox(height:ui.itemGap),
          ],
          if(focusGyms.length>1)...[
            AppFilterField<String>(compact:true,controlKey:const ValueKey('progress_focused_gym'),
              label:'Gimnasio del registro',value:chosenGym!,
              options:[for(final gym in focusGyms.entries)DropdownMenuItem(value:gym.key,child:Text(gym.value,overflow:TextOverflow.ellipsis))],
              onChanged:(v)=>setState(()=>_focusedGym=v)),
            SizedBox(height:ui.itemGap),
          ],
          if(entry==null||!widget.nameInAppBar)...[
            const AppSectionHeader(title:'Evolución y sesiones'),
            SizedBox(height:ui.itemGap),
          ],
          if(EquipmentIdentity.isNonMass(focusId))...[
            const Text('Registro de ajustes o niveles. No se calcula evolución de kg, volumen de carga ni récords de fuerza.'),
            if(historicalExercise!=null&&widget.onOpenHistory!=null)TextButton.icon(onPressed:()=>widget.onOpenHistory!(historicalExercise),icon:const Icon(Icons.history),label:const Text('Ver historial de ajustes')),
          ]else if(entry==null)...[
            _periodField(_period,(v)=>setState(()=>_period=v)),
            const Padding(padding:EdgeInsets.symmetric(vertical:24),child:Text('No hay series efectivas en este período.')),
            if(historicalExercise!=null&&widget.onOpenHistory!=null)TextButton.icon(
              onPressed:()=>widget.onOpenHistory!(historicalExercise),icon:const Icon(Icons.history),label:const Text('Ver historial completo')),
          ]else _ExerciseInsightCard(
            key:ValueKey(chosenGym==null?'focused_equipment_${entry.exercise.id}':'focused_equipment_${entry.exercise.id}_$chosenGym'),entry:entry,unit:profiles.unitFor(entry.exercise.id,settings.weightUnit),lifetime:lifetime,
            permanentlyExpanded:true,nameInAppBar:widget.nameInAppBar,initialMode:widget.initialModality,
            period:_period,onPeriodChanged:(v)=>setState(()=>_period=v),
            onOpenHistory:widget.onOpenHistory,onOpenExercise:widget.onOpenExercise,
            onOpenSession:widget.onOpenSession==null?null:(id)=>widget.onOpenSession!(entry.exercise,id)),
        ]);
    }
    final facets=<(String,VoidCallback)>[
      if(_order!=ExerciseProgressOrder.recent)(_order.label,()=>setState(()=>_order=ExerciseProgressOrder.recent)),
      if(selectedMuscle!=null)(selectedMuscle,()=>setState(()=>_muscle=null)),
      if(_recordKind!=_RecordKind.all)(_recordKind.label,()=>setState(()=>_recordKind=_RecordKind.all)),
      if(selectedGym!=null)(gymChoices[selectedGym]!,()=>setState(()=>_gymKey=null)),
      if(selectedMachine!=null)(equipmentChoices[selectedMachine]!,()=>setState(()=>_equipmentId=null)),
    ];
    final movementCount=entries.map((e)=>EquipmentComparisonPolicy.baseId(e.exercise.id)).toSet().length;
    final matchingMovementCount=matching.map((e)=>EquipmentComparisonPolicy.baseId(e.exercise.id)).toSet().length;
    Widget directoryHeader()=>Padding(
            padding:AppUiTokens.of(context).pageInsets(bottom:AppSpacing.xs),
            child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              AppSectionHeader(title:'Tus ejercicios',subtitle:movementCount==1?'1 ejercicio con historial':'$movementCount ejercicios con historial'),
              SizedBox(height:AppUiTokens.of(context).itemGap),
              Row(children:[
                Expanded(child:AppSearchField(key:const ValueKey('progress_exercises_search'),
                  controller:_compactSearchController,focusNode:_searchFocus,showClear:_canOpenPerformance,
                  hint:'Buscar ejercicio',onChanged:(value)=>setState(()=>_search=value))),
                AppFilterButton(key:const ValueKey('progress_exercises_toggle_filters'),
                  count:facets.length,
                  onPressed:()=>_openCompactFilters(muscles,gymChoices,equipmentChoices)),
              ]),
              KeyboardFieldNavigation(fields:[_searchFocus]),
              if(facets.isEmpty)
                Text('Recientes · Todos los músculos${search.isEmpty?'':' · ${matchingMovementCount} resultados'}',style:AppTypography.bodySmall.copyWith(color:AppColors.of(context).textSecondary))
              else ...[
                AppFilterSummaryBar(labels:facets.map((f)=>f.$1).toList(),onRemove:(i)=>facets[i].$2()),
                Text(matchingMovementCount==1?'1 ejercicio':'$matchingMovementCount ejercicios',style:AppTypography.bodySmall),
              ],
            ]),
          );
    // The primary route scrolls header, filters and results together. The
    // compatibility panel retains its existing expandable-card controls.
    if(widget.useSharedPeriod&&_canOpenPerformance) {
      final ui=AppUiTokens.of(context);
      final grouped=<String,List<_ProgressEntry>>{};
      for(final item in matching){grouped.putIfAbsent(EquipmentComparisonPolicy.baseId(item.exercise.id),()=>[]).add(item);}
      final rows=grouped.entries.toList();
      return ListView.builder(
        key:const ValueKey('progress_exercise_directory'),
        keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
        padding:SecondaryScreenInsets.scrollPadding(context,EdgeInsets.only(bottom:ui.sectionGap)),
        itemCount:rows.isEmpty?2:rows.length+1,
        itemBuilder:(context,index) {
          if(index==0)return directoryHeader();
          if(matching.isEmpty)return Padding(padding:ui.pageInsets(),child:AppEmptyState(
            icon:Icons.search_off,title:'Sin coincidencias',description:'Cambia la búsqueda o los filtros.',
            actionLabel:'Restablecer filtros',onAction:(){_compactSearchController.clear();setState((){_search='';_order=ExerciseProgressOrder.recent;_muscle=null;_recordKind=_RecordKind.all;_gymKey=null;_equipmentId=null;});}));
          final group=rows[index-1];
          Widget summary(_ProgressEntry entry)=>EquipmentIdentity.isNonMass(entry.exercise.id)?ListTile(
            key:ValueKey('progress_exercise_${entry.exercise.id}'),title:Text(entry.exercise.name),subtitle:Text('${entry.trend.sessionCount} sesiones · Ajustes sin unidad de masa'),
            trailing:const Icon(Icons.chevron_right),onTap:()=>_openPerformance(entry.exercise)):ExerciseRecordSummary(
            key:ValueKey('progress_exercise_${entry.exercise.id}'),name:entry.exercise.name,
            muscle:entry.trend.modalities.length>1?'${groupFor(entry.exercise)} · Mixto':entry.trend.hasUnilateralRecords?'${groupFor(entry.exercise)} · Unilateral':groupFor(entry.exercise),
            trend:entry.trend,
            session:entry.trend.latestSession!,unit:profiles.unitFor(entry.exercise.id,settings.weightUnit),
            onTap:()=>_openPerformance(entry.exercise));
          if(group.value.length==1)return Padding(padding:ui.pageInsets(top:0,bottom:ui.itemGap),child:summary(group.value.single));
          final base=ref.read(exerciseListProvider).where((e)=>e.id==group.key).firstOrNull;
          return Padding(padding:ui.pageInsets(top:0,bottom:ui.itemGap),child:PremiumCard(child:ExpansionTile(
            key:PageStorageKey('equipment_group_${group.key}'),tilePadding:EdgeInsets.zero,
            title:Text(base?.name??group.value.first.exercise.name.split(' · ').first),
            subtitle:Text('${group.value.length} registros de equipamiento independientes'),
            children:[for(final entry in group.value)Padding(padding:EdgeInsets.only(bottom:ui.itemGap),child:summary(entry))],
          )));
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
                  ? ListView(padding:AppUiTokens.of(context).pageInsets(),children:[AppEmptyState(icon:Icons.search_off,title:'Sin coincidencias',description:'Cambia la búsqueda o los filtros.',actionLabel:'Restablecer filtros',onAction:(){_compactSearchController.clear();setState((){_search='';_order=ExerciseProgressOrder.recent;_muscle=null;_recordKind=_RecordKind.all;_gymKey=null;_equipmentId=null;});})])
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
                          child: EquipmentIdentity.isNonMass(entry.exercise.id)?ListTile(title:Text(entry.exercise.name),subtitle:const Text('Registro de niveles y ajustes'),
                            onTap:widget.onOpenHistory==null?null:()=>widget.onOpenHistory!(entry.exercise)):_ExerciseInsightCard(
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

class _ExerciseInsightCard extends StatefulWidget {
  const _ExerciseInsightCard({
    super.key,
    required this.entry,
    required this.unit,
    required this.lifetime,
    this.onOpenExercise,
    this.onOpenHistory,
    this.permanentlyExpanded = false,
    this.nameInAppBar=false,
    this.period,this.onPeriodChanged,this.onOpenSession,this.initialMode,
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
  final RecordedSeriesModality? initialMode;

  @override
  State<_ExerciseInsightCard> createState()=>_ExerciseInsightCardState();
}
class _ExerciseInsightCardState extends State<_ExerciseInsightCard>{
  RecordedSeriesModality? _mode;
  final _selectedSessions=<RecordedSeriesModality,String>{};
  @override
  void initState(){super.initState();_mode=widget.initialMode;}
  @override
  Widget build(BuildContext context){
    final modes=widget.lifetime.modalities;
    final recent=widget.lifetime.latestSession?.modalities??widget.entry.trend.latestSession!.modalities;
    final defaultMode=RecordedSeriesModality.values.firstWhere(
      (mode)=>recent.contains(mode),orElse:()=>RecordedSeriesModality.bilateral);
    final selected=modes.contains(_mode)?_mode!:modes.contains(defaultMode)?defaultMode:
      modes.isEmpty?defaultMode:modes.first;
    return _ExerciseInsightBody(entry:widget.entry,unit:widget.unit,lifetime:widget.lifetime,
      onOpenExercise:widget.onOpenExercise,onOpenHistory:widget.onOpenHistory,
      permanentlyExpanded:widget.permanentlyExpanded,nameInAppBar:widget.nameInAppBar,
      period:widget.period,onPeriodChanged:widget.onPeriodChanged,onOpenSession:widget.onOpenSession,
      mode:selected,onModeChanged:(v)=>setState(()=>_mode=v),
      selectedSessionId:_selectedSessions[selected],
      onSelectedSession:(id)=>setState(()=>_selectedSessions[selected]=id));
  }
}
class _ExerciseInsightBody extends StatelessWidget {
  const _ExerciseInsightBody({
    required this.entry,
    required this.unit,
    required this.lifetime,
    this.onOpenExercise,
    this.onOpenHistory,
    this.permanentlyExpanded = false,
    this.nameInAppBar=false,
    this.period,this.onPeriodChanged,this.onOpenSession,
    required this.mode,required this.onModeChanged,
    required this.selectedSessionId,required this.onSelectedSession,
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
  final RecordedSeriesModality mode;
  final ValueChanged<RecordedSeriesModality> onModeChanged;
  final String? selectedSessionId;
  final ValueChanged<String> onSelectedSession;

  @override
  Widget build(BuildContext context) {
    final allTrend=entry.trend;
    final latest=allTrend.latestSession!;
    final modeLifetime=lifetime.trendFor(mode)??const ExerciseProgressTrend(current1RM:0,history1RM:[]);
    final trend=allTrend.trendFor(mode)??const ExerciseProgressTrend(current1RM:0,history1RM:[]);
    final selectedId=trend.sessions.any((s)=>s.sessionId==selectedSessionId)
        ? selectedSessionId : trend.latestSession?.sessionId;
    final comparison=selectedId==null?null:trend.comparisonFor(selectedId);
    final latestComparison=trend.latestSession==null?null:trend.comparisonFor(trend.latestSession!.sessionId);
    final recordedDelta = latestComparison?.comparableWeightDelta;

    final hasSides=mode==RecordedSeriesModality.unilateralBySide;
    // The overview intentionally preserves every mode of the latest actual
    // session; the analysis selector only scopes the detailed metrics below.
    final latestLabel=lifetime.modalities.length>1
        ? 'Última sesión general del período' : 'Última sesión del período';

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
          if(lifetime.modalities.length>1)...[
            AppFilterField<RecordedSeriesModality>(compact:true,controlKey:const ValueKey('progress_exercise_modality'),
              label:'Modalidad de análisis',value:mode,
              options:[for(final value in RecordedSeriesModality.values.where(lifetime.modalities.contains))
                DropdownMenuItem(value:value,child:Text(recordedModalityLabel(value)))],
              onChanged:(value){if(value!=null)onModeChanged(value);}),
            SizedBox(height:AppUiTokens.of(context).itemGap),
          ],
          if(trend.sessions.isEmpty)...[
            if(period!=null&&onPeriodChanged!=null)_periodField(period!,onPeriodChanged!),
            const Text('Sin registros de esta modalidad en el período.'),
          ]else _SelectableExerciseTrend(key:ValueKey('trend_${mode.name}'),trend: trend, unit: unit,
            exerciseName:entry.exercise.name,period:period,onPeriodChanged:onPeriodChanged,onOpenSession:onOpenSession,hasSides:hasSides,
            selectedSessionId:selectedId,onSelectedSession:onSelectedSession),

          SizedBox(height:AppUiTokens.of(context).sectionGap),
          _ExerciseRecords(key:ValueKey('records_${mode.name}'),trend:trend,lifetime:modeLifetime,unit:unit),
          SizedBox(height:AppUiTokens.of(context).sectionGap),
          PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text('Comparación entre sesiones',style:AppTypography.headlineSmall),
            if(comparison==null)const Text('Sin sesión anterior comparable.')
            else ...[
              Text('${AppDateText.short(comparison.latest.date)} frente al ${AppDateText.short(comparison.previous.date)}',style:AppTypography.bodySmall),
              SizedBox(height:AppUiTokens.of(context).itemGap),
              if(hasSides)...[
                for(final side in WorkoutSide.values)...[
                  Text(side.label,style:AppTypography.labelMedium),
                  _Delta(label:'Carga',value:_weightDelta(_sideDelta(comparison,side,(s)=>s.weight),unit)),
                  _Delta(label:'Reps con esa carga',value:_signed(_sideDelta(comparison,side,(s)=>s.reps.toDouble()),0)),
                  _Delta(label:'RIR medio',value:_signed(_sideDelta(comparison,side,(s)=>s.averageRir),1)),
                  _Delta(label:'Volumen registrado',value:_volumeDelta(_sideDelta(comparison,side,(s)=>s.volume),unit)),
                ],
              ]else ...[
              _Delta(label:'Carga',value:_weightDelta(comparison.comparableWeightDelta,unit)),
              _Delta(label:'Reps con carga máxima',value:_signed(comparison.comparableRepsDelta?.toDouble(),0)),
              _Delta(label:'RIR medio',value:_signed(comparison.rirDelta,1)),
              _Delta(label:'e1RM estimado',value:_weightDelta(comparison.comparableEstimated1RmDelta,unit)),
              _Delta(label:'Volumen',value:_volumeDelta(comparison.comparableVolumeDelta,unit)),
              ],
              Text('Las variaciones describen los registros, no una recomendación de carga.',style:AppTypography.bodySmall),
            ],
          ])),
          if (!hasSides&&trend.hasPlateauSignal) ...[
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
                    Text(latest.hasMixedModalities?'$latestLabel · Mixta':latest.modalities.contains(RecordedSeriesModality.unilateralBySide)?'$latestLabel · Por lado':latest.wasUnilateral?'$latestLabel · Registro compartido':'$latestLabel · Carga registrada',style:AppTypography.bodySmall),
                    if(latest.hasMixedModalities||latest.partialWorkingSets>0)ExerciseModalityPairs(trend:allTrend,session:latest,unit:unit)
                    else if(latest.usesLimitingSide)ExerciseSidePairs(session:latest,unit:unit)
                    else Text(recordedExercisePair(latest,unit),style:AppTypography.headlineMedium.copyWith(color:recordedValueColor(context,latest.hasRecordedPair))),
                    Text('${AppDateText.short(latest.date)} · ${latest.routineName.isEmpty?'Entrenamiento libre':latest.routineName}',style:AppTypography.bodySmall),
                    if(!hasSides&&allTrend.modalities.length==1&&trend.latestSession?.sessionId==latest.sessionId)Text(latestComparison==null?'Sin comparación':'Carga vs. anterior: ${_weightDelta(latestComparison.comparableWeightDelta,unit)}',style:AppTypography.bodySmall),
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
            if(latest.hasMixedModalities||latest.usesLimitingSide||latest.partialWorkingSets>0)
              ExerciseModalityPairs(trend:allTrend,session:latest,unit:unit)
            else Text(
              'Última sesión: ${recordedExercisePair(latest,unit)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              recordedDelta == null||trend.latestSession?.sessionId!=latest.sessionId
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

  static double? _sideDelta(ExerciseSessionComparison comparison,WorkoutSide side,double? Function(RecordedSidePerformance) value){
    if(!comparison.hasComparableContext)return null;
    final a=comparison.latest.recordedForSide(side),b=comparison.previous.recordedForSide(side);
    if(a==null||b==null)return null;
    final x=value(a),y=value(b);
    return x==null||y==null?null:x-y;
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
  const _ExerciseRecords({super.key,required this.trend,required this.lifetime,required this.unit});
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
      if(widget.lifetime.modalities.contains(RecordedSeriesModality.unilateralBySide))...[
        for(final side in WorkoutSide.values)...[
          _SideRecordBlock(source:source,side:side,unit:widget.unit),
        ],
      ]else ...[
      Text(best?.usesLimitingSide==true?'Mayor referencia por lado':'Mayor carga registrada',style:AppTypography.bodySmall),
      Text(best==null?'Sin datos':recordedExercisePair(best,widget.unit),key:const ValueKey('progress_best_recorded_pair'),
        style:AppTypography.headlineMedium.copyWith(color:recordedValueColor(context,best?.hasRecordedPair??false))),
      if(best!=null)Text(AppDateText.full(best.date),style:AppTypography.bodySmall),
      SizedBox(height:ui.itemGap),
      _MetricGrid(children:[
        _Metric(label:'Reps máximas',value:source.maxRecordedReps>0?'${source.maxRecordedReps} reps':'Sin datos'),
        _Metric(label:'Volumen máx. por serie',value:source.hasRecordedSetVolume?FitnessFormatter.formatRecordedVolume(source.bestSetVolume,widget.unit):'Sin datos'),
        _Metric(label:'Sesiones',value:'${source.sessionCount}'),
      ]),
      if(estimate>0)...[
        SizedBox(height:ui.itemGap),
        Divider(color:AppColors.of(context).decorativeCardBorder),
        Text(_historical?'Mejor e1RM histórico':'e1RM estimado del período',style:AppTypography.bodySmall),
        Text(FitnessFormatter.formatWeight(estimate,widget.unit).replaceAll('.',','),style:AppTypography.bodyMedium),
        Text(estimateAt==null?'Estimación matemática':'Estimación · ${AppDateText.full(estimateAt)}',style:AppTypography.bodySmall),
      ],
      ],
    ]));
  }
}

class _SideRecordBlock extends StatelessWidget {
  const _SideRecordBlock({required this.source,required this.side,required this.unit});
  final ExerciseProgressTrend source;
  final WorkoutSide side;
  final WeightUnit unit;
  @override
  Widget build(BuildContext context){
    final best=source.bestRecordedSideSession(side);
    final maxima=source.recordedSideMaxima(side);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(side.label,style:AppTypography.labelMedium),
      const Text('Mayor carga registrada'),
      Text(recordedSidePair(best?.recordedForSide(side),unit),style:AppTypography.headlineMedium.copyWith(color:recordedValueColor(context,best?.recordedForSide(side)!=null))),
      if(best!=null)...[
        Text(AppDateText.full(best.date),style:AppTypography.bodySmall),
        _Delta(label:'Reps máximas',value:maxima.reps?.toString()??'Sin datos'),
        _Delta(label:'Volumen máx. por serie',value:maxima.setVolume==null?'Sin datos':FitnessFormatter.formatRecordedVolume(maxima.setVolume!,unit)),
        _Delta(label:'Sesiones con datos',value:'${maxima.sessions}'),
        _Delta(label:'e1RM estimado',value:maxima.estimate==null?'Sin estimación':FitnessFormatter.formatWeight(maxima.estimate!,unit).replaceAll('.',',')),
      ],
      Divider(color:AppColors.of(context).decorativeCardBorder),
    ]);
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
    super.key,required this.trend,
    required this.unit,required this.exerciseName,this.period,this.onPeriodChanged,this.onOpenSession,required this.hasSides,
    required this.selectedSessionId,required this.onSelectedSession,
  });
  final ExerciseProgressTrend trend;
  final WeightUnit unit;
  final String exerciseName;
  final bool hasSides;
  final String? selectedSessionId;
  final ValueChanged<String> onSelectedSession;
  final ProgressPeriod? period;
  final ValueChanged<ProgressPeriod>? onPeriodChanged;
  final ValueChanged<String>? onOpenSession;

  @override
  State<_SelectableExerciseTrend> createState() =>
      _SelectableExerciseTrendState();
}

class _SelectableExerciseTrendState extends State<_SelectableExerciseTrend> {
  ExerciseTrendMetric selected = ExerciseTrendMetric.weight;
  String? _requestedSideMode;
  String get _sideMode=>_requestedSideMode??'both';
  double? _sideValue(ExerciseSessionPerformance session,WorkoutSide side){
    final value=session.recordedForSide(side);
    if(value==null)return null;
    return switch(selected){
      ExerciseTrendMetric.weight=>value.weight,
      ExerciseTrendMetric.repetitions=>value.reps.toDouble(),
      ExerciseTrendMetric.rir=>value.averageRir,
      ExerciseTrendMetric.volume=>value.volume,
      ExerciseTrendMetric.estimatedOneRm=>value.estimated1RM,
    };
  }
  bool _pickerOpen=false;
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
        subtitleOf:(s)=>s.usesLimitingSide?'I: ${recordedSidePair(s.leftRecorded,widget.unit)} · D: ${recordedSidePair(s.rightRecorded,widget.unit)}':'${s.completedWorkingSets} series · ${recordedExercisePair(s,widget.unit)}',
        searchOf:_routine));
      if(mounted&&id!=null&&widget.trend.sessions.any((s)=>s.sessionId==id))widget.onSelectedSession(id);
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
      (s) => s.sessionId == widget.selectedSessionId,
    ) ? widget.selectedSessionId! : sessions.last.sessionId;
    final detail = sessions.firstWhere((s) => s.sessionId == selectedId);
    // Missing RIR is NOT zero; never fabricate a chart point.
    final sideChart=widget.hasSides;
    final allPlotted = sessions.where((s) => !widget.hasSides&&_value(s)?.isFinite == true).toList();
    final sampled = ExerciseProgressCalculator.chartSampleIndices(allPlotted.map((s)=>_value(s)!).toList(),widget.trend.chartPointLimit,selected:allPlotted.indexWhere((s)=>s.sessionId==selectedId));
    final plotted=sampled.map((i)=>allPlotted[i]).toList();
    final breakBefore=<int>{
      for(var i=1;i<plotted.length;i++)
        if(!widget.trend.canConnectObservations(plotted[i-1].sessionId,plotted[i].sessionId,
          hasObservation:(s)=>_value(s)?.isFinite==true))i,
    };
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
        AppSectionHeader(title:'Evolución',trailing:widget.period!=null&&widget.onPeriodChanged!=null?
          SizedBox(width:148,child:_periodField(widget.period!,widget.onPeriodChanged!)):null),
        SizedBox(height:AppUiTokens.of(context).itemGap),
        AppFilterField<ExerciseTrendMetric>(compact:true,controlKey:const ValueKey('progress_exercise_trend_selector'),
          label:'Métrica del gráfico',value:selected,
          options:[for(final metric in ExerciseTrendMetric.values)DropdownMenuItem(value:metric,
            child:Text(metric==ExerciseTrendMetric.weight?'Carga registrada':metric==ExerciseTrendMetric.estimatedOneRm?'e1RM estimado':metric.label))],
          onChanged:(next){if(next!=null)setState((){selected=next;_zoomed=false;});}),
        if(widget.hasSides)...[
          SizedBox(height:AppUiTokens.of(context).itemGap),
          AppFilterField<String>(compact:true,controlKey:const ValueKey('progress_side_mode'),label:'Registros visibles',value:_sideMode,
            options:const [DropdownMenuItem(value:'both',child:Text('Ambos lados')),DropdownMenuItem(value:'left',child:Text('Izquierda')),DropdownMenuItem(value:'right',child:Text('Derecha'))],
            onChanged:(v){if(v!=null)setState((){_requestedSideMode=v;_zoomed=false;});}),
        ],
        if(selected==ExerciseTrendMetric.estimatedOneRm||selected==ExerciseTrendMetric.rir||selected==ExerciseTrendMetric.volume)
          Padding(padding:EdgeInsets.only(top:AppUiTokens.of(context).itemGap/2),
            child:Text(switch(selected){
              ExerciseTrendMetric.estimatedOneRm=>'Estimación matemática, no una carga levantada ni una recomendación.',
              ExerciseTrendMetric.rir=>'RIR: repeticiones en reserva registradas.',
              ExerciseTrendMetric.volume=>'Volumen: carga registrada × repeticiones; no equivale a una carga levantada.',
              _=>'',
            },style:AppTypography.bodySmall)),
        const SizedBox(height: 12),
        if(sideChart)_buildSideChart(context,sessions,selectedId,weighted,axisUnit)
        else if (plotted.isEmpty)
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
                  widget.onSelectedSession(plotted[index].sessionId);
                },
                child:Semantics(
                  label:'Gráfico de ${selected.label} por sesión, $axisUnit. Selecciona un punto o la sesión inferior.',
                  child:SizedBox(width:chartWidth,height:180,
                    child:CustomPaint(
                      key:const ValueKey('progress_exercise_trend_plot'),
                      painter:ProgressTimelinePainter(
                        geometry:geometry,selectedPointIndex:highlight,breakBefore:breakBefore,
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
          if(breakBefore.isNotEmpty)const Text('Los huecos separan registros ausentes o contextos distintos.'),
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
        if(widget.hasSides)...[
          _SideSessionDetails(session:detail,unit:widget.unit),
          if(detail.partialWorkingSets>0)Text('${detail.partialWorkingSets} ${detail.partialWorkingSets==1?'serie parcial':'series parciales'}; no se contabilizan como completas.'),
        ]else ...[
        if(detail.modalities.contains(RecordedSeriesModality.unilateralShared))const Text('Registro compartido · Sin desglose por lado'),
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
        ],
        if(widget.onOpenSession!=null)TextButton.icon(onPressed:()=>widget.onOpenSession!(selectedId),
          icon:const Icon(Icons.history),label:const Text('Ver series registradas')),
        const SizedBox(height: 8),
        Text(
          'Resumen de la sesión · ${detail.completedWorkingSets} '
          '${detail.completedWorkingSets == 1 ? 'serie efectiva' : 'series efectivas'}. '
          '${detail.usesLimitingSide?'Cada lado muestra únicamente registros explícitos. El volumen por lado es independiente del volumen normalizado general. ':'Carga y reps proceden de la misma serie. '}RIR y e1RM pueden resumir otras series.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        ])),
      ],
    );
  }

  Widget _buildSideChart(BuildContext context,List<ExerciseSessionPerformance> sessions,String selectedId,bool weighted,String axisUnit){
    final points=<({DateTime date,double value})>[];
    final ids=<String>[];
    final left=<int?>[],right=<int?>[];
    // Sample both sides on the same session timeline. Preserve missing
    // observations as breaks even when intervening sessions were sampled out.
    final indices=ExerciseProgressCalculator.chartSampleIndices(sessions.map((s){
      final a=_sideValue(s,WorkoutSide.left),b=_sideValue(s,WorkoutSide.right);
      return (a??0)>(b??0)?a!:b??0;
    }).toList(),widget.trend.chartPointLimit,selected:sessions.indexWhere((s)=>s.sessionId==selectedId));
    int? previous;
    for(final i in indices){
      if(previous!=null){
        for(final (side,series) in [(WorkoutSide.left,left),(WorkoutSide.right,right)]){
          if(!widget.trend.canConnectObservations(sessions[previous].sessionId,sessions[i].sessionId,
            hasObservation:(s)=>_sideValue(s,side)?.isFinite==true))series.add(null);
        }
      }
      final s=sessions[i];
      for(final (side,series) in [(WorkoutSide.left,left),(WorkoutSide.right,right)]){
        final value=_sideValue(s,side);
        if(value==null||!value.isFinite){series.add(null);continue;}
        series.add(points.length);ids.add(s.sessionId);
        points.add((date:s.date,value:weighted?WeightConverter.displayWeight(value,widget.unit):value));
      }
      previous=i;
    }
    final visibleLeft=_sideMode=='right'?<int?>[]:left;
    final visibleRight=_sideMode=='left'?<int?>[]:right;
    final visible=[...visibleLeft.whereType<int>(),...visibleRight.whereType<int>()];
    if(visible.isEmpty)return Text('Sin datos de ${selected.label} registrados por lado');
    final colors=AppColors.of(context);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(spacing:AppSpacing.md,children:[
        if(_sideMode!='right')Text('○ Izquierda',style:AppTypography.bodySmall.copyWith(color:colors.primary)),
        if(_sideMode!='left')Text('■ Derecha',style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
      ]),
      Row(children:[
        Expanded(child:Text('Toca un punto para ver la sesión · $axisUnit',style:AppTypography.bodySmall)),
        if(indices.length>1)IconButton(key:const ValueKey('progress_side_chart_zoom'),
          tooltip:_zoomed?'Ver gráfico completo':'Ampliar gráfico',onPressed:()=>setState(()=>_zoomed=!_zoomed),icon:Icon(_zoomed?Icons.zoom_out:Icons.zoom_in)),
      ]),
      LayoutBuilder(builder:(context,limits){
        final width=ProgressTimelineGeometry.chartWidth(limits.maxWidth,indices.length,zoomed:_zoomed);
        final geometry=ProgressTimelineGeometry(points,leftInset:ProgressTimelineGeometry.leftInsetFor(context),
          rangeStart:sessions.first.date,rangeEnd:sessions.last.date);
        final selectedPoint=visible.where((i)=>ids[i]==selectedId).firstOrNull??-1;
        final plot=SizedBox(width:width,child:Column(children:[
          GestureDetector(behavior:HitTestBehavior.opaque,onTapUp:(event){
            var best=visible.first;
            var distance=double.infinity;
            for(final i in visible){
              final p=geometry.at(i,Size(width,180));
              final d=(p.dx-event.localPosition.dx).abs()*4+(p.dy-event.localPosition.dy).abs()*.01;
              if(d<distance){best=i;distance=d;}
            }
            widget.onSelectedSession(ids[best]);
          },child:Semantics(label:'Gráfico por lado, $axisUnit. Los huecos son datos ausentes.',child:SizedBox(height:180,width:width,
            child:CustomPaint(key:const ValueKey('progress_side_chart_plot'),painter:SideProgressTimelinePainter(
              geometry:geometry,left:visibleLeft,right:visibleRight,selectedPointIndex:selectedPoint,
              lineColor:colors.primary,otherColor:colors.textSecondary,gridColor:ProgressChartStyle.gridColor(context),
              surface:colors.surface,axisStyle:ProgressChartStyle.axisText(context),scaler:MediaQuery.textScalerOf(context)))))),
          Row(children:[Expanded(child:Text(_date(sessions.first.date),style:AppTypography.labelSmall)),
            if(sessions.length>1)Expanded(child:Text(_date(sessions.last.date),textAlign:TextAlign.end,style:AppTypography.labelSmall))]),
        ]));
        return _zoomed?SingleChildScrollView(key:const ValueKey('progress_side_chart_scroll'),controller:_chartScroll,scrollDirection:Axis.horizontal,child:plot):plot;
      }),
      if(visible.map((i)=>ids[i]).toSet().length==1)const Text('Una única sesión con datos; todavía no hay una tendencia.'),
      if(visibleLeft.contains(null)||visibleRight.contains(null))const Text('Los huecos indican datos ausentes o contextos distintos.'),
    ]);
  }
}

class _SideSessionDetails extends StatelessWidget {
  const _SideSessionDetails({required this.session,required this.unit});
  final ExerciseSessionPerformance session;
  final WeightUnit unit;
  @override
  Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    for(final side in WorkoutSide.values)...[
      Text(side.label,style:AppTypography.labelMedium.copyWith(color:AppColors.of(context).textSecondary)),
      if(session.recordedForSide(side) case final RecordedSidePerformance value)...[
        Text(recordedSidePair(value,unit),style:AppTypography.headlineSmall.copyWith(color:recordedValueColor(context,true))),
        _Delta(label:'RIR medio',value:value.averageRir?.toStringAsFixed(1).replaceAll('.',',')??'Sin registrar'),
        _Delta(label:'Volumen registrado',value:FitnessFormatter.formatRecordedVolume(value.volume,unit)),
        _Delta(label:'Series con datos',value:'${value.series}'),
        _Delta(label:'e1RM estimado',value:value.estimated1RM==null?'Sin estimación':FitnessFormatter.formatWeight(value.estimated1RM!,unit)),
      ]else Text('Sin datos registrados',style:AppTypography.bodySmall.copyWith(color:recordedValueColor(context,false))),
      Divider(color:AppColors.of(context).decorativeCardBorder),
    ],
  ]);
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


