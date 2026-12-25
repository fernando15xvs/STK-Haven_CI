import 'package:gym_tracker/core/theme/components/app_reorderable_row.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/unilateral_pause_duration_field.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/routines/application/routine_order_coordinator.dart';
import 'package:core/features/routines/application/routine_superset_coordinator.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/exercises/application/providers/exercise_personal_settings_provider.dart';
import 'package:gym_tracker/features/exercises/presentation/pages/exercise_library_page.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/section_heading.dart';
import 'package:gym_tracker/features/routines/presentation/widgets/routine_weekday_selector.dart';
import 'package:gym_tracker/features/routines/presentation/widgets/routine_series_mode_editor.dart';

class CreateRoutinePage extends ConsumerStatefulWidget {
  final Routine? editingRoutine;

  /// Returns a validated Routine to a parent draft without writing it.
  final bool draftOnly;
  const CreateRoutinePage({super.key, this.editingRoutine, this.draftOnly = false});

  @override
  ConsumerState<CreateRoutinePage> createState() => _CreateRoutinePageState();
}

class _CreateRoutinePageState extends ConsumerState<CreateRoutinePage> {
  final _nameController = TextEditingController();
  final List<RoutineExercise> _selectedExercises = [];
  final _uuid = const Uuid();
  final Set<int> _scheduledDays = {};
  late String _initialName;
  late Set<int> _initialDays;
  late List<RoutineExercise> _initialExercises;
  bool _allowExit = false;

  bool get _isDirty => _nameController.text != _initialName ||
      !setEquals(_scheduledDays,_initialDays) || !listEquals(_selectedExercises,_initialExercises);

  @override
  void initState() {
    super.initState();
    final routine = widget.editingRoutine;
    if (routine != null) {
      _nameController.text = routine.name;
      _scheduledDays.addAll(routine.scheduledDays);
      _selectedExercises.addAll(
        RoutineOrderCoordinator.normalize(
          RoutineSupersetCoordinator.normalize(routine.exercises),
        ),
      );
    }
    _initialName = _nameController.text;
    _initialDays = Set.of(_scheduledDays);
    _initialExercises = List.of(_selectedExercises);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _addExercise() async {
    final selected = await Navigator.push<List<Exercise>>(
      context,
      MaterialPageRoute(
        builder: (_) => const ExerciseLibraryPage(
          isSelectionMode: true, allowMultiple: true,
        ),
      ),
    );
    if (selected == null || !mounted) return;
    for (final exercise in selected) {
      if (!mounted) return;
      await _showExerciseConfig(exercise);
    }
  }

  void _editExercise(int index, Exercise exercise) {
    _showExerciseConfig(exercise, index: index);
  }

  void _replaceExercises(List<RoutineExercise> exercises) {
    final normalized = RoutineOrderCoordinator.normalize(
      List<RoutineExercise>.from(exercises),
    );
    _selectedExercises
      ..clear()
      ..addAll(normalized);
  }

  void _reorderExercises(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex -= 1;
    setState(() {
      _replaceExercises(
        RoutineOrderCoordinator.move(_selectedExercises, oldIndex, newIndex),
      );
    });
  }

  Future<void> _showExerciseConfig(Exercise exercise, {int? index}) async {
    final current = index == null ? null : _selectedExercises[index];
    final personal = ref
        .read(exercisePersonalSettingsProvider.notifier)
        .settingsFor(exercise.id);
    final notesController = TextEditingController(
      text: current?.technicalNotes ?? personal.technicalNotes,
    );
    bool noteEdited = false;
    int sets = current?.targetSets ?? 3;
    int repsMin = current?.targetRepsMin ?? 8;
    int repsMax = current?.targetRepsMax ?? 12;
    int rest = current?.restSeconds ?? 90;
    int warmupSets = current?.warmupSets ?? personal.warmupSets;
    int approachSets = current?.approachSets ?? personal.approachSets;
    int warmupRest = current?.warmupRestSeconds ?? current?.restSeconds ?? 60;
    int approachRest =
        current?.approachRestSeconds ?? current?.restSeconds ?? 90;
    final settings = ref.read(settingsProvider);
    bool preparationUnilateral = current?.preparationUnilateral ?? false;
    int sideRestSeconds =
        current?.unilateralSideRestSeconds ??
        settings.unilateralSideRestSeconds;
    int rememberedSideRest = sideRestSeconds > 0
        ? sideRestSeconds : (settings.unilateralSideRestSeconds > 0
            ? settings.unilateralSideRestSeconds : 60);
    var preferredStartSide = current == null ? PreferredWorkoutSide.automatic : current.preferredUnilateralStartSide ?? settings.preferredUnilateralStartSide;
    bool sameWeight=current?.sameWeightForBothSides??settings.unilateralSameWeightByDefault;
    RoutineExercisePhase phase = current?.phase ?? RoutineExercisePhase.main;
    bool unilateral = current?.unilateral ?? false;
    var seriesModes = Map<String, SeriesRecordingMode>.of(
      current?.seriesModes ?? const {},
    );

    RoutineExercise modeDraft() => RoutineExercise(
      exerciseId: exercise.id, order: index ?? _selectedExercises.length,
      targetSets: sets, targetRepsMin: repsMin, targetRepsMax: repsMax,
      restSeconds: rest, warmupSets: warmupSets, approachSets: approachSets,
      phase: phase, unilateral: unilateral,
      preparationUnilateral: preparationUnilateral, seriesModes: seriesModes,
    );

    bool hasUnilateral() => modeDraft().hasSeriesMode(SeriesRecordingMode.unilateral);

    UnilateralTarget unilateralTarget =
        current?.unilateralTarget ?? UnilateralTarget.other;

    bool dirty = false;
    bool allowClose = false;
    bool configSaving = false;
    bool dialogOpen = false;

    Future<void> requestClose(BuildContext sheetCtx, StateSetter refresh) async {
      if (dialogOpen || configSaving) return;
      dialogOpen = true;
      var discard = !dirty;
      if (dirty) {
        discard = await showDialog<bool>(
              context: sheetCtx,
              builder: (dialogCtx) => AlertDialog(
                title: const Text('Descartar cambios'),
                content: const Text('La configuración del ejercicio no se ha guardado.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogCtx, false),
                    child: const Text('Seguir editando'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogCtx, true),
                    child: const Text('Descartar'),
                  ),
                ],
              ),
            ) ?? false;
      }
      dialogOpen = false;
      if (!discard || !sheetCtx.mounted) return;
      refresh(() => allowClose = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (sheetCtx.mounted) Navigator.pop(sheetCtx);
      });
    }

