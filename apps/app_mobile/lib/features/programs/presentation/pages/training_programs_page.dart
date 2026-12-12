import 'package:core/features/programs/application/program_catalog.dart';
import 'package:gym_tracker/features/routines/presentation/pages/create_routine_page.dart';
import 'package:gym_tracker/features/routines/presentation/pages/routine_overview_page.dart';
import 'package:gym_tracker/core/theme/components/app_reorderable_row.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/features/routines/presentation/widgets/routine_weekday_selector.dart';
import 'package:gym_tracker/core/theme/components/app_menu_label.dart';
import 'package:gym_tracker/core/theme/components/adaptive_action_row.dart';
import 'package:gym_tracker/features/programs/presentation/widgets/adaptive_planning_sheet.dart';
import 'package:gym_tracker/features/workout/application/workout_launcher.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'dart:async';

import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/programs/application/program_plan_insights.dart';
import 'package:core/features/programs/application/program_adaptation_policy.dart';
import 'package:core/features/programs/application/program_rotation_coordinator.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/programs/application/program_schedule_projector.dart';
import 'package:core/features/programs/application/program_routine_order_policy.dart';
import 'package:core/features/programs/application/program_duration_choices.dart';
import 'package:core/features/programs/application/youth_training_guidance.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String _friendlyProgramName(String value) {
  return value == 'Upper / Lower (4 Días)'
      ? 'Upper / Lower continuo'
      : value;
}

String _friendlyProgramNote(String value) {
  final note = value.trim();
  if (note.startsWith('Instalado desde onboarding ·')) {
    return 'Programa recomendado según tu configuración inicial.';
  }
  return note;
}

class TrainingProgramsPage extends ConsumerStatefulWidget {
  const TrainingProgramsPage({super.key, this.templatesOnly = false, this.embedded = false});
  final bool embedded;

  static Future<void> createPlan(BuildContext context, WidgetRef ref, List<Routine> routines) =>
      _TrainingProgramsPageState._showEditor(context, ref, routines, null);

  /// Opens the same program editor directly at the routine step.
  static Future<void> addRoutines(BuildContext context, WidgetRef ref, TrainingProgram program) =>
    _TrainingProgramsPageState._showEditor(context,ref,ref.read(routineListProvider),program,initialStep:1);

  final bool templatesOnly;

  @override
  ConsumerState<TrainingProgramsPage> createState() =>
      _TrainingProgramsPageState();
}

class _TrainingProgramsPageState extends ConsumerState<TrainingProgramsPage> {
  bool _reconcileScheduled = false;
  bool _mutationBusy=false;

  Future<void> _mutate(Future<void> Function() action) async {
    if(_mutationBusy)return;
    setState(()=>_mutationBusy=true);
    try{await action();}
    catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo completar la operación. Inténtalo de nuevo.')));}
    finally{if(mounted)setState(()=>_mutationBusy=false);}
  }

