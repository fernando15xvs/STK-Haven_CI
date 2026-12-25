import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/theme/components/app_search_field.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:flutter/material.dart';
import 'package:core/core/constants/muscle_taxonomy_v1.dart';
import 'package:core/core/constants/curated_exercise_catalog.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/features/exercises/application/exercise_demonstration_library.dart';
import 'package:gym_tracker/features/exercises/presentation/widgets/exercise_png_pilot_library.dart';
import 'package:gym_tracker/features/exercises/presentation/widgets/exercise_demonstration_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:core/features/exercises/application/exercise_library_filter.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/exercises/application/providers/exercise_favorites_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/workout/application/exercise_performance_memory.dart';
import 'package:core/features/workout/application/workout_history_index.dart';
import 'package:gym_tracker/features/exercises/presentation/pages/custom_exercise_editor_page.dart';
import 'package:gym_tracker/features/exercises/presentation/pages/exercise_detail_page.dart';
import 'package:gym_tracker/features/exercises/presentation/widgets/advanced_exercise_filter_sheet.dart';

class ExerciseLibraryPage extends ConsumerStatefulWidget {
  final bool isSelectionMode;
  final bool allowMultiple;
  final bool baseMovementOnly;

  const ExerciseLibraryPage({
    super.key, this.isSelectionMode = false, this.allowMultiple = false,
    this.baseMovementOnly = false,
  }) : assert(!allowMultiple || isSelectionMode);

  @override
  ConsumerState<ExerciseLibraryPage> createState() =>
      _ExerciseLibraryPageState();
}

