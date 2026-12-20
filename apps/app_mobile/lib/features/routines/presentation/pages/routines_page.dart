import 'package:gym_tracker/features/workout/presentation/widgets/gym_context_sheet.dart';
import 'package:core/features/programs/application/program_catalog.dart';
import 'package:gym_tracker/features/routines/presentation/pages/add_program_routines_page.dart';
import 'package:gym_tracker/features/routines/presentation/pages/routine_overview_page.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/app_menu_label.dart';
import 'dart:async';
import 'package:uuid/uuid.dart';
import 'package:gym_tracker/features/tools/presentation/training_tools_page.dart';
import 'package:core/features/programs/application/training_day_decision.dart';
import 'package:core/features/programs/application/program_plan_insights.dart';
import 'package:core/features/programs/application/program_week_plan.dart';
import 'package:gym_tracker/features/programs/presentation/widgets/adaptive_planning_sheet.dart';
import 'package:core/features/programs/application/program_rotation_coordinator.dart';
import 'package:gym_tracker/features/exercises/presentation/pages/exercise_library_page.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/features/routines/application/routine_muscle_summary.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/programs/application/program_routine_order_policy.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/action_navigation_group.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/features/routines/presentation/pages/create_routine_page.dart';
import 'package:gym_tracker/features/routines/presentation/pages/routine_templates_page.dart';
import 'package:gym_tracker/features/routines/presentation/widgets/quick_training_plan_sheet.dart';
import 'package:gym_tracker/features/programs/presentation/pages/training_programs_page.dart';
import 'package:gym_tracker/features/workout/application/workout_launcher.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:gym_tracker/features/routines/presentation/widgets/next_training_session_hero.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:gym_tracker/features/routines/application/routine_card_evidence.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';

class RoutinesPage extends ConsumerStatefulWidget {
  const RoutinesPage({super.key});

  @override
  ConsumerState<RoutinesPage> createState() => _RoutinesPageState();
}