  @override
  Widget build(BuildContext context) {
    if (!_reconcileScheduled) {
      _reconcileScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          ref.read(trainingProgramListProvider.notifier).reconcileActive(),
        );
      });
    }
    final allPrograms = ref.watch(trainingProgramListProvider);
    final programs = allPrograms.where((program)=>program.isTemplate==widget.templatesOnly).toList()
      ..sort((a,b)=>a.isActive==b.isActive?b.createdAt.compareTo(a.createdAt):a.isActive?-1:1);
    final routines = ref.watch(routineListProvider);
    final independent=widget.templatesOnly?<Routine>[]:ProgramCatalog.independentRoutines(routines,allPrograms);
    final history = ref.watch(workoutHistoryProvider);
    final now = ref.watch(trainingDayClockProvider);
    final profile=ref.watch(userExperienceProfileProvider).value;
    final isMinor=(profile?.ageAt(DateTime.now()) ?? 99)<18;
    final youthGuidance=YouthTrainingGuidance.forProfile(
      profile,DateTime.now());
    final routineById = <String, Routine>{
      for (final routine in routines) routine.id: routine,
    };

    return Scaffold(
      appBar: widget.embedded ? null : AppBar(
        title: Text(widget.templatesOnly
            ? 'Plantillas de programas'
            : 'Administrar programas'),
        actions: [
          if (!widget.templatesOnly)
            IconButton(
              key: const ValueKey('create_training_plan'),
              tooltip: 'Nuevo plan',
              onPressed: _mutationBusy?null:()=>_mutate(()=>_showEditor(context,ref,routines,null)),
              icon: const Icon(Icons.add_rounded),
            ),
        ],
      ),
      body: Column(children:[
        if(youthGuidance!=null)
          Padding(
            padding:AppUiTokens.of(context).pageInsets(bottom:0),
            child:Card(
              key:ValueKey(isMinor?'training_youth_guidance':
                'training_age_unknown_guidance'),
              child:Padding(
                padding:EdgeInsets.all(AppUiTokens.of(context).cardPadding),
                child:Column(
                  crossAxisAlignment:CrossAxisAlignment.start,
                  children:[
                    Row(children:[
                      Icon(Icons.health_and_safety_outlined,
                        color:Theme.of(context).colorScheme.primary),
                      const SizedBox(width:8),
                      Expanded(child:Text(isMinor?'Entrenar con buena técnica':
                        'Entrena a tu ritmo',
                        style:Theme.of(context).textTheme.titleMedium)),
                    ]),
                    const SizedBox(height:6),
                    Text(youthGuidance,
                      key:const ValueKey('training_age_safety_guidance'),
                      style:Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height:4),
                    Text(isMinor
                      ?'Tus rutinas anteriores se conservan; '
                        'no instalamos automáticamente un programa adulto.'
                      :'Tu historial y tus rutinas se conservan; '
                        'no se instalará un programa automáticamente.',
                      style:Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ),
          ),
        Expanded(child:programs.isEmpty && independent.isEmpty
          ? widget.templatesOnly
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Aún no tienes plantillas de programas. '
                      'Puedes guardar uno como plantilla desde Administrar.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : _EmptyPrograms(hasRoutines: routines.isNotEmpty)
          : ListView.builder(
              padding: SecondaryScreenInsets.scrollPadding(context, AppUiTokens.of(context).pageInsets(top:16,bottom:32)),
              itemCount: programs.length+(independent.isEmpty?0:1),
              itemBuilder: (context, index) {
                if(index==programs.length){
                  return PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                    Text('Rutinas independientes',style:AppTypography.headlineSmall),
                    for(final r in independent)ListTile(contentPadding:EdgeInsets.zero,
                      title:Text(r.name),subtitle:Text('${r.exercises.length} ejercicios'),
                      onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CreateRoutinePage(editingRoutine:r))),
                      trailing:IconButton(tooltip:'Entrenar ${r.name} independientemente',icon:const Icon(Icons.play_circle_outline),
                        onPressed:()=>WorkoutLauncher.launch(context,ref,r,independent:true))),
                  ]));
                }
                final stored = programs[index];
                final program = stored.isActive && !stored.isTemplate
                    ? ProgramAdaptationPolicy.prepare(ProgramRotationCoordinator.reconcile(stored,history),routines,now)
                    : stored;
                final insights = ProgramPlanInsights.calculate(
                  program: program,
                  routines: routines,
                  now: now,
                );
                return Padding(
                  padding: EdgeInsets.only(bottom: AppUiTokens.of(context).itemGap),
                  child: _ProgramCard(
                    now: now,
                    program: program,
                    routineById: routineById,
                    insights: insights,
                    onActivate: () => _mutate(()=>_activateProgram(context,ref,program)),
                    onPlanning: program.isActive && !program.isTemplate
                        ? () => _openPlanning(context, ref) : null,
                    onEdit: () => _mutate(()=>_showEditor(context,ref,routines,program)),
                    onDuplicate: () => _mutate(() async {
                      final copy=await ref.read(trainingProgramListProvider.notifier).duplicate(program.id);
                      if(copy!=null&&mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Programa duplicado con rutinas independientes.')));
                    }),
                    onSaveTemplate: program.isTemplate
                        ? null
                        : () => _mutate(() async {
                          final template=await ref.read(trainingProgramListProvider.notifier).saveAsTemplate(program.id);
                          if(template!=null&&mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Plantilla guardada.')));
                        }),
                    onUseTemplate: program.isTemplate
                        ? () => _mutate(()=>_useTemplate(context,ref,program))
                        : null,
                    onPause: program.isActive && !program.isTemplate && insights.weekPlan?.isPaused != true
                        ? () => _mutate(()=>_changeProgramPause(context,ref,program.id,true)) : null,
                    onResume: !program.isTemplate && (!program.isActive || insights.weekPlan?.isPaused == true)
                        ? () => program.isActive
                            ? _mutate(()=>_changeProgramPause(context,ref,program.id,false))
                            : _mutate(()=>_activateProgram(context,ref,program))
                        : null,
                    onDelete: () => _mutate(()=>_confirmDelete(context,ref,program)),
                  ),
                );
              },
            ),
        ),
      ]),
    );
  }



  static Future<void> _showEditor(
    BuildContext context,
    WidgetRef ref,
    List<Routine> routines,
    TrainingProgram? existing, {int initialStep=0}
  ) async {
    final name = TextEditingController(
      text: existing == null ? 'Mi plan' : _friendlyProgramName(existing.name),
    );
    final notes = TextEditingController(
      text: existing == null ? '' : _friendlyProgramNote(existing.notes),
    );
    var durationWeeks = existing?.durationWeeks ?? 8;
    var routineIds = List<String>.from(existing?.routineIds ?? const []);
    var scheduleMode =
        existing?.scheduleMode ?? ProgramScheduleMode.continuous;
    var sequencePolicy = existing?.sequencePolicy ?? ProgramSequencePolicy.rolling;
    var weeklySlots = List<String>.from(existing?.weeklySequence ?? const []);
    if (existing != null && !existing.repeatsWeekly) {
      weeklySlots = List<String>.from(existing.weeklySequenceRoutineIds);
    }
    var targetSessionsPerWeek =
        existing == null
            ? 3
            : ProgramScheduleProjector.effectiveTargetSessionsPerWeek(
                existing,
                routines,
              );
    var trainingWeekdays = existing == null
        ? ProgramScheduleProjector.recommendedTrainingWeekdays(
            targetSessionsPerWeek,
          )
        : ProgramScheduleProjector.effectiveTrainingWeekdays(
            existing,
            routines,
          );
    var fixedWeekdayRoutineIds = Map<int, String>.from(
      existing?.fixedWeekdayRoutineIds ?? const <int, String>{},
    );
    var deloadWeeks = Set<int>.from(existing?.deloadWeeks ?? const {});
    final currentWeek = existing?.weekAt(DateTime.now()) ?? 1;

    final staged = <String, Routine>{};
    var step = initialStep;
    var closing = false;
    var editingChild = false;
    var saving = false;
    String? error;
    final route = MaterialPageRoute<void>(builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final byId = <String, Routine>{
            for (final routine in ref.read(routineListProvider)) routine.id: routine,
            ...staged,
          };

          Future<void> requestClose() async {
            if (closing || saving || editingChild) return;
            closing = true;
            try {
              final discard = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
                title:const Text('¿Descartar cambios?'),
                content:const Text('Los cambios del programa y las rutinas nuevas de este borrador no se guardarán. Las rutinas existentes se conservan.'),
                actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Seguir editando')),
                  FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Descartar'))],
              ));
              if (discard == true && context.mounted) Navigator.pop(context);
            } finally { closing = false; }
          }

          Future<void> createDraftRoutine() async {
            if (editingChild || saving) return;
            setDialogState(()=>editingChild=true);
            try {
              final result = await Navigator.of(context).push<Routine>(
                MaterialPageRoute(builder:(_)=>const CreateRoutinePage(draftOnly:true)));
              if(result==null || !context.mounted)return;
              setDialogState(() {
                staged[result.id]=result;
                routineIds=[...routineIds,result.id];
              });
            } finally {
              if(context.mounted)setDialogState(()=>editingChild=false);
            }
          }

          void reorderRoutines(int oldIndex, int newIndex) {
            setDialogState(() {
              var adjustedNewIndex = newIndex;
              if (adjustedNewIndex > oldIndex) {
                adjustedNewIndex -= 1;
              }
              final next = List<String>.from(routineIds);
              final moved = next.removeAt(oldIndex);
              next.insert(adjustedNewIndex, moved);
              routineIds = next;
            });
          }

          void useRoutineSchedulesForFixedWeek() {
            final next = <int, String>{};
            for (final routineId in routineIds) {
              final routine = byId[routineId];
              if (routine == null) continue;
              for (final day in routine.scheduledDays) {
                next.putIfAbsent(day, () => routineId);
              }
            }
            setDialogState(() {
              fixedWeekdayRoutineIds = next;
              targetSessionsPerWeek = next.length;
            });
          }

          final repeats = scheduleMode != ProgramScheduleMode.fixed &&
              sequencePolicy == ProgramSequencePolicy.weekly;
          final slotCount = scheduleMode == ProgramScheduleMode.continuous
              ? trainingWeekdays.length : targetSessionsPerWeek.clamp(1, 7).toInt();
          if (repeats) weeklySlots = ProgramRoutineOrderPolicy.normalizeWeeklySlots(
              routineIds, weeklySlots, slotCount);
          final preview = ProgramRoutineOrderPolicy.previewWeeks(
              routineIds, weeklySlots, slotCount, sequencePolicy);
          final scheduleIsValid = switch (scheduleMode) {
            ProgramScheduleMode.continuous => trainingWeekdays.isNotEmpty,
            ProgramScheduleMode.fixed => fixedWeekdayRoutineIds.isNotEmpty,
            ProgramScheduleMode.flexible => targetSessionsPerWeek > 0,
          };
          final ui = AppUiTokens.of(context);
          Future<void> submit() async {
            if (saving) return;
            setDialogState(() { saving = true; error = null; });
            MobileKeyboard.dismiss();
            try {
      final normalizedTargetSessions = switch (scheduleMode) {
        ProgramScheduleMode.continuous => trainingWeekdays.length,
        ProgramScheduleMode.fixed => fixedWeekdayRoutineIds.length,
        ProgramScheduleMode.flexible =>
            targetSessionsPerWeek.clamp(1, 7).toInt(),
      };

      if (existing == null) {
        final current = ref.read(activeTrainingProgramProvider);
        final choice = await _activationChoice(context, current, allowDraft: true);
        if (choice == null || !context.mounted) return;
        final credits = choice=='activate' ? await ProgramStartCreditsSheet.show(context,ref,routineIds,
          {for(final r in [...routines,...staged.values])r.id:r.name}) : const <ProgramStartCredit>[];
        if(credits==null||!context.mounted)return;
        final notifier = ref.read(trainingProgramListProvider.notifier);
        await notifier.withDraftRoutines(staged.values.where((r)=>routineIds.contains(r.id)), () => notifier.create(
              name: name.text,
              routineIds: routineIds,
              durationWeeks: durationWeeks,
              scheduleMode: scheduleMode,
              sequencePolicy: sequencePolicy,
              weeklySequenceRoutineIds: weeklySlots,
              targetSessionsPerWeek: normalizedTargetSessions,
              trainingWeekdays: trainingWeekdays,
              fixedWeekdayRoutineIds: fixedWeekdayRoutineIds,
              deloadWeeks: deloadWeeks,
              notes: notes.text,
              activate: choice == 'activate',
              confirmedActiveId: current?.id,
              initialCredits: credits,
            ));
      } else {
        // A reorder changes positions, never the identity of the pending
        // workout. Historical completions are preserved unchanged.
        final safeNext = ProgramRoutineOrderPolicy.nextIndexAfterEdit(
          existing: existing,
          updatedRoutineIds: routineIds,
        );
        final edited = existing.copyWith(
                name: name.text.trim().isEmpty
                    ? existing.name
                    : name.text.trim(),
                notes: notes.text.trim(),
                durationWeeks: durationWeeks,
                routineIds: routineIds,
                scheduleMode: scheduleMode,
                sequencePolicy: sequencePolicy,
                weeklySequenceRoutineIds: weeklySlots,
                targetSessionsPerWeek: normalizedTargetSessions,
                trainingWeekdays: trainingWeekdays,
                fixedWeekdayRoutineIds: fixedWeekdayRoutineIds,
                deloadWeeks: deloadWeeks,
                nextRotationIndex: safeNext,
              );
        if (existing.adaptation != null && ProgramRoutineOrderPolicy.scheduleChanged(existing,edited)) {
          final proceed = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
            title:const Text('Actualizar planificación'),
            content:const Text('Se conservará tu historial. Los cambios compatibles mantienen las sesiones pendientes; los cambios de estructura pueden reconstruir el orden, intercambios y posposiciones. Las pausas se conservan.'),
            actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
              FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirmar'))]));
          if(proceed!=true||!context.mounted)return;
        }
        final notifier=ref.read(trainingProgramListProvider.notifier);
        await notifier.withDraftRoutines(staged.values.where((r)=>routineIds.contains(r.id)), () => notifier.save(edited));
      }
              if (context.mounted) Navigator.pop(context);
            } catch (_) {
              if (context.mounted) setDialogState(() => error =
                  'No se pudo guardar. Revisa el programa o finaliza el entrenamiento activo.');
            } finally {
              if (context.mounted) setDialogState(() => saving = false);
            }
          }
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) { if (!didPop) requestClose(); },
            child: Scaffold(
              appBar: AppBar(title: Text(existing == null ? 'Crear programa' : 'Editar programa', maxLines: 1, overflow: TextOverflow.ellipsis)),
              body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(padding: ui.pageInsets(top: AppSpacing.xs, bottom: ui.itemGap),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${step+1} de 3 · ${const ['General','Rutinas','Planificación'][step]}',
                      style: AppTypography.headlineSmall),
                    SizedBox(height: ui.itemGap),
                    LinearProgressIndicator(value: (step+1)/3),
                  ])),
                Expanded(child: SingleChildScrollView(
                  key: ValueKey('program_editor_step_$step'),
                  padding: ui.pageInsets(top: AppSpacing.xs, bottom: ui.sectionGap),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  child: IgnorePointer(ignoring: saving, child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (step == 0) ...[
                    TextField(
                      controller: name,
                      textInputAction:TextInputAction.done,
                      textCapitalization:TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Nombre'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      itemHeight: null,
                      value: durationWeeks,
                      decoration: const InputDecoration(
                        labelText: 'Duración del mesociclo',
                      ),
                      items: ProgramDurationChoices.forSelected(durationWeeks)
                          .map(
                            (weeks) => DropdownMenuItem(
                              value: weeks,
                              child: Text('$weeks semanas', maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => durationWeeks = value);
                        }
                      },
                    ),
                    if (existing != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => setDialogState(() {
                            durationWeeks = ProgramDurationChoices.addWeek(durationWeeks);
                          }),
                          icon: const Icon(Icons.copy_all_outlined),
                          label: const Text('Añadir una semana al plan'),
                        ),
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: notes,
                      keyboardType:TextInputType.multiline,
                      textInputAction:TextInputAction.newline,
                      textCapitalization:TextCapitalization.sentences,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(labelText: 'Notas'),
                    ),
                      ],
                      if (step == 1) ...[
                    Text(
                      scheduleMode == ProgramScheduleMode.fixed
                          ? 'Rutinas del plan'
                          : 'Rotación',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      scheduleMode == ProgramScheduleMode.fixed
                          ? 'Estas son las rutinas disponibles para asignar a la semana fija. El orden se conserva por si luego cambias a rotación continua o flexible.'
                          : repeats ? 'Estas son las rutinas que podrás asignar a las posiciones semanales.'
                            : 'La secuencia continúa entre semanas según el orden de las rutinas.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    if (routineIds.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('Añade al menos una rutina.'),
                      )
                    else ...[
                      Row(
                        children: [
                          Icon(
                            Icons.drag_indicator_rounded,
                            size: 18,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Arrastra el asa para cambiar el orden de la rotación.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ReorderableListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        buildDefaultDragHandles: false,
                        itemCount: routineIds.length,
                        onReorder: reorderRoutines,
                        proxyDecorator: (child, index, animation) => Material(
                          elevation: 8,
                          borderRadius: BorderRadius.circular(ui.cardRadius),
                          child: child,
                        ),
                        itemBuilder: (context, index) {
                          final routineId = routineIds[index];
                          final routine = byId[routineId];
                          return AppReorderableRow(
                            key: ValueKey('program-routine-$routineId'),
                            index:index,
                            title: Text(
                                routine?.name ?? 'Rutina eliminada',
                              ),
                              subtitle: Text(
                                'Posición ${index + 1} en la rotación',
                              ),
                              trailing: IconButton(
                                tooltip: 'Quitar del plan',
                                onPressed: () => setDialogState(() {
                                  final next = List<String>.from(routineIds)
                                    ..removeAt(index);
                                  routineIds = next;
                                  fixedWeekdayRoutineIds =
                                      Map<int, String>.from(
                                        fixedWeekdayRoutineIds,
                                      )
                                        ..removeWhere(
                                          (_, value) => value == routineId,
                                        );
                                  if (scheduleMode ==
                                      ProgramScheduleMode.fixed) {
                                    targetSessionsPerWeek =
                                        fixedWeekdayRoutineIds.length;
                                  }
                                }),
                                icon: const Icon(Icons.close_rounded),
                              ),
                          );
                        },
                      ),
                    ],
                    OutlinedButton.icon(onPressed: editingChild || saving ? null : createDraftRoutine,
                      icon: const Icon(Icons.add), label: const Text('Crear rutina nueva')),
                    SizedBox(height:ui.itemGap),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Añadir rutina existente'),
                      children: byId.values
                          .where((routine) => !routineIds.contains(routine.id))
                          .map(
                            (routine) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(routine.name),
                              trailing: const Icon(Icons.add_rounded),
                              onTap: () => setDialogState(() {
                                routineIds = [...routineIds, routine.id];
                              }),
                            ),
                          )
                          .toList(),
                    ),
                      ],
                      if (step == 2) ...[
                    Text(
                      'Cómo quieres programar el plan',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<ProgramScheduleMode>(
                      isExpanded: true,
                      itemHeight: null,
                      value: scheduleMode,
                      decoration: const InputDecoration(
                        labelText: 'Modo de programación',
                      ),
                      items: ProgramScheduleMode.values
                          .map(
                            (mode) => DropdownMenuItem(
                              value: mode,
                              child: Text(mode.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (mode) {
                        if (mode == null) return;
                        setDialogState(() {
                          scheduleMode = mode;
                          if (mode == ProgramScheduleMode.continuous) {
                            if (trainingWeekdays.isEmpty) {
                              trainingWeekdays =
                                  ProgramScheduleProjector
                                      .recommendedTrainingWeekdays(
                                targetSessionsPerWeek.clamp(1, 7).toInt(),
                              );
                            }
                            targetSessionsPerWeek =
                                trainingWeekdays.length;
                          } else if (mode == ProgramScheduleMode.fixed) {
                            targetSessionsPerWeek =
                                fixedWeekdayRoutineIds.length;
                          } else if (targetSessionsPerWeek <= 0) {
                            targetSessionsPerWeek = 3;
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 14),
                    if (scheduleMode == ProgramScheduleMode.continuous) ...[
                      Text(
                        '¿Qué días entrenas normalmente?',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Selecciona tus días habituales.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      RoutineWeekdaySelector(
                         selectedDays: trainingWeekdays,
                         onDayTapped: (day) => setDialogState(() {
                           final next = Set<int>.from(trainingWeekdays);
                           if (!next.add(day)) next.remove(day);
                           trainingWeekdays = next;
                           targetSessionsPerWeek = next.length;
                         }),
                       ),
                       const SizedBox(height: AppSpacing.sm),
                       _EditorFrequencySummary(
                        sessions: trainingWeekdays.length,
                        text: trainingWeekdays.isEmpty
                            ? 'Selecciona al menos un día.'
                            : trainingWeekdays.length == 7
                                ? '7 sesiones/semana · una oportunidad cada día. Puedes dejar días sin marcar si quieres días libres.'
                                : '${trainingWeekdays.length} ${trainingWeekdays.length == 1 ? 'sesión' : 'sesiones'} por semana',
                      ),
                      
                    ] else if (scheduleMode ==
                        ProgramScheduleMode.fixed) ...[
                      Text(
                        'Semana fija',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Asigna una rutina concreta a cada día. Esta programación pertenece al plan y tiene prioridad sobre los días opcionales guardados en las rutinas.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      for (final entry in const [
                        (DateTime.monday, 'Lunes'),
                        (DateTime.tuesday, 'Martes'),
                        (DateTime.wednesday, 'Miércoles'),
                        (DateTime.thursday, 'Jueves'),
                        (DateTime.friday, 'Viernes'),
                        (DateTime.saturday, 'Sábado'),
                        (DateTime.sunday, 'Domingo'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            itemHeight: null,
                            value:
                                fixedWeekdayRoutineIds[entry.$1] ?? '__rest__',
                            decoration: InputDecoration(
                              labelText: entry.$2,
                            ),
                            items: [
                              const DropdownMenuItem<String>(
                                value: '__rest__',
                                child: Text('Descanso'),
                              ),
                              ...routineIds.map(
                                (routineId) => DropdownMenuItem<String>(
                                  value: routineId,
                                  child: Text(
                                    byId[routineId]?.name ??
                                        'Rutina eliminada', maxLines: 1, overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (routineId) =>
                                setDialogState(() {
                              final next = Map<int, String>.from(
                                fixedWeekdayRoutineIds,
                              );
                              if (routineId == null ||
                                  routineId == '__rest__') {
                                next.remove(entry.$1);
                              } else {
                                next[entry.$1] = routineId;
                              }
                              fixedWeekdayRoutineIds = next;
                              targetSessionsPerWeek = next.length;
                            }),
                          ),
                        ),
                      TextButton.icon(
                        onPressed: routineIds.isEmpty
                            ? null
                            : useRoutineSchedulesForFixedWeek,
                        icon: const Icon(Icons.download_outlined),
                        label: const Text(
                          'Usar la programación opcional de mis rutinas',
                        ),
                      ),
                      const SizedBox(height: 8),
                      _EditorFrequencySummary(
                        sessions: fixedWeekdayRoutineIds.length,
                        text: fixedWeekdayRoutineIds.isEmpty
                            ? 'Asigna al menos una rutina a un día.'
                            : '${fixedWeekdayRoutineIds.length} ${fixedWeekdayRoutineIds.length == 1 ? 'sesión' : 'sesiones'} por semana · calculado desde tu semana fija',
                      ),
                    ] else ...[
                      Text(
                        'Horario flexible',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Elige cuántas sesiones quieres completar sin días obligatorios.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<int>(
                        isExpanded: true,
                        itemHeight: null,
                        value: targetSessionsPerWeek.clamp(1, 7).toInt(),
                        decoration: const InputDecoration(
                          labelText: 'Sesiones por semana',
                        ),
                        items: List.generate(
                          7,
                          (index) => DropdownMenuItem(
                            value: index + 1,
                            child: Text(
                              '${index + 1} ${index == 0 ? 'sesión' : 'sesiones'} / semana', maxLines: 1, overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        onChanged: (value) {
                          if (value == null) return;
                          setDialogState(() {
                            targetSessionsPerWeek = value;
                          });
                        },
                      ),
                    ],
                    if (scheduleMode != ProgramScheduleMode.fixed) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<ProgramSequencePolicy>(
                        isExpanded: true,
                        itemHeight: null,
                        key: const ValueKey('program_sequence_policy'),
                        value: sequencePolicy,
                        decoration: const InputDecoration(labelText: 'Secuencia'),
                        items: const [
                          DropdownMenuItem(value: ProgramSequencePolicy.rolling,
                            child: Text('Rotación por sesiones', maxLines: 1, overflow: TextOverflow.ellipsis)),
                          DropdownMenuItem(value: ProgramSequencePolicy.weekly,
                            child: Text('Repetir cada semana', maxLines: 1, overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: (value) {
                          if (value != null) setDialogState(() => sequencePolicy = value);
                        },
                      ),
                      const SizedBox(height: 4),
                      Text(repeats
                        ? 'Cada semana vuelve a la primera posición.'
                        : 'La próxima semana continúa donde terminaste.',
                        style: Theme.of(context).textTheme.bodySmall),
                    ],
                    const SizedBox(height: 12),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Semana $currentWeek de descarga'),
                      subtitle: const Text(
                        'Opcional y manual. No cambia la identidad de las rutinas.',
                      ),
                      value: deloadWeeks.contains(currentWeek),
                      onChanged: (enabled) {
                        setDialogState(() {
                          final next = Set<int>.from(deloadWeeks);
                          if (enabled) {
                            next.add(currentWeek);
                          } else {
                            next.remove(currentWeek);
                          }
                          deloadWeeks = next;
                        });
                      },
                    ),
                    if (repeats && weeklySlots.isNotEmpty) ...[
                      const Divider(),
                      Text('Secuencia semanal', style: Theme.of(context).textTheme.titleMedium),
                      const Text('Puedes utilizar una misma rutina en varias posiciones.'),
                      for (var i = 0; i < weeklySlots.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            itemHeight: null,
                            key: ValueKey('weekly_slot_$i:${weeklySlots[i]}'),
                            value: weeklySlots[i],
                            decoration: InputDecoration(labelText: 'Sesión ${i + 1}'),
                            items: [
                              for (final id in routineIds)
                                DropdownMenuItem(value: id,
                                  child: Text(byId[id]?.name ?? 'Rutina no disponible', maxLines: 1, overflow: TextOverflow.ellipsis)),
                            ],
                            onChanged: (value) {
                              if (value != null) setDialogState(() {
                                weeklySlots = List<String>.from(weeklySlots)..[i] = value;
                              });
                            },
                          ),
                        ),
                    ],
                    if (scheduleMode != ProgramScheduleMode.fixed && routineIds.isNotEmpty && slotCount > 0) ...[
                      const SizedBox(height: 12),
                      Text('Vista previa de la secuencia · dos semanas', style: Theme.of(context).textTheme.titleSmall),
                      for (var week = 0; week < preview.length; week++)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: PremiumCard(padding:ui.compactCardInsets,child:Column(
                            crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                              Text('Semana ${week+1}',style:AppTypography.headlineSmall),
                              for(final (i,id) in preview[week].indexed)
                                Padding(padding:EdgeInsets.only(top:ui.itemGap/2),child:Row(children:[
                                  Text(scheduleMode==ProgramScheduleMode.continuous && i<trainingWeekdays.length
                                    ? const ['Lun','Mar','Mié','Jue','Vie','Sáb','Dom'][(trainingWeekdays.toList()..sort())[i]-1]
                                    : 'Sesión ${i+1}',style:AppTypography.bodySmall),
                                  SizedBox(width:ui.itemGap),
                                  Expanded(child:Text(byId[id]?.name??'Rutina')),
                                ])),
                            ])),
                        ),
                      if (existing != null)
                        const Text('Los cambios se aplican a sesiones futuras; se conserva tu historial.'),
                    ],
                      ],
                      if (error != null) Padding(padding: EdgeInsets.only(top: ui.itemGap),
                        child: Text(error!, style: AppTypography.bodySmall.copyWith(color: AppColors.of(context).error))),
                    ],
                  )),
                )),
                SafeArea(top: false, child: Padding(padding: ui.pageInsets(top: ui.itemGap,bottom: ui.itemGap),
                  child: AdaptiveActionRow(children: [
                    OutlinedButton(onPressed: saving ? null : () {
                      MobileKeyboard.dismiss();
                      if (step == 0) { requestClose(); } else { setDialogState(() => step--); }
                    }, child: Text(step == 0 ? 'Cancelar' : 'Atrás')),
                    FilledButton(
                      onPressed: saving || (step == 1 && routineIds.isEmpty) ||
                          (step == 2 && (!scheduleIsValid || routineIds.isEmpty)) ? null : () {
                        if (step < 2) { MobileKeyboard.dismiss(); setDialogState(() => step++); }
                        else { submit(); }
                      },
                      child: Text(saving ? 'Guardando…' : step < 2 ? 'Continuar' :
                          existing == null ? 'Crear programa' : 'Guardar'),
                    ),
                  ]),
                )),
              ]),
            ),
          );
        },
      ));
    try {
      await Navigator.of(context).push(route);
      await route.completed;
    } finally {
      name.dispose();
      notes.dispose();
    }
  }

  static Future<String?> _activationChoice(BuildContext context, TrainingProgram? current,
      {bool allowDraft = false}) async {
    if (current == null) {
      if (!allowDraft) return 'activate';
      return showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
        title:const Text('¿Cuándo quieres empezar?'),
        content:const Text('Activa ahora o guarda sin activar para comenzar otro día, por ejemplo el próximo lunes.'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
          TextButton(onPressed:()=>Navigator.pop(ctx,'draft'),child:const Text('Guardar sin activar')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,'activate'),child:const Text('Activar'))],
      ));
    }
    return showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      scrollable: true,
      title: const Text('Ya tienes un programa activo'),
      content: Text('${current.name} · Semana ${current.weekAt(DateTime.now())}/${current.durationWeeks} · '
          '${current.completions.length} sesiones completadas. Si continúas, se suspenderá conservando el progreso.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        if (allowDraft) TextButton(onPressed: () => Navigator.pop(ctx, 'draft'), child: const Text('Crear sin activar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'activate'), child: const Text('Suspender anterior y activar')),
      ],
    ));
  }

  static Future<void> _activateProgram(BuildContext context, WidgetRef ref, TrainingProgram program) async {
    final current = ref.read(activeTrainingProgramProvider);
    if (current?.id == program.id) return;
    final choice = await _activationChoice(context,current);
    if (choice != 'activate' || !context.mounted) return;
    try {
      final credits=program.adaptation==null&&program.completions.isEmpty
        ? await ProgramStartCreditsSheet.show(context,ref,program.routineIds,
            {for(final r in ref.read(routineListProvider))r.id:r.name}) : const <ProgramStartCredit>[];
      if(credits==null||!context.mounted)return;
      await ref.read(trainingProgramListProvider.notifier).resume(program.id, confirmedActiveId: current?.id,initialCredits:credits);
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No se pudo cambiar de programa. Finaliza el entrenamiento activo o confirma de nuevo.')));
    }
  }

  static Future<void> _openPlanning(BuildContext context, WidgetRef ref) async {
    final selected = await AdaptivePlanningSheet.show(context);
    if (selected == null || !context.mounted) return;
    for (final routine in ref.read(routineListProvider)) {
      if (routine.id == selected.routineId) {
        await WorkoutLauncher.launch(context, ref, routine, occurrenceId: selected.occurrenceId);
        return;
      }
    }
  }

  static Future<void> _useTemplate(BuildContext context, WidgetRef ref, TrainingProgram program) async {
    final names = {for(final r in ref.read(routineListProvider)) r.id:r.name};
    final confirmed = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      scrollable:true,title:Text(program.name),
      content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('${program.durationWeeks} semanas · ${program.scheduleMode.label}'),
        for(final id in program.routineIds) Text(names[id] ?? 'Rutina no disponible'),
        const Text('Se crea un programa sin activar, independiente de tu historial.'),
      ]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Usar plantilla'))],
    ));
    if(confirmed!=true || !context.mounted)return;
    try {
      final result=await ref.read(trainingProgramListProvider.notifier).createFromTemplate(program.id);
      if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content:Text(result==null?'La plantilla ya no existe.':'Programa creado sin activar.')));
    } catch (_) {
      if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo crear el programa.')));
    }
  }

  static Future<void> _changeProgramPause(BuildContext context, WidgetRef ref,
      String id, bool pause) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(pause ? 'Pausar programa' : 'Reanudar programa'),
      content: const Text('Tu historial y progreso se conservan.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('Confirmar'))],
    ));
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(trainingProgramListProvider.notifier).adaptActive((p,r,n) {
        if (p.id != id) throw StateError('El programa activo cambió.');
        return pause ? ProgramAdaptationPolicy.pause(p,r,n) : ProgramAdaptationPolicy.resume(p,n);
      });
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo cambiar la pausa.')));
    }
  }

  static Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    TrainingProgram program,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar plan'),
        content: Text(
          'Se eliminará “${program.name}”. Sus rutinas y entrenamientos históricos se conservan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await ref
          .read(trainingProgramListProvider.notifier)
          .delete(program.id);
    }
  }
}