class _ExerciseLibraryPageState extends ConsumerState<ExerciseLibraryPage> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  bool _favoritesOnly = false;
  bool _selectedOnly = false;
  AdvancedExerciseFilterSelection _advanced = const AdvancedExerciseFilterSelection();
  ExerciseLibrarySort _sort = ExerciseLibrarySort.relevance;
  final _selected = <String, Exercise>{};
  bool _selectionSheetOpen=false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _chooseAdvancedFilters(List<String> equipmentOptions) async {
    if(_selectionSheetOpen)return;
    _selectionSheetOpen=true;
    try{
      final result=await BottomActionSheet.open<AdvancedExerciseFilterSelection>(
        context:context,builder:(_)=>AdvancedExerciseFilterSheet(
          initialSelection:_advanced.normalized(equipmentOptions),equipmentOptions:equipmentOptions));
      if(!mounted||result==null)return;
      final liveOptions=ExerciseLibraryFilter.equipmentOptions(ref.read(exerciseListProvider));
      setState((){_selectedOnly=false;_advanced=result.normalized(liveOptions);});
    }finally{_selectionSheetOpen=false;}
  }

  void _select(Exercise exercise) {
    if(widget.baseMovementOnly&&EquipmentIdentity.isVariant(exercise.id))return;
    if(widget.isSelectionMode&&ref.read(gymProfilesProvider).isArchived(exercise.id))return;
    if (widget.allowMultiple) {
      setState(() => _selected[exercise.id] = exercise);
    } else {
      Navigator.of(context).pop(exercise);
    }
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _favoritesOnly = false;
      _selectedOnly = false;
      _advanced = const AdvancedExerciseFilterSelection();
      _sort = ExerciseLibrarySort.relevance;
    });
  }

  Future<void> _previewAndSelect(Exercise exercise) async {
    if(_selectionSheetOpen)return;
    _selectionSheetOpen=true;
    try{
    final history = ref.read(workoutHistoryIndexProvider);
    final settings = ref.read(settingsProvider);
    final memory = ExercisePerformanceMemory.latestForExerciseInIndex(history, exercise.id);
    final lastSet = memory?.latestRepresentativeSet;
    final confirmed = await BottomActionSheet.open<bool>(
      context: context,
      builder: (sheetContext) {
        final ui = AppUiTokens.of(sheetContext);
        final colors = AppColors.of(sheetContext);
        final cancel = OutlinedButton(
          key: const Key('exercise_preview_cancel'),
          onPressed: () => Navigator.pop(sheetContext, false),
          child: const Text('Volver'),
        );
        final add = FilledButton(
          key: const Key('exercise_preview_add'),
          onPressed: () => Navigator.pop(sheetContext, true),
          child: const Text('Añadir'),
        );
        final stacked = MediaQuery.textScalerOf(sheetContext).scale(14) > 19;
        return AppSheetFrame(
          title: exercise.name,
          onClose: () => Navigator.pop(sheetContext, false),
          scrollKey: const Key('exercise_selection_preview'),
          maxHeightFraction: 0.88,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (memory != null && lastSet != null) ...[
                Text('Último rendimiento', style: AppTypography.labelMedium),
                Text(FitnessFormatter.formatRecordedSet(lastSet, settings.weightUnit),
                  key: const Key('exercise_preview_recorded_set'),
                  style: AppTypography.bodyMedium.copyWith(color: colors.primary)),
                Text('${memory.routineName.trim().isEmpty ? 'Entrenamiento libre' : memory.routineName} · ${memory.performedAt.day}/${memory.performedAt.month}/${memory.performedAt.year}',
                  style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
                SizedBox(height: ui.itemGap),
              ],
              ExerciseDemonstrationCard(
                exercise: exercise, compact: true,
                reduceMotion: settings.reduceMotion,
              ),
            ],
          ),
          footer: stacked
              ? Column(mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [add, SizedBox(height: ui.itemGap / 2), cancel])
              : Row(children: [Expanded(child: cancel),
                  SizedBox(width: ui.itemGap), Expanded(child: add)]),
        );
      },
    );
    if (!mounted || confirmed != true) return;
    _select(exercise);
    }finally{_selectionSheetOpen=false;}
  }

  Future<void> _openCustomEditor([Exercise? exercise]) async {
    MobileKeyboard.dismiss();
    final result = await Navigator.of(context).push<Exercise>(
      MaterialPageRoute(builder: (_) => CustomExerciseEditorPage(exercise: exercise)),
    );
    if (!mounted || result == null) return;
    if (widget.isSelectionMode) _select(result);
  }

  Future<void> _editFromDetail(Exercise exercise) async {
    final result = await Navigator.of(context).push<Exercise>(
      MaterialPageRoute(builder: (_) => CustomExerciseEditorPage(exercise: exercise)),
    );
    if (mounted && result != null) Navigator.of(context).pop();
  }

  String _facetLabel(ExerciseLibraryFacet facet) => switch (facet) {
    ExerciseLibraryFacet.muscle => _advanced.muscle,
    ExerciseLibraryFacet.equipment => _advanced.equipment,
    ExerciseLibraryFacet.laterality => switch (_advanced.laterality) {
      ExerciseLateralityFilter.unilateral => 'Unilateral',
      ExerciseLateralityFilter.bilateral => 'Bilateral',
      ExerciseLateralityFilter.unspecified => 'No especificada',
      ExerciseLateralityFilter.all => 'Ejecución',
    },
    ExerciseLibraryFacet.anatomy =>
      MuscleTaxonomyV1.byId[_advanced.anatomyId]?.labelEs ?? 'Anatomía',
    ExerciseLibraryFacet.movement => _advanced.movementCategory!.labelEs,
    ExerciseLibraryFacet.mechanics => _advanced.mechanics!.labelEs,
    ExerciseLibraryFacet.difficulty => _advanced.difficulty,
    ExerciseLibraryFacet.bodyweight => 'Peso corporal',
    ExerciseLibraryFacet.custom => 'Personalizados',
    ExerciseLibraryFacet.secondary => 'Músculos secundarios',
  };

  String _sortLabel(ExerciseLibrarySort sort) => switch (sort) {
    ExerciseLibrarySort.relevance => 'Relevancia',
    ExerciseLibrarySort.alphabetical => 'Alfabético',
    ExerciseLibrarySort.recent => 'Usados recientemente',
    ExerciseLibrarySort.mostUsed => 'Más utilizados',
  };

  Widget _thumbnail(Exercise exercise) {
    final colors = AppColors.of(context);
    final media = ExerciseDemonstrationLibrary.mediaFor(exercise);
    final pilot = PngPilotLibrary.forId(exercise.id);
    final asset = pilot != null
        ? pilot.imageAt(0)
        : media?.format == ExerciseMediaFormat.poster ? media!.assetPath : null;
    final fallback = Icon(Icons.fitness_center, size: 22, color: colors.textSecondary);
    return Container(
      width: 44, height: 44,
      decoration: BoxDecoration(
        color: colors.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: asset == null ? fallback : Image.asset(
        asset, fit: BoxFit.contain, cacheWidth: 96,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ui = AppUiTokens.of(context);
    final profiles=ref.watch(gymProfilesProvider);
    final allExercises = ref.watch(exerciseListProvider).where((e)=>
      (!widget.baseMovementOnly||!EquipmentIdentity.isVariant(e.id))&&
      (!widget.isSelectionMode||!profiles.isArchived(e.id))).toList(growable:false);
    final favoriteIds = ref.watch(exerciseFavoriteIdsProvider);
    final historyIndex = ref.watch(workoutHistoryIndexProvider);
    final equipmentOptions = ExerciseLibraryFilter.equipmentOptions(allExercises);
    final selection = _advanced.normalized(equipmentOptions);
    _advanced=selection;
    final matching = ExerciseLibraryFilter.apply(
      exercises: allExercises,
      query: _searchQuery,
      muscle: selection.muscle,
      anatomyId: selection.anatomyId,
      equipment: selection.equipment,
      laterality: selection.laterality,
      movementCategory: selection.movementCategory,
      mechanics: selection.mechanics,
      difficulty: selection.difficulty,
      bodyweightOnly: selection.bodyweightOnly,
      customOnly: selection.customOnly,
      includeSecondary: selection.includeSecondary,
      favoriteIds: favoriteIds,
      favoritesOnly: _favoritesOnly,
      sort: _sort,
      historyIndex: historyIndex,
    );
    final byId = {for (final exercise in allExercises) exercise.id:exercise};
    final liveSelected = [for (final id in _selected.keys) if (byId.containsKey(id)) byId[id]!];
    final filtered = _selectedOnly ? liveSelected : matching;
    final facets = selection.activeFacets;
    final summaryFacets=facets.where((f)=>f!=ExerciseLibraryFacet.muscle).toList();
    final typing = MobileKeyboard.isVisible(context);

    Widget chip(String label,bool selected,VoidCallback onTap,{IconData? icon}) =>
      Padding(padding:EdgeInsets.only(right:AppUiTokens.of(context).itemGap/2),
        child:AppFilterChoice(label:Text(label),selected:selected,accentSelection:true,
          avatar:icon==null?null:Icon(icon,size:17),onSelected:(_)=>onTap()));

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isSelectionMode ? 'Seleccionar ejercicio' : 'Biblioteca',
          style: AppTypography.headlineMedium, maxLines: 1,
          overflow: TextOverflow.ellipsis),
        elevation: 0, backgroundColor: colors.background,
        actions: [
          IconButton(
            tooltip: 'Crear ejercicio personalizado',
            onPressed: _openCustomEditor,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: ui.pageInsets(top: ui.itemGap / 2, bottom: ui.itemGap / 2),
              child: Row(
                children: [
                  Expanded(child: AppSearchField(
                    key: const Key('library_search'),
                    controller: _searchController,
                    hint: 'Buscar ejercicio...',
                    onChanged: (value) => setState(() { _selectedOnly=false; _searchQuery = value; }),
                  )),
                  SizedBox(width: ui.itemGap / 2),
                  AppFilterButton(key:const Key('open_advanced_exercise_filters'),count:_selectedOnly?0:facets.length,
                    onPressed:(){FocusScope.of(context).unfocus();_chooseAdvancedFilters(equipmentOptions);}),
                ],
              ),
            ),
            if (!typing)
              SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: AppUiTokens.of(context).pageHorizontalPadding),
              child: Row(children: [
                if(widget.allowMultiple) chip('Seleccionados (${liveSelected.length})', _selectedOnly,
                    ()=>setState(()=>_selectedOnly=!_selectedOnly), icon:Icons.check_circle_outline),
                chip('Favoritos', _favoritesOnly && !_selectedOnly,
                    () => setState(() { _selectedOnly=false; _favoritesOnly = !_favoritesOnly; }),
                    icon: _favoritesOnly ? Icons.star : Icons.star_border),
                for (final muscle in ExerciseLibraryFilter.broadMuscles)
                  chip(muscle, !_selectedOnly && selection.anatomyId == null && selection.muscle == muscle,
                    () => setState(() { _selectedOnly=false; _advanced = selection.withMuscle(muscle); })),
              ]),
            ),
            if (!typing && !_selectedOnly && summaryFacets.isNotEmpty)
              AppFilterSummaryBar(labels:summaryFacets.map(_facetLabel).toList(),
                keys:summaryFacets.map((f)=>ValueKey('library_active_${f.name}')).toList(),
                onRemove:(i)=>setState(()=>_advanced=selection.without(summaryFacets[i]))),
            if (!typing)
              Padding(
              padding: EdgeInsets.symmetric(horizontal: AppUiTokens.of(context).pageHorizontalPadding),
              child: Row(children: [
                Expanded(child: Text(
                  filtered.length == 1 ? '1 ejercicio' : '${filtered.length} ejercicios',
                  style: AppTypography.labelMedium.copyWith(color: colors.textSecondary),
                )),
                if (!_selectedOnly) AppContextMenu<ExerciseLibrarySort>(
                  key: const Key('library_sort'),
                  tooltip: 'Ordenar: ${_sortLabel(_sort)}',
                  initialValue: _sort,
                  icon: Icon(Icons.sort, color: colors.primary),
                  onSelected: (sort) => setState(() => _sort = sort),
                  itemBuilder: (_) => [
                    for (final sort in ExerciseLibrarySort.values)
                      PopupMenuItem(value: sort, child: Text(_sortLabel(sort))),
                  ],
                ),
              ]),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.search_off, size: 36, color: colors.textSecondary),
                          const SizedBox(height: 8),
                          Text(_selectedOnly ? 'No hay ejercicios seleccionados' : _favoritesOnly
                              ? 'No hay favoritos con estos filtros'
                              : 'No se encontraron ejercicios',
                              textAlign: TextAlign.center),
                          const SizedBox(height: 8),
                          TextButton(onPressed: _resetFilters,
                              child: const Text('Limpiar búsqueda y filtros')),
                        ]),
                      ),
                    )
                  : ListView.separated(
                      key: const Key('library_results'),
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: SecondaryScreenInsets.scrollPadding(context,
                          ui.pageInsets(top: 0, bottom: ui.sectionGap)),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => Divider(
                          height: 1, color: colors.surfaceBorder),
                      itemBuilder: (context, index) {
                        final exercise = filtered[index];
                        final isFavorite = favoriteIds.contains(exercise.id);
                        final isCustom = CustomExerciseService.isCustom(exercise);
                        final chosen = _selected.containsKey(exercise.id);
                        final muscle = exercise.muscleGroup.trim();
                        final equipment = exercise.equipment.trim();
                        return Material(
                          color: colors.background,
                          child: InkWell(
                            key: ValueKey('library_exercise_${exercise.id}'),
                            onTap: () {
                              MobileKeyboard.dismiss();
                              if (widget.isSelectionMode) {
                                if (chosen) {
                                  setState(() => _selected.remove(exercise.id));
                                } else {
                                  if(widget.baseMovementOnly){_select(exercise);}else{_previewAndSelect(exercise);}
                                }
                              } else {
                                Navigator.push(context, MaterialPageRoute<void>(
                                  builder: (_) => ExerciseDetailPage(
                                    exercise: exercise,
                                    onEdit: isCustom ? () => _editFromDetail(exercise) : null,
                                  ),
                                ));
                              }
                            },
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: ui.itemGap),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                                _thumbnail(exercise),
                                SizedBox(width: ui.itemGap),
                                Expanded(child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(exercise.name, style: AppTypography.bodyLarge.copyWith(
                                      fontWeight: FontWeight.w600, color: colors.textPrimary)),
                                    const SizedBox(height: 3),
                                    Text('${muscle.isEmpty ? 'Músculo no especificado' : muscle} · ${equipment.isEmpty ? 'Equipo no especificado' : equipment}',
                                      style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
                                    if (isCustom)
                                      Text('Personalizado', style: AppTypography.labelSmall.copyWith(
                                          color: colors.textSecondary)),
                                  ],
                                )),
                                IconButton(
                                  tooltip: isFavorite ? 'Quitar de favoritos' : 'Añadir a favoritos',
                                  onPressed: () => ref.read(exerciseFavoriteIdsProvider.notifier)
                                      .toggleFavorite(exercise.id),
                                  icon: Icon(isFavorite ? Icons.star : Icons.star_border,
                                      color: isFavorite ? colors.gold : colors.textSecondary),
                                ),
                                Icon(widget.isSelectionMode
                                    ? chosen ? Icons.check_circle : Icons.add_circle_outline
                                    : Icons.chevron_right,
                                    color: widget.isSelectionMode ? colors.primary : colors.textSecondary,
                                    size: 22),
                              ]),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: widget.allowMultiple ? SafeArea(
        child: Padding(
          padding: AppUiTokens.of(context).pageInsets(top: 8, bottom: 8),
          child: FilledButton(
            key: const Key('library_confirm_multiple'),
            onPressed: liveSelected.isEmpty ? null : () =>
                Navigator.of(context).pop(List<Exercise>.unmodifiable(liveSelected)),
            child: Text('Añadir seleccionados (${liveSelected.length})'),
          ),
        ),
      ) : null,
    );
  }
}