    await BottomActionSheet.open<void>(context: context, builder: (ctx) => StatefulBuilder(
        builder: (ctx, setBottomState) {
          void markDirty(VoidCallback update) {
            setBottomState(() {
              update();
              dirty = true;
            });
          }
          return PopScope<void>(
            canPop: allowClose,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) requestClose(ctx, setBottomState);
            },
            child: BottomActionSheet.adapt(ctx,
            child: SizedBox(
              height: (MediaQuery.sizeOf(ctx).height -
                  MediaQuery.viewInsetsOf(ctx).bottom) * 0.90,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md, AppSpacing.sm, AppSpacing.xs, AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(exercise.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.headlineLarge),
                            Text('Configurar ejercicio',
                              style: AppTypography.bodySmall),
                          ],
                        )),
                        IconButton(
                          key: const ValueKey('exercise_config_close'),
                          tooltip: 'Cerrar configuración',
                          onPressed: () => requestClose(ctx, setBottomState),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: SingleChildScrollView(
                      key: const ValueKey('exercise_config_scroll'),
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                _ConfigSection(
                  title: phase == RoutineExercisePhase.main
                      ? 'Series y repeticiones'
                      : phase == RoutineExercisePhase.mobility
                      ? 'Movilidad'
                      : 'Estiramiento',
                  child: Column(
                    children: [
                      _CounterRow(
                        label: phase == RoutineExercisePhase.main
                            ? 'Series'
                            : 'Series / rondas',
                        value: sets,
                        min: 1,
                        max: 10,
                        onChanged: (value) =>
                            markDirty(() => sets = value),
                      ),
                      const SizedBox(height: 10),
                      _CounterRow(
                        label: 'Reps mínimas',
                        value: repsMin,
                        min: 1,
                        max: repsMax,
                        onChanged: (value) =>
                            markDirty(() => repsMin = value),
                      ),
                      const SizedBox(height: 10),
                      _CounterRow(
                        label: 'Reps máximas',
                        value: repsMax,
                        min: repsMin,
                        max: 50,
                        onChanged: (value) =>
                            markDirty(() => repsMax = value),
                      ),
                      const SizedBox(height: 10),
                      _CounterRow(
                        label: 'Descanso entre series',
                        value: rest,
                        valueText: rest == 0 ? '0 s' :
                            rest % 60 == 0 ? '${rest ~/ 60} min' :
                            '${rest ~/ 60}:${(rest % 60).toString().padLeft(2, '0')}',
                        min: 0,
                        max: rest > 600 ? rest : 600,
                        step: 15,
                        onChanged: (value) => markDirty(() {
                          rest = value;
                        }),
                      ),
                    ],
                  ),
                ),

                _ConfigSection(
                  title: 'Trabajo unilateral',
                  child: Column(
                    children: [
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Predeterminado unilateral'),
                        subtitle: const Text('Apagado: bilateral. Puedes cambiar cada serie por separado.'),
                        value: unilateral,
                        activeTrackColor: AppColors.of(context).primary,
                        onChanged: (value) => markDirty(() {
                          unilateral = value;
                        }),
                      ),
                      if (unilateral || hasUnilateral()) ...[
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: Text('Opciones por lado', style: AppTypography.bodyMedium),
                          initiallyExpanded: unilateralTarget != UnilateralTarget.other ||
                              (preparationUnilateral && (warmupSets > 0 || approachSets > 0)),
                          children: [
                        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Mismo peso en ambos lados'),
                          value:sameWeight,onChanged:(v)=>markDirty(()=>sameWeight=v)),
                        DropdownButtonFormField<PreferredWorkoutSide>(
                          initialValue:preferredStartSide,decoration:const InputDecoration(labelText:'Lado inicial'),
                          items:PreferredWorkoutSide.values.map((side)=>DropdownMenuItem(value:side,child:Text(side.label))).toList(),
                          onChanged:(v){if(v!=null)markDirty(()=>preferredStartSide=v);}),
                        DropdownButtonFormField<UnilateralTarget>(
                          initialValue: unilateralTarget,
                          decoration: const InputDecoration(
                            labelText: 'Zona unilateral',
                          ),
                          items: UnilateralTarget.values
                              .map(
                                (target) => DropdownMenuItem(
                                  value: target,
                                  child: Text(target.label),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value != null) {
                              markDirty(() => unilateralTarget = value);
                            }
                          },
                        ),
                        if (warmupSets > 0 || approachSets > 0) ...[
                          const SizedBox(height: 8),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Preparación también unilateral'),
                            subtitle: const Text(
                              'Desactívalo si calentamiento y aproximación '
                              'los haces bilateral.',
                            ),
                            value: preparationUnilateral,
                            onChanged: (value) => markDirty(
                              () => preparationUnilateral = value,
                            ),
                          ),
                        ],
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text('Cambio entre lados', style: AppTypography.labelMedium),
                        const SizedBox(height: AppSpacing.xs),
                        SegmentedButton<int>(
                          key: const ValueKey('exercise_unilateral_mode'),
                          segments: const [
                            ButtonSegment(value: 0, label: Text('Directo')),
                            ButtonSegment(value: 1, label: Text('Con pausa')),
                          ],
                          selected: {sideRestSeconds == 0 ? 0 : 1},
                          onSelectionChanged: (values) => markDirty(() {
                            if (values.first == 0) {
                              if (sideRestSeconds > 0) rememberedSideRest = sideRestSeconds;
                              sideRestSeconds = 0;
                            } else {
                              sideRestSeconds = rememberedSideRest;
                            }
                          }),
                        ),
                        if (sideRestSeconds > 0) ...[
                        const SizedBox(height: AppSpacing.sm),
                        UnilateralPauseDurationField(
                          keyPrefix: 'exercise_side_rest',
                          seconds: sideRestSeconds,
                          onChanged: (value) => markDirty(() {
                            sideRestSeconds = value;
                            rememberedSideRest = value;
                          }),
                        ),
                      ],
                        const SizedBox(height: AppSpacing.sm),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          rest == 0
                            ? 'Tras ambos lados: sin pausa adicional.'
                            : 'Tras ambos lados: $rest s entre series.',
                          style: AppTypography.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),


                if (phase == RoutineExercisePhase.main) ...[
                  const SizedBox(height: 14),
                  _ConfigSection(
                    title: 'Preparación',
                    collapsible: true,
                    initiallyExpanded: warmupSets > 0 || approachSets > 0,
                    subtitle: 'Calentamiento y aproximación · no cuentan para PRs',
                    child: Column(
                      children: [
                        _CounterRow(
                          label: 'Calentamiento',
                          value: warmupSets,
                          min: 0,
                          max: 5,
                          onChanged: (value) =>
                              markDirty(() => warmupSets = value),
                        ),
                        if (warmupSets > 0) ...[
                          const SizedBox(height: 10),
                          _CounterRow(
                            label: 'Descanso calentamiento (s)',
                            value: warmupRest,
                            min: 0,
                            max: 300,
                            step: 15,
                            onChanged: (value) =>
                                markDirty(() => warmupRest = value),
                          ),
                        ],
                        const SizedBox(height: 10),
                        _CounterRow(
                          label: 'Aproximación',
                          value: approachSets,
                          min: 0,
                          max: 5,
                          onChanged: (value) =>
                              markDirty(() => approachSets = value),
                        ),
                        if (approachSets > 0) ...[
                          const SizedBox(height: 10),
                          _CounterRow(
                            label: 'Descanso aproximación (s)',
                            value: approachRest,
                            min: 0,
                            max: 300,
                            step: 15,
                            onChanged: (value) =>
                                markDirty(() => approachRest = value),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),

                _ConfigSection(
                  title: 'Nota técnica',
                  collapsible: true,
                  initiallyExpanded: notesController.text.isNotEmpty,
                  subtitle: current != null && current.technicalNotes == null && !noteEdited
                      ? 'Heredada del perfil · editable para esta rutina'
                      : 'Solo esta rutina · opcional',
                  child: TextField(
                    controller: notesController,
                    keyboardType:TextInputType.multiline,
                    textInputAction:TextInputAction.newline,
                    textCapitalization:TextCapitalization.sentences,
                    onChanged: (_) => markDirty(() => noteEdited = true),
                    minLines: 2,
                    maxLines: 5,
                    maxLength: 1200,
                    decoration: const InputDecoration(
                      hintText: 'Ej. mantener escápulas atrás, pausa abajo...',
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                _ConfigSection(
                  title: 'Ubicación en la sesión',
                  collapsible: true,
                  initiallyExpanded: phase != RoutineExercisePhase.main,
                  subtitle: phase.label,
                  child: DropdownButtonFormField<RoutineExercisePhase>(
                    initialValue: phase,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de ejercicio dentro de la rutina',
                    ),
                    items: RoutineExercisePhase.values
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value.label),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (value) {
                      if (value == null) return;
                      markDirty(() => phase = value);
                    },
                  ),
                ),
                const SizedBox(height: 14),
                _ConfigSection(
                  title: 'Personalizar series',
                  collapsible: true,
                  initiallyExpanded: seriesModes.isNotEmpty,
                  subtitle: 'Bilateral o unilateral por serie',
                  child: RoutineSeriesModeEditor(
                    exercise: modeDraft(),
                    onChanged: (value) => markDirty(() => seriesModes = value),
                  ),
                ),
                const SizedBox(height: 14),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md, AppSpacing.xs, AppSpacing.md, AppSpacing.xs,
                      ),
                      child: LayoutBuilder(
                        builder: (context, bounds) {
                          final save = SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    key: const ValueKey('exercise_config_save'),
                    onPressed: configSaving ? null : () {
                      if (!mounted || !ctx.mounted) return;
                      setBottomState(() => configSaving = true);
                      final configured = RoutineExercise(
                        exerciseId: exercise.id,
                        order: index ?? _selectedExercises.length,
                        targetSets: sets,
                        targetRepsMin: repsMin,
                        targetRepsMax: repsMax,
                        restSeconds: rest,
                        warmupSets: phase == RoutineExercisePhase.main
                            ? warmupSets
                            : 0,
                        approachSets: phase == RoutineExercisePhase.main
                            ? approachSets
                            : 0,
                        warmupRestSeconds: phase == RoutineExercisePhase.main
                            ? warmupRest
                            : null,
                        approachRestSeconds: phase == RoutineExercisePhase.main
                            ? approachRest
                            : null,
                        phase: phase,
                        unilateral: unilateral,
                        seriesModes: modeDraft().validSeriesModes,
                        unilateralTarget: unilateralTarget,
                        preparationUnilateral:
                            unilateral && phase == RoutineExercisePhase.main
                            ? preparationUnilateral
                            : true,
                        unilateralSideRestSeconds: unilateral || hasUnilateral()
                            ? sideRestSeconds
                            : null,
                        sameWeightForBothSides:(unilateral || hasUnilateral())?sameWeight:null,
                        preferredUnilateralStartSide: unilateral || hasUnilateral()
                            ? preferredStartSide
                            : null,
                        supersetGroupId: current?.supersetGroupId,
                        technicalNotes: noteEdited || current == null
                            ? notesController.text.trim()
                            : current.technicalNotes,
                      );
                      setState(() {
                        if (index == null) {
                          _selectedExercises.add(configured);
                        } else {
                          _selectedExercises[index] = configured;
                        }
                        _replaceExercises(_selectedExercises);
                      });
                      if (ctx.mounted) {
                        setBottomState(() => allowClose = true);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (ctx.mounted) Navigator.pop(ctx);
                        });
                      }
                    },
                    child: Text(
                      index == null ? 'Añadir ejercicio' : 'Guardar cambios',
                    ),
                  ),
                );
                          final cancel = TextButton(
                            key: const ValueKey('exercise_config_cancel'),
                            onPressed: () => requestClose(ctx, setBottomState),
                            child: const Text('Cancelar'),
                          );
                          if (bounds.maxWidth < 350 ||
                              MediaQuery.textScalerOf(context).scale(14) > 20) {
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [save, cancel],
                            );
                          }
                          return Row(
                            children: [
                              cancel,
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(child: save),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          );
        },
      ),
    ).whenComplete(notesController.dispose);
  }

  Future<void> _showSupersetManager() async {
    if (_selectedExercises.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Añade al menos dos ejercicios para crear una superserie.',
          ),
        ),
      );
      return;
    }

    var firstIndex = 0;
    var secondIndex = 1;
    await BottomActionSheet.open<void>(context: context, showClose: true, builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final groups = RoutineSupersetCoordinator.groups(_selectedExercises);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.of(context).textDisabled,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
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
                        Icons.link,
                        color: AppColors.of(context).primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Superseries de la rutina',
                            style: AppTypography.headlineLarge,
                          ),
                          Text(
                            'El par se cargará automáticamente al iniciar el entrenamiento.',
                            style: AppTypography.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (groups.isEmpty)
                  _EmptySupersetState()
                else
                  ...groups.entries.map((entry) {
                    final indexes = entry.value;
                    final names = indexes
                        .map((itemIndex) => _exerciseName(itemIndex))
                        .join('  +  ');
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).primaryFaded,
                        borderRadius: AppRadius.md_,
                        border: Border.all(
                          color: AppColors.of(
                            context,
                          ).primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.link,
                            color: AppColors.of(context).primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(names, style: AppTypography.bodyMedium),
                          ),
                          IconButton(
                            tooltip: 'Quitar superserie',
                            onPressed: () {
                              setState(() {
                                _replaceExercises(
                                  RoutineSupersetCoordinator.unpair(
                                    _selectedExercises,
                                    indexes.first,
                                  ),
                                );
                              });
                              setSheetState(() {});
                            },
                            icon: Icon(
                              Icons.link_off,
                              color: AppColors.of(context).error,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                const SizedBox(height: 18),
                Text('Crear un par', style: AppTypography.headlineSmall),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: firstIndex,
                  decoration: const InputDecoration(labelText: 'Ejercicio A'),
                  items: List.generate(
                    _selectedExercises.length,
                    (itemIndex) => DropdownMenuItem(
                      value: itemIndex,
                      child: Text(
                        _exerciseName(itemIndex),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  onChanged: (value) {
                    if (value == null) return;
                    setSheetState(() {
                      firstIndex = value;
                      if (secondIndex == firstIndex) {
                        secondIndex = firstIndex == 0 ? 1 : 0;
                      }
                    });
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  key: ValueKey('routine-superset-$firstIndex-$secondIndex'),
                  initialValue: secondIndex,
                  decoration: const InputDecoration(labelText: 'Ejercicio B'),
                  items:
                      List.generate(
                            _selectedExercises.length,
                            (itemIndex) => itemIndex,
                          )
                          .where((itemIndex) => itemIndex != firstIndex)
                          .map(
                            (itemIndex) => DropdownMenuItem(
                              value: itemIndex,
                              child: Text(
                                _exerciseName(itemIndex),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setSheetState(() => secondIndex = value);
                    }
                  },
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      final groupId = 'routine_superset_${_uuid.v4()}';
                      setState(() {
                        _replaceExercises(
                          RoutineSupersetCoordinator.pair(
                            _selectedExercises,
                            firstIndex,
                            secondIndex,
                            groupId,
                          ),
                        );
                      });
                      setSheetState(() {});
                    },
                    icon: const Icon(Icons.add_link),
                    label: const Text('Crear superserie'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _exerciseName(int index) {
    final id = _selectedExercises[index].exerciseId;
    final allExercises = ref.read(exerciseListProvider);
    for (final exercise in allExercises) {
      if (exercise.id == id) return exercise.name;
    }
    return 'Ejercicio ${index + 1}';
  }

  void _removeExercise(int index) {
    setState(() {
      final unpaired = RoutineSupersetCoordinator.unpair(
        _selectedExercises,
        index,
      );
      final updated = List<RoutineExercise>.from(unpaired)..removeAt(index);
      _replaceExercises(updated);
    });
  }

  bool _saving = false;
  bool _confirmingExit=false;

  Future<void> _saveRoutine() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor, ingresa un nombre.')),
      );
      return;
    }
    if (_selectedExercises.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Añade al menos un ejercicio.')),
      );
      return;
    }

    MobileKeyboard.dismiss();
    final routine = Routine(
      id: widget.editingRoutine?.id ?? _uuid.v4(),
      name: name,
      scheduledDays: _scheduledDays.toList()..sort(),
      exercises: RoutineOrderCoordinator.normalize(
        RoutineSupersetCoordinator.normalize(_selectedExercises),
      ),
      createdAt: widget.editingRoutine?.createdAt ?? DateTime.now(),
    );
    if (widget.draftOnly) {
      _allowExit = true;
      Navigator.pop(context, routine);
      return;
    }
    setState(() => _saving = true);
    try {
      final notifier = ref.read(routineListProvider.notifier);
      if (widget.editingRoutine != null) {
        await notifier.updateRoutine(routine);
      } else {
        await notifier.addRoutine(routine);
      }
      if (mounted) { _allowExit = true; Navigator.pop(context); }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo guardar la rutina. Inténtalo de nuevo.')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allExercises = ref.watch(exerciseListProvider);
    final exerciseById={for(final exercise in allExercises)exercise.id:exercise};
    final supersetCount = RoutineSupersetCoordinator.groups(
      _selectedExercises,
    ).length;

    return PopScope(canPop: _allowExit, onPopInvokedWithResult: (didPop, _) async {
      if(didPop || _saving || _confirmingExit) return;
      _confirmingExit=true;
      try{
      final discard = !_isDirty || await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:const Text('Descartar cambios'),content:const Text('Los cambios sin guardar se perderán.'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Seguir editando')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Descartar'))],
      )) == true;
      if(discard && mounted){ _allowExit=true; Navigator.pop(context); }
      }finally{_confirmingExit=false;}
    }, child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.editingRoutine != null ? 'Editar Rutina' : 'Nueva Rutina',
          style: AppTypography.headlineMedium,
        ),
        centerTitle: false,
        elevation: 0,
        actions: [
          TextButton(
            onPressed: _saving ? null : _saveRoutine,
            child: Text(
              'Guardar',
              style: AppTypography.labelLarge.copyWith(
                color: AppColors.of(context).primary,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
        padding: SecondaryScreenInsets.scrollPadding(context, AppUiTokens.of(context).pageInsets(top: 0, bottom: 0)),
        children: [
          PremiumCard(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 4,
            ),
            child: TextField(
              controller: _nameController,
              textInputAction:TextInputAction.done,
              textCapitalization:TextCapitalization.sentences,
              style: AppTypography.bodyLarge,
              decoration: InputDecoration(
                hintText: 'Nombre de la rutina...',
                hintStyle: AppTypography.bodyMedium.copyWith(
                  color: AppColors.of(context).textSecondary,
                ),
                border: InputBorder.none,
                enabledBorder:InputBorder.none,focusedBorder:InputBorder.none,
              ),
            ),
          ),
          SizedBox(height: AppUiTokens.of(context).itemGap),
          PremiumCard(padding:AppUiTokens.of(context).compactCardInsets,child: ExpansionTile(
            shape:const Border(),collapsedShape:const Border(),tilePadding: EdgeInsets.zero,
            title: const Text('Programación independiente'),
            subtitle: Text(_scheduledDays.isEmpty?'Opcional · Sin configurar':'${_scheduledDays.length} días'),
            children:[
              const Text('Solo se aplica si usas la rutina de forma independiente.'),
              const SizedBox(height: AppSpacing.sm),
              RoutineWeekdaySelector(selectedDays:_scheduledDays,onDayTapped:(day)=>setState((){
                if(!_scheduledDays.add(day))_scheduledDays.remove(day);
              })),
            ],
          )),
          SizedBox(height: AppUiTokens.of(context).sectionGap),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const SectionHeading(title: 'EJERCICIOS'),
              if (_selectedExercises.length >= 2)
                TextButton.icon(
                  onPressed: _showSupersetManager,
                  icon: Icon(
                    Icons.link,
                    size: 16,
                    color: supersetCount > 0
                        ? AppColors.of(context).primary
                        : AppColors.of(context).textSecondary,
                  ),
                  label: Text(
                    supersetCount > 0
                        ? 'Superseries ($supersetCount)'
                        : 'Superseries',
                    style: AppTypography.labelLarge.copyWith(
                      color: supersetCount > 0
                          ? AppColors.of(context).primary
                          : AppColors.of(context).textSecondary,
                    ),
                  ),
                ),
              TextButton.icon(
                onPressed: _addExercise,
                icon: Icon(
                  Icons.add,
                  size: 16,
                  color: AppColors.of(context).primary,
                ),
                label: Text(
                  'Añadir',
                  style: AppTypography.labelLarge.copyWith(
                    color: AppColors.of(context).primary,
                  ),
                ),
              ),
            ],
          ),
          if (_selectedExercises.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Row(
                children: [
                  Icon(
                    Icons.drag_indicator,
                    size: 16,
                    color: AppColors.of(context).textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text(
                    'Arrastra el asa para cambiar el orden',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.of(context).textSecondary,
                    ),
                  )),
                ],
              ),
            ),
          ],
          if (_selectedExercises.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xxxl),
                child: Text(
                  'Añade ejercicios a tu rutina',
                  style: AppTypography.bodyLarge.copyWith(
                    color: AppColors.of(context).textSecondary,
                  ),
                ),
              ),
            )
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: _selectedExercises.length,
              onReorder: _reorderExercises,
              proxyDecorator: (child, index, animation) => Material(
                elevation: 8,
                borderRadius: AppRadius.lg_,
                child: child,
              ),
              itemBuilder: (context, index) {
                final item = _selectedExercises[index];
                final exercise=exerciseById[item.exerciseId]??Exercise(id:'',name:'Desconocido',muscleGroup:'');
                final extras = <String>[
                  if (item.phase != RoutineExercisePhase.main)
                    item.phase.shortLabel,
                  if (item.warmupSets > 0) '${item.warmupSets} calent.',
                  if (item.approachSets > 0) '${item.approachSets} aprox.',
                  if (item.hasSeriesMode(SeriesRecordingMode.unilateral))
                    item.hasSeriesMode(SeriesRecordingMode.bilateral)
                        ? 'Bilateral y unilateral'
                        : 'Unilateral · ${item.unilateralTarget.label}',
                  if (item.isInSuperset) 'Superserie',
                ];

                return Padding(
                  key: ValueKey(
                    '${item.exerciseId}-${item.order}-${item.supersetGroupId ?? 'solo'}',
                  ),
                  padding: EdgeInsets.only(bottom:AppUiTokens.of(context).itemGap),
                  child: PremiumCard(
                    padding:AppUiTokens.of(context).compactCardInsets,child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      onTap: () => _editExercise(index, exercise),
                      leading: AppReorderHandle(index:index,grouped:item.isInSuperset),
                      title: Text(
                        exercise.name,
                        style: AppTypography.bodyLarge.copyWith(fontWeight:FontWeight.w600),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                          item.phase == RoutineExercisePhase.main
                              ? '${item.targetSets} efectivas × ${item.targetRepsMin}-${item.targetRepsMax} · ${item.restSeconds}s${extras.isEmpty ? '' : ' · ${extras.join(' · ')}'}'
                              : '${item.targetSets} ${item.phase == RoutineExercisePhase.mobility ? 'movilidad' : 'estiramiento'} × ${item.targetRepsMin}-${item.targetRepsMax}${extras.isEmpty ? '' : ' · ${extras.join(' · ')}'}',
                          style: AppTypography.bodySmall,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.tune,
                            color: AppColors.of(context).textSecondary,
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.delete_outline,
                              color: AppColors.of(context).error,
                            ),
                            onPressed: () => _removeExercise(index),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          const SizedBox(height: AppSpacing.xxxl),
        ],
      ),
    ));
  }
}