class _RoutinesPageState extends ConsumerState<RoutinesPage> with WidgetsBindingObserver {
  Timer? _clockTimer;
  bool _routineActionBusy=false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleClock();
  }

  void _scheduleClock() {
    _clockTimer?.cancel();
    final now = DateTime.now();
    final nextMinute = DateTime(now.year, now.month, now.day, now.hour, now.minute + 1);
    _clockTimer = Timer(nextMinute.difference(now), () {
      if (!mounted) return;
      ref.invalidate(trainingDayClockProvider);
      _scheduleClock();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(trainingDayClockProvider);
      _scheduleClock();
    } else {
      _clockTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ref = this.ref;
    final routines = ref.watch(routineListProvider);
    final exercises = ref.watch(exerciseListProvider);
    final exerciseMap = {
      for (final exercise in exercises) exercise.id: exercise,
    };
    final activeProgram = ref.watch(activeTrainingProgramProvider);
    final nextProgramSession = ref.watch(nextProgramSessionProvider);
    final legacyTodaySession = ref.watch(legacyTodaySessionProvider);
    final workoutActive = ref.watch(
      activeWorkoutProvider.select((state) => state.isActive),
    );
    final history = ref.watch(workoutHistoryProvider);
    final now = ref.watch(trainingDayClockProvider);
    final reconciledProgram=activeProgram==null?null:ProgramRotationCoordinator.reconcile(activeProgram,history);
    final plan = reconciledProgram == null ? null : ProgramWeekPlan.calculate(
      program: reconciledProgram, routines: routines, now: now);
    final day = TrainingDayDecision.resolve(
      now: now,
      active: workoutActive ? ref.watch(activeWorkoutProvider).session : null,
      history: history,
      next: nextProgramSession?.routine,
      mode: nextProgramSession?.program.scheduleMode,
      scheduledDate: nextProgramSession?.scheduledDate,
      isTrainingDay: nextProgramSession?.isTrainingDay ?? false,
      legacyToday: legacyTodaySession?.routine,
      hasProgram: activeProgram != null, programPaused: plan?.isPaused ?? false,
      goalReached: plan?.goalReached ?? false,
      programFinalized: activeProgram != null && activeProgram.durationWeeks > 0 &&
          activeProgram.weekAt(now) > activeProgram.durationWeeks,
    );
    final ui = AppUiTokens.of(context);
    final programs=ref.watch(trainingProgramListProvider);
    final visibleRoutines=ProgramCatalog.visibleRoutines(routines,programs,activeProgram);
    final hasOthers=programs.any((p)=>!p.isTemplate&&p.id!=activeProgram?.id) ||
      (activeProgram!=null&&ProgramCatalog.independentRoutines(routines,programs).isNotEmpty);
    final featuredRoutineId = day.featuredRoutineId;
    final eligibleRoutines = visibleRoutines;
    final following = reconciledProgram == null ? null : ProgramWeekPlan.following(
      program: reconciledProgram,
      routines: routines, now: now,
      afterOccurrenceId: day.kind == TrainingDayKind.ready
          ? (nextProgramSession?.occurrenceId ?? plan?.nextSuggestion?.occurrenceId)
          : null,
    );
    List<String> musclesFor(Routine routine) =>
        RoutineMuscleSummary.primaryLabels(routine, exerciseMap);
    // A single pass over history replaces repeated per-card calculations.
    final usageByRoutine = RoutineCardEvidence.fromHistory(
      history, asOf: now, routines: routines,
    );

    void createRoutine() {
      if(activeProgram!=null){AddProgramRoutinesPage.show(context,ref,activeProgram);return;}
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CreateRoutinePage()),
      );
    }

    if (routines.isEmpty && activeProgram == null && !workoutActive && history.isEmpty && ref.watch(trainingProgramListProvider).where((p)=>!p.isTemplate).isEmpty) {
      return Scaffold(body:SafeArea(bottom:false,child:ListView(
        padding:ui.pageInsets(top:ui.itemGap,bottom:ui.sectionGap),
        children:[_EmptyState(onCreate:createRoutine,
          onProgram:()=>QuickTrainingPlanSheet.show(context,ref),
          onTemplates:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const RoutineTemplatesPage()))),
          SizedBox(height:ui.itemGap),
          _freeSessionAction(context,ref),
        ],
      )));
    }
    return Scaffold(
      // The bottom dock already identifies Entrenar.
      body: SafeArea(
        bottom: false,
        child: ListView.builder(
              padding: ui.pageInsets(top: AppSpacing.sm, bottom: ui.sectionGap),
              itemCount: 1 + eligibleRoutines.length + (hasOthers?1:0),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NextTrainingSessionHero(
                        routines: routines,
                        historyByRoutine: usageByRoutine,
                        musclesFor: musclesFor,
                        decision: day,
                      ),
                      SizedBox(height: ui.itemGap),
                      _ProgramOrganizerCard(routines: routines,
                        onPlanning: () => _showWeeklyPlan(context, ref)),
                      if(activeProgram==null)Padding(padding:EdgeInsets.only(top:ui.itemGap),child:OutlinedButton.icon(
                        onPressed:(){if(hasOthers){Navigator.push(context,MaterialPageRoute(builder:(_)=>const TrainingProgramsPage()));}else{QuickTrainingPlanSheet.show(context,ref);}},
                        icon:const Icon(Icons.layers_outlined),label:Text(hasOthers?'Elegir programa':'Crear programa'))),
                      SizedBox(height: ui.itemGap),
                      Builder(builder: (context) {
                        final links = [
                          _TrainingQuickLink(
                            key: const ValueKey('train_open_manage'),
                            label: 'Programas', icon: Icons.layers_outlined,
                            onTap: () => _showTrainingManagement(context),
                          ),
                          _TrainingQuickLink(
                            key: const ValueKey('train_open_gyms'),
                            label: 'Gimnasios', icon: Icons.location_on_outlined,
                            onTap: () => Navigator.push(context, MaterialPageRoute(
                                builder: (_) => const GymProfilesPage())),
                          ),
                          _TrainingQuickLink(
                            key: const ValueKey('train_open_library'),
                            label: 'Biblioteca de ejercicios', icon: Icons.fitness_center_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(
                                builder: (_) => const ExerciseLibraryPage())),
                          ),
                          _TrainingQuickLink(
                            key: const ValueKey('train_open_tools'),
                            label: 'Herramientas', icon: Icons.build_outlined,
                            onTap: () => TrainingToolsPage.show(context),
                          ),
                        ];
                        return PremiumCard(
                          padding: const EdgeInsets.all(AppSpacing.xs),
                          child:LayoutBuilder(builder:(context,constraints){
                            final scale=MediaQuery.textScalerOf(context).scale(14)/14;
                            final columns=scale>1.5||constraints.maxWidth<220?1:
                                constraints.maxWidth<344?2:4;
                            final gap=ui.itemGap/2;
                            final width=(constraints.maxWidth-(columns-1)*gap)/columns;
                            return Wrap(spacing:gap,runSpacing:gap,children:[
                              for(final link in links) SizedBox(width:width,child:link),
                            ]);
                          }),
                        );
                      }),
                      SizedBox(height: ui.itemGap),
                      _freeSessionAction(context,ref),
                      SizedBox(height: ui.sectionGap),
                      Row(
                        children: [
                          Expanded(
                            child: Text(activeProgram==null?'Mis rutinas':'Rutinas del programa', style: AppTypography.headlineSmall),
                          ),
                          if (activeProgram!=null || visibleRoutines.isNotEmpty)
                            TextButton.icon(
                              onPressed: createRoutine,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: Text(activeProgram==null?'Nueva':'Añadir'),
                            ),
                        ],
                      ),
                      if(visibleRoutines.isEmpty && activeProgram==null)
                        OutlinedButton.icon(onPressed:createRoutine,icon:const Icon(Icons.add),label:const Text('Crear rutina independiente')),
                      SizedBox(height: ui.itemGap),
                    ],
                  );
                }
                if(hasOthers&&index==eligibleRoutines.length+1){
                  return PremiumCard(padding:ui.compactCardInsets,child:ListTile(
                    contentPadding:EdgeInsets.zero,leading:Icon(Icons.folder_open,color:AppColors.of(context).primary),
                    title:const Text('Otros programas y rutinas'),
                    trailing:const Icon(Icons.chevron_right),
                    onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const TrainingProgramsPage())),
                  ));
                }

                final routine = eligibleRoutines[index - 1];
                final muscleGroups = musclesFor(routine);
                return Padding(
                  padding: EdgeInsets.only(bottom: ui.itemGap),
                  child: _RoutineCard(
                    key: ValueKey('train_routine_${routine.id}'),
                    routine: routine,
                    muscleGroups: muscleGroups,
                    allowStart: !workoutActive && routine.id != featuredRoutineId,
                    status: [if (routine.id == featuredRoutineId) 'Hoy', if (routine.id == following?.routineId) (following?.occurrenceId == null ? 'Siguiente (prevista)' : 'Siguiente')].join(' · '),
                    evidence: usageByRoutine[routine.id],
                    onStart: () => _startRoutine(context, ref, routine, day),
                    onEdit: () => _viewRoutine(context, routine),
                    menu: _routineMenu(context, ref, routine),

                  ),
                );
              },
        ),
      ),
    );
  }

  Widget _freeSessionAction(BuildContext context,WidgetRef ref)=>OutlinedButton.icon(
    key:const ValueKey('train_open_free_session'),
    onPressed:()=>WorkoutLauncher.launchFree(context,ref),
    icon:const Icon(Icons.playlist_add_outlined),
    label:const Text('Sesión libre'));

  Future<void> _startRoutine(BuildContext context, WidgetRef ref, Routine routine,
      TrainingDayDecision day) async {
    if (day.kind == TrainingDayKind.completed || day.kind == TrainingDayKind.rest) {
      final confirmed = await showDialog<bool>(context: context,
        builder: (ctx) => AlertDialog(
          title: Text(day.kind == TrainingDayKind.completed
              ? 'Ya entrenaste hoy' : 'Día de descanso'),
          content: const Text('¿Quieres iniciar otro entrenamiento por decisión propia?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Entrenar de todos modos')),
          ],
        ));
      if (confirmed != true || !context.mounted) return;
    }
    if (day.kind == TrainingDayKind.completed || day.kind == TrainingDayKind.rest) {
      await WorkoutLauncher.launch(context, ref, routine, independent: true);
    } else {
      await WorkoutLauncher.launch(context, ref, routine);
    }
  }

  Widget _routineMenu(BuildContext context, WidgetRef ref, Routine routine, {bool completed = false}) {
    PopupMenuItem<String> item(String value, String label, IconData icon,
        {bool destructive = false}) => PopupMenuItem<String>(
      value: value,
      child: AppMenuLabel(icon: icon, label: label, destructive: destructive),
    );

    final program = ref.watch(activeTrainingProgramProvider);
    final linked = program?.routineIds.contains(routine.id) ?? false;
    final isLinked = ref.watch(trainingProgramListProvider).any(
      (p) => ProgramRoutineOrderPolicy.referencesRoutine(p, routine.id));
    return AppContextMenu<String>(
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        fixedSize: const Size(48, 48),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      tooltip: 'Opciones de ${routine.name}',
      onSelected: (action) {
        switch (action) {
          case 'view': _viewRoutine(context, routine); break;
          case 'gym_visit': WorkoutLauncher.launch(context,ref,routine,chooseGym:true); break;
          case 'edit':
            _openRoutineEditor(context, ref, routine);
            break;
          case 'remove': _changeCatalog(context, ref, routine, remove: true); break;
          case 'position': _changeCatalog(context, ref, routine, remove: false); break;
          case 'notes': _editRoutineNotes(context, ref, routine); break;
          case 'independent': _startRoutine(context, ref, routine, const TrainingDayDecision(TrainingDayKind.completed)); break;
          case 'duplicate': _duplicateRoutine(context, ref, routine); break;
          case 'delete': _confirmDelete(context, ref, routine); break;
        }
      },
      itemBuilder: (_) => [
        item('view', 'Ver rutina', Icons.visibility_outlined),
        if(!completed&&!ref.watch(activeWorkoutProvider).isActive) item('gym_visit','Elegir gimnasio para esta sesión',Icons.location_on_outlined),
        item('edit', completed ? 'Editar rutina' : 'Editar', Icons.edit_outlined),
        item('notes', completed ? 'Nota de rutina' : 'Nota', Icons.sticky_note_2_outlined),
        if (completed) item('independent', 'Entrenar independiente', Icons.play_circle_outline),
        item('duplicate', 'Duplicar', Icons.copy_outlined),
        if (linked) item('position', 'Cambiar posición', Icons.swap_vert),
        const PopupMenuDivider(height: 1),
        if (linked) item('remove', 'Quitar del programa', Icons.link_off),
        if (!isLinked) item('delete', 'Eliminar', Icons.delete_outline, destructive: true),
      ],
    );
  }

  Future<void> _showTrainingManagement(
    BuildContext context,
  ) async {
    final destination = await BottomActionSheet.show<String>(
      context: context,
      title: 'Programas',
      closeTooltip: 'Cerrar gestión',
      contentBuilder: (ctx) => ActionNavigationGroup(children: [
        ActionNavigationTile(
          key: const ValueKey('train_manage_programs'),
          icon: Icons.tune_rounded,
          title: 'Administrar programas',
          subtitle: 'Editar, activar y organizar programas',
          onTap: () => Navigator.pop(ctx, 'programs'),
        ),
        ActionNavigationTile(
          key: const ValueKey('train_manage_templates'),
          icon: Icons.layers_outlined,
          title: 'Plantillas',
          subtitle: 'Explorar programas y rutinas',
          onTap: () => Navigator.pop(ctx, 'templates'),
        ),
      ]),
    );
    if (!context.mounted) return;
    switch (destination) {
      case 'programs':
        Navigator.push(context, MaterialPageRoute(
          builder: (_) => const TrainingProgramsPage()));
        break;
      case 'templates':
        Navigator.push(context, MaterialPageRoute(
          builder: (_) => const RoutineTemplatesPage()));
        break;
    }
  }

  Future<void> _editRoutineNotes(BuildContext context,WidgetRef ref,Routine routine) async {
    if(_routineActionBusy)return;
    _routineActionBusy=true;
    try{
      final latest=ref.read(routineListProvider).where((r)=>r.id==routine.id).firstOrNull;
      if(latest==null)return;
      final result=await BottomActionSheet.open<String>(context:context,showClose:true,confirmDiscard:true,
        builder:(_)=>_RoutineNoteEditor(routine:latest));
      if(result==null||!context.mounted)return;
      await ref.read(routineListProvider.notifier).updateRoutineNotes(routine.id,result);
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Nota guardada.')));
    }catch(_){
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo guardar la nota.')));
    }finally{_routineActionBusy=false;}
  }

  void _viewRoutine(BuildContext context, Routine routine) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => RoutineOverviewPage(routineId: routine.id)));
  }

  Future<void> _openRoutineEditor(BuildContext context, WidgetRef ref, Routine routine) async {
    if (ref.read(activeWorkoutProvider).isActive) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Finaliza o descarta el entrenamiento antes de editar rutinas.')));
      return;
    }
    final latest = ref.read(routineListProvider).where((r) => r.id == routine.id).firstOrNull;
    if (latest == null) return;
    final linked = ref.read(trainingProgramListProvider).where(
      (p) => ProgramRoutineOrderPolicy.referencesRoutine(p, routine.id)).toList();
    if (linked.length > 1) {
      final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Rutina compartida'),
        content: Text('Los cambios se aplicarán a: ${linked.map((p) => p.name).join(', ')}. Puedes duplicar la rutina para editarla por separado.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Editar'))]));
      if (confirmed != true || !context.mounted) return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => CreateRoutinePage(editingRoutine: latest)));
  }

  Future<void> _changeCatalog(BuildContext context, WidgetRef ref, Routine routine,
      {required bool remove}) async {
    if (_routineActionBusy) return;
    final program = ref.read(activeTrainingProgramProvider);
    if (program == null || !program.routineIds.contains(routine.id)) return;
    if (ref.read(activeWorkoutProvider).isActive) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Finaliza el entrenamiento antes de cambiar el programa.')));
      return;
    }
    _routineActionBusy = true;
    try {
      final ids = List<String>.from(program.routineIds);
      if (remove) {
        if (ids.length == 1) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Añade otra rutina antes de retirar la última.')));
          return;
        }
        if (program.fixedWeekdayRoutineIds.containsValue(routine.id) ||
            program.repeatsWeekly && program.weeklySequence.contains(routine.id)) {
          final edit = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
            title: const Text('Rutina asignada'),
            content: const Text('Primero debes reasignar sus días o posiciones semanales para conservar la planificación.'),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Revisar programa'))]));
          if (edit == true && context.mounted) await TrainingProgramsPage.addRoutines(context, ref, program);
          return;
        }
        final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
          title: Text('Quitar “${routine.name}”'),
          content: const Text('La rutina y su historial se conservan. Si había sesiones pendientes de esta rutina, se reconstruirán las posiciones futuras del programa.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Quitar'))]));
        if (confirm != true || !context.mounted) return;
        ids.remove(routine.id);
      } else {
        final index = await showDialog<int>(context: context, builder: (ctx) => SimpleDialog(
          title: const Text('Nueva posición'),
          children: [
            for (var i = 0; i < ids.length; i++)
              SimpleDialogOption(onPressed: () => Navigator.pop(ctx, i),
                child: Text('Posición ${i + 1}${ids[i] == routine.id ? ' (actual)' : ''}')),
          ]));
        if (index == null || !context.mounted || index == ids.indexOf(routine.id)) return;
        ids.remove(routine.id); ids.insert(index, routine.id);
      }
      await ref.read(trainingProgramListProvider.notifier).editActiveRoutineCatalog(
        programId: program.id, expectedIds: program.routineIds, ids: ids);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(remove ? 'Rutina retirada; su historial se conserva.' : 'Orden actualizado. Las sesiones ya planificadas se conservan.')));
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo modificar el programa. Revisa la planificación.')));
    } finally { _routineActionBusy = false; }
  }

  Future<void> _duplicateRoutine(BuildContext context,WidgetRef ref,Routine routine) async {
    if(_routineActionBusy)return;
    _routineActionBusy=true;
    try{
      final program = ref.read(activeTrainingProgramProvider);
      var destination = 'independent';
      if (program != null && program.routineIds.contains(routine.id)) {
        final choice = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
          title: const Text('Duplicar rutina'),
          content: const Text('La copia tendrá su propia configuración. El historial original se conserva.'),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            TextButton(onPressed: () => Navigator.pop(ctx, 'independent'), child: const Text('Independiente')),
            FilledButton(onPressed: ref.read(activeWorkoutProvider).isActive ? null : () => Navigator.pop(ctx, 'program'), child: Text('En ${program.name}'))]));
        if (choice == null || !context.mounted) return;
        destination = choice;
      }
      if (destination == 'program' && program != null) {
        final latest = ref.read(routineListProvider).where((r) => r.id == routine.id).firstOrNull;
        if (latest == null) return;
        final copy = latest.copyWith(id: const Uuid().v4(), name: '${latest.name} (copia)', createdAt: DateTime.now());
        await ref.read(trainingProgramListProvider.notifier).appendRoutinesToActiveProgram(
          programId: program.id, existingIds: const [], drafts: [copy]);
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copia añadida a ${program.name}.')));
      } else {
        final copy=await ref.read(routineListProvider.notifier).duplicateRoutine(routine.id);
        if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Se creó “${copy.name}” como rutina independiente.')));
      }
    }catch(_){
      if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo duplicar la rutina.')));
    }finally{_routineActionBusy=false;}
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Routine routine,
  ) async {
    if(_routineActionBusy)return;
    _routineActionBusy=true;
    try{
    final linked = ref.read(trainingProgramListProvider)
        .where((program) => ProgramRoutineOrderPolicy.referencesRoutine(program,routine.id)).toList();
    if (linked.isNotEmpty) {
      await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(
        scrollable:true,title:const Text('Rutina vinculada'),
        content:Text('Retírala primero de los siguientes programas o plantillas: ${linked.map((p)=>p.name).join(', ')}. Tu historial se conserva.'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Entendido'))],
      ));
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.of(context).surfaceHigh,
        title: const Text('Eliminar rutina'),
        content: Text(
          '¿Eliminar “${routine.name}”? Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Eliminar',
              style: TextStyle(color: AppColors.of(context).error),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      try {
        await ref.read(routineListProvider.notifier).deleteRoutine(routine.id);
      } catch (_) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo eliminar. Comprueba los programas vinculados.')));
      }
    }
    }finally{_routineActionBusy=false;}
  }

  Future<void> _showWeeklyPlan(
    BuildContext context,
    WidgetRef ref,
  ) async {
    const days = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];
    final rawPlan = ref.read(activeTrainingProgramProvider);
    final activePlan = rawPlan == null ? null : ProgramRotationCoordinator.reconcile(
        rawPlan, ref.read(workoutHistoryProvider));
    if (activePlan != null) {
      final selection = await AdaptivePlanningSheet.show(context);
      if (selection != null && context.mounted) {
        final latest = ref.read(routineListProvider);
        for (final routine in latest) {
          if (routine.id == selection.routineId) {
            await WorkoutLauncher.launch(context, ref, routine,
                occurrenceId: selection.occurrenceId);
            break;
          }
        }
      }
      return;
    }
    await Navigator.of(context).push<void>(MaterialPageRoute(builder:(sheetContext)=>Consumer(builder:(sheetContext,routeRef,_)=>Scaffold(
        appBar:AppBar(title:const Text('Planificación')),
        body:SafeArea(top:false,bottom:false,child:ListView(
          padding: SecondaryScreenInsets.scrollPadding(sheetContext,AppUiTokens.of(sheetContext).pageInsets()),
          children: [
            Text('Días opcionales de rutinas',style:AppTypography.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'Días opcionales cuando no hay un programa activo. Puedes mover tus rutinas.',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.of(context).textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            ...List.generate(7, (index) {
              final weekday = index + 1;
              final dayRoutines = ProgramCatalog.independentRoutines(routeRef.watch(routineListProvider),routeRef.watch(trainingProgramListProvider))
                  .where((routine) => routine.scheduledDays.contains(weekday))
                  .toList(growable: false);
              final today = DateTime.now().weekday == weekday;
              return Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: today
                      ? AppColors.of(context).primaryFaded
                      : AppColors.of(context).surface,
                  borderRadius: AppRadius.md_,
                  border: Border.all(
                    color: today
                        ? AppColors.of(context).primary.withValues(alpha: 0.4)
                        : AppColors.of(context).surfaceBorder,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 88,
                      child: Text(
                        days[index],
                        style: AppTypography.labelMedium.copyWith(
                          color: today
                              ? AppColors.of(context).primary
                              : AppColors.of(context).textSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: dayRoutines.isEmpty
                          ? Text(
                              'Descanso',
                              style: AppTypography.bodyMedium.copyWith(
                                color: AppColors.of(context).textDisabled,
                              ),
                            )
                          : Column(
                              children: dayRoutines
                                  .map(
                                    (routine) => Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            routine.name,
                                            style: AppTypography.headlineSmall,
                                          ),
                                        ),
                                        IconButton(
                                            tooltip: 'Mover a otro día',
                                            visualDensity: VisualDensity.compact,
                                            onPressed: () => _moveRoutineToDay(
                                              sheetContext, routeRef, routine, weekday,
                                            ),
                                            icon: const Icon(Icons.swap_horiz, size: 20),
                                          ),
                                      ],
                                    ),
                                  )
                                  .toList(growable: false),
                            ),
                    ),
                  ],
                ),
              );
            }),
          ],
        )),
      ))));
  }

  Future<void> _moveRoutineToDay(
    BuildContext planContext,
    WidgetRef ref,
    Routine routine,
    int fromDay,
  ) async {
    const days = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];
    final availableDays = List<int>.generate(7, (index) => index + 1)
        .where((day) => day != fromDay && !routine.scheduledDays.contains(day))
        .toList(growable: false);

    if (availableDays.isEmpty) {
      ScaffoldMessenger.of(planContext).showSnackBar(
        const SnackBar(
          content: Text('Esta rutina ya está programada todos los días.'),
        ),
      );
      return;
    }

    final destination = await BottomActionSheet.open<int>(context: planContext, showClose: true, builder: (destinationContext) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Mover rutina', style: AppTypography.headlineLarge),
            const SizedBox(height: 4),
            Text(
              '${routine.name} · desde ${days[fromDay - 1]}',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.of(planContext).textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            ...availableDays.map(
              (day) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.calendar_today_outlined,
                  color: AppColors.of(planContext).primary,
                ),
                title: Text(days[day - 1]),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(destinationContext, day),
              ),
            ),
          ],
        ),
      ),
    );
    if (destination == null || !planContext.mounted) return;

    final moved = await ref
        .read(routineListProvider.notifier)
        .moveRoutineToDay(
          routineId: routine.id,
          fromDay: fromDay,
          toDay: destination,
        );
    if (!planContext.mounted) return;

    if (!moved) {
      ScaffoldMessenger.of(planContext).showSnackBar(
        const SnackBar(content: Text('No se pudo mover la rutina.')),
      );
      return;
    }

    final messenger = ScaffoldMessenger.of(planContext);
    messenger.showSnackBar(
      SnackBar(
        content: Text('“${routine.name}” se movió a ${days[destination - 1]}.'),
      ),
    );
  }
}