class _ProgramCard extends StatelessWidget {
  const _ProgramCard({
    required this.now, required this.program, required this.routineById,
    required this.insights, required this.onActivate, required this.onPlanning,
    required this.onEdit, required this.onDuplicate, required this.onSaveTemplate,
    required this.onUseTemplate, required this.onPause, required this.onResume,
    required this.onDelete,
  });
  final DateTime now;
  final TrainingProgram program;
  final Map<String,Routine> routineById;
  final ProgramPlanInsights insights;
  final VoidCallback onActivate, onEdit, onDuplicate, onDelete;
  final VoidCallback? onPlanning, onSaveTemplate, onUseTemplate, onPause, onResume;

  @override
  Widget build(BuildContext context) {
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    final week=program.weekAt(now);
    final finished=!program.isTemplate && week>program.durationWeeks &&
        (program.completions.isNotEmpty || program.adaptation != null);
    final paused=program.adaptation?.programPausedAt(now)==true;
    final status=program.isTemplate?'Plantilla':finished?'Finalizado':
        program.isActive?(paused?'En pausa':'Activo'):paused?'Suspendido':'Inactivo';
    PopupMenuItem<String> item(String value,String label,IconData icon,{bool destructive=false}) =>
      PopupMenuItem(value:value,child:AppMenuLabel(icon:icon,label:label,destructive:destructive));
    return PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[
        Icon(program.isActive?Icons.play_circle_outline:Icons.layers_outlined,
          color:program.isActive?colors.primary:colors.textSecondary),
        SizedBox(width:ui.itemGap),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(_friendlyProgramName(program.name),style:AppTypography.headlineMedium),
          Text(status,style:AppTypography.bodySmall.copyWith(color:program.isActive?colors.primary:colors.textSecondary)),
        ])),
        AppContextMenu<String>(tooltip:'Opciones de ${program.name}',
          onSelected:(value){
            if(value=='activate')onActivate();
            if(value=='edit')onEdit();
            if(value=='duplicate')onDuplicate();
            if(value=='template')onSaveTemplate?.call();
            if(value=='pause')onPause?.call();
            if(value=='resume')onResume?.call();
            if(value=='delete')onDelete();
          },
          itemBuilder:(_)=>[
            if(!program.isTemplate&&!program.isActive&&!finished)
              item('activate',paused||program.completions.isNotEmpty?'Reanudar programa':'Activar programa',Icons.play_arrow),
            if(onPause!=null&&!finished)item('pause','Pausar programa',Icons.pause),
            if(onResume!=null&&program.isActive&&!finished)item('resume','Reanudar programa',Icons.play_arrow),
            if(program.isTemplate)item('edit','Editar programa',Icons.edit_outlined),
            if(!program.isTemplate)item('duplicate','Duplicar programa',Icons.copy_outlined),
            if(onSaveTemplate!=null)item('template','Guardar como plantilla',Icons.bookmark_add_outlined),
            item('delete','Eliminar',Icons.delete_outline,destructive:true),
          ]),
      ]),
      Text('${program.scheduleMode.label} · ${insights.targetSessionsPerWeek} sesiones/sem · ${program.routineIds.length} rutinas',
        style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
      if(!program.isTemplate)...[
        SizedBox(height:ui.itemGap),
        Text('Semana ${week.clamp(1,program.durationWeeks)}/${program.durationWeeks} · ${program.completions.length} completadas',
          style:AppTypography.bodyMedium),
        SizedBox(height:AppSpacing.xs),
        LinearProgressIndicator(value:(week/program.durationWeeks).clamp(0.0,1.0).toDouble()),
        SizedBox(height:AppSpacing.xs),
        Text('Fin estimado: ${insights.estimatedEndDate.day}/${insights.estimatedEndDate.month}',
          style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
        if(onPlanning!=null) ListTile(contentPadding:EdgeInsets.zero,
          leading:Icon(Icons.calendar_month_outlined,color:colors.primary),
          title:const Text('Planificación'),
          subtitle:Text('${insights.completedThisWeek}/${insights.plannedThisWeek} sesiones'),
          trailing:const Icon(Icons.chevron_right),onTap:onPlanning),
      ],
      ExpansionTile(tilePadding:EdgeInsets.zero, title:const Text('Rotación del programa'),
        shape: const Border(), collapsedShape: const Border(),
        children:[
          for(final (index,id) in program.routineIds.indexed)
            ListTile(contentPadding:EdgeInsets.zero,
              leading:Text('${index+1}',style:AppTypography.labelLarge.copyWith(color:colors.primary)),
              title:Text(routineById[id]?.name??'Rutina no disponible'),
              trailing: routineById.containsKey(id) ? const Icon(Icons.chevron_right) : null,
              onTap: routineById.containsKey(id) ? () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => RoutineOverviewPage(routineId: id)),
              ) : null),
        ]),
      if(_friendlyProgramNote(program.notes).isNotEmpty)
        Text(_friendlyProgramNote(program.notes),style:AppTypography.bodySmall),
      if(onUseTemplate!=null) FilledButton(onPressed:onUseTemplate,child:const Text('Ver plantilla'))
      else OutlinedButton(onPressed:onEdit,child:const Text('Editar programa')),
    ]));
  }
}

class _EditorFrequencySummary extends StatelessWidget {
  const _EditorFrequencySummary({
    required this.sessions,
    required this.text,
  });

  final int sessions;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.24),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.repeat_rounded,
            size: 20,
            color: colors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              sessions <= 0 ? text : 'Frecuencia: $text',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyPrograms extends StatelessWidget {
  const _EmptyPrograms({required this.hasRoutines});

  final bool hasRoutines;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.layers_outlined, size: 56),
            const SizedBox(height: 14),
            Text(
              'Todavía no tienes un plan de entrenamiento',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              hasRoutines
                  ? 'Crea una rotación usando tus rutinas existentes y elige los días en que entrenas.'
                  : 'Crea un programa y añade tus rutinas sin salir del editor.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