class _EmptySupersetState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.of(context).surface,
        borderRadius: AppRadius.md_,
        border: Border.all(color: AppColors.of(context).border),
      ),
      child: Text(
        'No hay superseries configuradas.',
        style: AppTypography.bodyMedium,
      ),
    );
  }
}

class _ConfigSection extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final bool collapsible;
  final bool initiallyExpanded;

  const _ConfigSection({
    required this.title,
    this.subtitle,
    required this.child,
    this.collapsible = false,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final heading = Text(title, style: AppTypography.headlineSmall);
    return PremiumCard(
      padding: AppUiTokens.of(context).compactCardInsets,
      child: collapsible
          ? ExpansionTile(
              shape:const Border(),collapsedShape:const Border(),tilePadding: EdgeInsets.zero,
              title: heading,
              subtitle: subtitle == null
                  ? null
                  : Text(subtitle!, style: AppTypography.bodySmall),
              initiallyExpanded: initiallyExpanded,
              children: [child],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                if (subtitle != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(subtitle!, style: AppTypography.bodySmall),
                ],
                const SizedBox(height: AppSpacing.sm),
                child,
              ],
            ),
    );
  }
}

class _CounterRow extends StatelessWidget {
  final String label;
  final int value;
  final int min;
  final int max;
  final int step;
  final String? valueText;
  final ValueChanged<int> onChanged;

  const _CounterRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    this.step = 1,
    this.valueText,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.outlined(
          tooltip: 'Disminuir $label',
          onPressed: value > min
              ? () => onChanged((value - step).clamp(min, max).toInt())
              : null,
          icon: const Icon(Icons.remove, size: 18),
        ),
        SizedBox(
          width: valueText == null ? 48 : 70,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(valueText ?? '$value', style: AppTypography.headlineSmall),
          ),
        ),
        IconButton.outlined(
          tooltip: 'Aumentar $label',
          onPressed: value < max
              ? () => onChanged((value + step).clamp(min, max).toInt())
              : null,
          icon: const Icon(Icons.add, size: 18),
        ),
      ],
    );
    final title = Text(label, style: AppTypography.bodyMedium);
    return LayoutBuilder(builder: (context, bounds) {
      if (bounds.maxWidth < 280 || MediaQuery.textScalerOf(context).scale(14) > 21) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [title, Align(alignment: Alignment.centerRight, child: controls)],
        );
      }
      return Row(children: [Expanded(child: title), controls]);
    });
  }
}