/// Light quick links, with adaptive wrapping instead of a blocky 2x2 grid.
class _TrainingQuickLink extends StatelessWidget {
  const _TrainingQuickLink({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button:true, label:label,
    child: InkWell(
      onTap:onTap,
      borderRadius:BorderRadius.circular(AppUiTokens.of(context).buttonRadius),
      child:ConstrainedBox(
        constraints:const BoxConstraints(minHeight:48),
        child:Padding(padding:const EdgeInsets.symmetric(horizontal:4,vertical:8),
          child:Column(mainAxisSize:MainAxisSize.min,children:[
            Icon(icon,color:AppColors.of(context).primary,size:24),
            const SizedBox(height:4),
            Text(switch(label) {
              'Biblioteca de ejercicios' => 'Biblioteca',
              
              _ => label,
            },
              textAlign:TextAlign.center,style:AppTypography.bodySmall),
          ])),
      ),
    ),
  );
}

/// A compact context indicator. Full planning and settings live one tap away.
/// Program context without a second heavy card competing with the workout.
class _ProgramOrganizerCard extends ConsumerWidget {
  const _ProgramOrganizerCard({required this.routines, required this.onPlanning});
  final List<Routine> routines;
  final VoidCallback onPlanning;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeTrainingProgramProvider);
    final history = ref.watch(workoutHistoryProvider);
    final now = ref.watch(trainingDayClockProvider);
    final plan = active == null ? null : ProgramRotationCoordinator.reconcile(active, history);
    final insights = plan == null ? null : ProgramPlanInsights.calculate(
      program: plan, routines: routines, now: now);
    final colors = AppColors.of(context);
    final mode = switch (plan?.scheduleMode) {
      ProgramScheduleMode.flexible => 'Flexible',
      ProgramScheduleMode.continuous => 'Continuo',
      ProgramScheduleMode.fixed => 'Fijo',
      null => '',
    };
    return PremiumCard(
      key: const ValueKey('train_compact_program'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.layers_outlined, color: colors.primary, size: 24),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (plan != null) Text('Programa activo', style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
            Text(plan == null ? 'Sin programa activo' : plan.name,
                style: AppTypography.headlineSmall),
            Text(plan == null ? 'Tus rutinas siguen disponibles.'
                : '${plan.scheduleMode == ProgramScheduleMode.fixed ? 'Horario fijo' : plan.repeatsWeekly ? '$mode semanal' : plan.scheduleMode == ProgramScheduleMode.continuous ? 'Rotación continua' : 'Rotación flexible'} · ${insights!.targetSessionsPerWeek} sesiones/semana',
                style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
          ])),
        ]),
        if (plan != null && insights != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(alignment: WrapAlignment.spaceBetween, spacing: AppSpacing.sm, runSpacing: AppSpacing.xxs, children: [
            Text(plan.durationWeeks > 0 ? 'Semana ${plan.weekAt(now)} de ${plan.durationWeeks}' : 'Semana ${plan.weekAt(now)}', style: AppTypography.bodySmall),
            Text('${insights.completedThisWeek} de ${insights.plannedThisWeek} sesiones', style: AppTypography.bodySmall),
          ]),
          const SizedBox(height: AppSpacing.xs),
          LinearProgressIndicator(value: insights.weeklyCompletionRatio ?? 0,
              minHeight: 5, borderRadius: BorderRadius.circular(AppRadius.full)),
        ],
        const SizedBox(height:AppSpacing.xs),
        Tooltip(message:'Planificación',child:TextButton.icon(
          key:const ValueKey('train_open_planning'),onPressed:onPlanning,
          icon:const Icon(Icons.calendar_month_outlined),label:const Text('Ver planificación'))),
      ]),
    );
  }
}

class _RoutineCard extends StatelessWidget {
  const _RoutineCard({super.key, required this.routine, required this.muscleGroups,
    required this.evidence, required this.allowStart, required this.status, required this.onStart,
    required this.onEdit, required this.menu});
  final Routine routine;
  final List<String> muscleGroups;
  final RoutineCardEvidence? evidence;
  final bool allowStart;
  final String status;
  final VoidCallback onStart;
  final VoidCallback onEdit;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final minutes = evidence?.typicalMinutes;
    final ui = AppUiTokens.of(context);
    final actions = <Widget>[
      menu,
      if (allowStart)
        IconButton(tooltip: 'Iniciar ${routine.name}', onPressed: onStart,
          style: IconButton.styleFrom(minimumSize: const Size(48, 48),
            fixedSize: const Size(48, 48), visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.padded),
          icon: Icon(Icons.play_circle_outline_rounded, color: colors.primary)),
    ];
    return PremiumCard(
      padding: ui.compactCardInsets,
      child: LayoutBuilder(builder: (context, constraints) {
        final labels = InkWell(
          onTap: onEdit,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xxs,
              crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(routine.name, style: AppTypography.headlineSmall),
                if (status.isNotEmpty) Text(status, style: AppTypography.labelMedium.copyWith(
                  color: status.contains('Siguiente') ? colors.primary : colors.textSecondary)),
              ]),
            if (muscleGroups.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xxs),
              Text(muscleGroups.join(' · '),
                  style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
            ],
            const SizedBox(height: AppSpacing.xxs),
            Text('${routine.exercises.length} ejercicios${minutes == null ? '' : ' · ~$minutes min'}',
                style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
          ]),
        );
        if (constraints.maxWidth < 230 || MediaQuery.textScalerOf(context).scale(14) > 21) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            labels,
            Align(alignment: Alignment.centerRight, child: Wrap(children: actions)),
          ]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: labels), ...actions,
        ]);
      }),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onCreate,required this.onProgram,required this.onTemplates});
  final VoidCallback onCreate,onProgram,onTemplates;

  @override
  Widget build(BuildContext context) {
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Center(child:CircleAvatar(radius:38,backgroundColor:colors.primaryFaded,
        child:Icon(Icons.fitness_center,size:36,color:colors.primary))),
      SizedBox(height:ui.itemGap),
      Text('Tu entrenamiento empieza aquí',textAlign:TextAlign.center,style:AppTypography.headlineLarge),
      SizedBox(height:ui.itemGap),
      Text('Organiza tus rutinas y entrena a tu manera.',textAlign:TextAlign.center,
        style:AppTypography.bodyMedium.copyWith(color:colors.textSecondary)),
      SizedBox(height:ui.sectionGap),
      PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(children:[Icon(Icons.layers_outlined,color:colors.primary),
          SizedBox(width:ui.itemGap),Expanded(child:Text('Crear mi programa',style:AppTypography.headlineMedium))]),
        SizedBox(height:ui.itemGap),
        const Text('Organiza tus rutinas, establece los días y planifica tu entrenamiento.'),
        SizedBox(height:ui.itemGap),
        FilledButton(onPressed:onProgram,child:const Text('Crear programa')),
      ])),
      SizedBox(height:ui.itemGap),
      ActionNavigationGroup(children:[
        ActionNavigationTile(icon:Icons.fitness_center,title:'Crear una rutina',
          subtitle:'Entrena sin necesidad de un programa.',onTap:onCreate),
        ActionNavigationTile(icon:Icons.library_books_outlined,title:'Explorar plantillas',
          subtitle:'Full Body, PPL y más.',onTap:onTemplates),
      ]),
    ]);
  }
}

/// Owns the editor for the full modal lifetime, including the exit animation.
class _RoutineNoteEditor extends StatefulWidget {
  const _RoutineNoteEditor({required this.routine});
  final Routine routine;
  @override
  State<_RoutineNoteEditor> createState()=>_RoutineNoteEditorState();
}

class _RoutineNoteEditorState extends State<_RoutineNoteEditor> {
  late final _controller=TextEditingController(text:widget.routine.notes);
  @override
  void dispose(){_controller.dispose();super.dispose();}
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    return BottomActionSheet.adapt(context,child:SingleChildScrollView(
      keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
      padding:ui.pageInsets(top:0),
      child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('Nota de la rutina',style:AppTypography.headlineLarge),
        const SizedBox(height:4),
        Text(widget.routine.name,style:AppTypography.bodyMedium),
        SizedBox(height:ui.itemGap),
        TextField(controller:_controller,autofocus:true,minLines:3,maxLines:6,maxLength:500,
          keyboardType:TextInputType.multiline,textInputAction:TextInputAction.newline,
          textCapitalization:TextCapitalization.sentences,
          decoration:const InputDecoration(hintText:'Ej. Priorizar técnica, subir peso la próxima sesión...')),
        Wrap(alignment:WrapAlignment.end,spacing:ui.itemGap,children:[
          if(widget.routine.hasNotes)TextButton.icon(
            onPressed:()=>Navigator.pop(context,''),icon:const Icon(Icons.delete_outline),label:const Text('Borrar nota')),
          FilledButton.icon(onPressed:()=>Navigator.pop(context,_controller.text.trim()),
            icon:const Icon(Icons.check),label:const Text('Guardar')),
        ]),
      ]),
    ));
  }
}
