import 'package:gym_tracker/features/cardio/presentation/cardio_log_page.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/features/workout/application/equipment_comparison_policy.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/gym_context_sheet.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:core/core/utils/numeric_input.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:core/features/home/application/wellness_provider.dart';
import 'package:gym_tracker/features/home/presentation/widgets/hydration_record_action.dart';
import 'package:core/features/workout/application/workout_entry_values.dart';
import 'package:gym_tracker/core/layout/keyboard_field_navigation.dart';
import 'package:gym_tracker/core/theme/components/numeric_duration_dialog.dart';
import 'package:gym_tracker/core/theme/app_card_surface.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/workout_finish_action.dart';
import 'package:gym_tracker/core/theme/components/app_menu_label.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/components/app_completion_mark.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/unilateral_pause_duration_field.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/core/utils/weight_converter.dart';
import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/workout/application/unfinished_workout_reminder_policy.dart';
import 'package:core/features/workout/application/active_workout_suggestions_provider.dart';
import 'package:core/features/recovery/application/adaptive_recovery.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/exercise_increment_control.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/exercise_rep_range_notice.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/active_workout_memory_overlay.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/progression_suggestion.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/features/tools/application/training_tools.dart';
import 'package:gym_tracker/features/tools/presentation/training_tools_page.dart';
import 'package:gym_tracker/features/workout/presentation/workout_summary_page.dart';
import 'package:gym_tracker/features/exercises/presentation/pages/exercise_library_page.dart';
import 'package:gym_tracker/features/exercises/presentation/pages/exercise_detail_page.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/barbell_calculator_modal.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/workout_rest_controls.dart';

import 'package:gym_tracker/features/motivation/presentation/widgets/motivation_mini_player.dart';

class ActiveWorkoutPage extends ConsumerStatefulWidget {
  const ActiveWorkoutPage({super.key});

  @override
  ConsumerState<ActiveWorkoutPage> createState() => _ActiveWorkoutPageState();
}

class _ActiveWorkoutPageState extends ConsumerState<ActiveWorkoutPage> {
  bool _isFinishing = false;
  bool _focusMode = false;
  bool _recordingWorkoutWater = false;

  Future<void> _recordWorkoutWater() async {
    if (_recordingWorkoutWater) return;
    _recordingWorkoutWater = true;
    final ml = ref.read(hydrationPreferencesProvider).bottleMl;
    try {
      await recordHydration(ref, ml, duringWorkout: true);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$ml ml registrados en el total de hoy.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo registrar el agua.')));
    } finally { _recordingWorkoutWater = false; }
  }
  int _focusIndex = 0;

  String _formatTime(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  int _currentExerciseIndex(WorkoutSession session) {
    final index = session.exercises.indexWhere(
      (exercise) => !exercise.resolved,
    );
    if (index >= 0) return index;
    return session.exercises.isEmpty ? 0 : session.exercises.length - 1;
  }

  void _toggleFocus(WorkoutSession session) {
    if (session.exercises.isEmpty) return;
    MobileKeyboard.dismiss();
    setState(() {
      _focusMode = !_focusMode;
      if (_focusMode) {
        _focusIndex = _currentExerciseIndex(session);
      }
    });
  }

  Future<void> _showCreateSupersetDialog(WorkoutSession session) async {
    if (session.exercises.length < 2) return;
    var firstIndex = 0;
    var secondIndex = 1;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.of(context).surfaceHigh,
          title: Text('Crear superserie', style: AppTypography.headlineMedium),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'El descanso automático empezará después de completar la misma ronda en ambos ejercicios.',
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: 16),
              AppSelectFormField<int>(
                value: firstIndex,
                decoration: const InputDecoration(labelText: 'Ejercicio A'),
                items: List.generate(
                  session.exercises.length,
                  (index) => DropdownMenuItem(
                    value: index,
                    child: Text(
                      session.exercises[index].exerciseNameSnapshot,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                onChanged: (value) {
                  if (value == null) return;
                  setDialogState(() {
                    firstIndex = value;
                    if (secondIndex == firstIndex) {
                      secondIndex = firstIndex == 0 ? 1 : 0;
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
              AppSelectFormField<int>(
                value: secondIndex,
                decoration: const InputDecoration(labelText: 'Ejercicio B'),
                items: List.generate(session.exercises.length, (index) => index)
                    .where((index) => index != firstIndex)
                    .map(
                      (index) => DropdownMenuItem(
                        value: index,
                        child: Text(
                          session.exercises[index].exerciseNameSnapshot,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => secondIndex = value);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.link),
              label: const Text('Crear'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      ref
          .read(activeWorkoutProvider.notifier)
          .createSuperset(firstIndex, secondIndex);
    }
  }

  Future<void> _showSupersetManager() async {
    final current = ref.read(activeWorkoutProvider).session;
    if (current == null) return;
    if (current.exercises.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Necesitas al menos dos ejercicios para crear una superserie.',
          ),
        ),
      );
      return;
    }

    await BottomActionSheet.open<void>(context: context, showClose: true, builder: (sheetContext) => SafeArea(
        child: Consumer(
          builder: (context, ref, _) {
            final session = ref.watch(activeWorkoutProvider).session;
            if (session == null) return const SizedBox.shrink();

            final groups = <String, List<int>>{};
            for (var index = 0; index < session.exercises.length; index++) {
              final groupId = session.exercises[index].supersetGroupId;
              if (groupId != null) {
                groups.putIfAbsent(groupId, () => <int>[]).add(index);
              }
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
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
                              'Superseries',
                              style: AppTypography.headlineLarge,
                            ),
                            Text(
                              'Entrena A → B y descansa al cerrar la ronda.',
                              style: AppTypography.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (groups.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).surface,
                        borderRadius: AppRadius.md_,
                        border: Border.all(
                          color: AppColors.of(context).decorativeCardBorder,
                        ),
                      ),
                      child: Text(
                        'Todavía no has creado superseries en esta sesión.',
                        style: AppTypography.bodyMedium,
                      ),
                    )
                  else
                    ...groups.entries.map((entry) {
                      final indexes = entry.value;
                      if (indexes.isEmpty) return const SizedBox.shrink();
                      final names = indexes
                          .map(
                            (index) =>
                                session.exercises[index].exerciseNameSnapshot,
                          )
                          .join('  +  ');
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.of(context).primaryFaded,
                          borderRadius: AppRadius.md_,
                          border: Border.all(
                            color: AppColors.of(context).cardBorder(
                              AppColors.of(context).primary.withValues(alpha: 0.25)),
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
                              child: Text(
                                names,
                                style: AppTypography.bodyMedium,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Quitar superserie',
                              onPressed: () => ref
                                  .read(activeWorkoutProvider.notifier)
                                  .removeSuperset(indexes.first),
                              icon: Icon(
                                Icons.link_off,
                                color: AppColors.of(context).error,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _showCreateSupersetDialog(session),
                      icon: const Icon(Icons.add_link),
                      label: const Text('Crear superserie'),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmDiscard(BuildContext context) async {
    final sessionId = ref.read(activeWorkoutProvider).session?.id;
    if (sessionId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.of(context).surfaceHigh,
        title: const Text('Descartar entrenamiento'),
        content: const Text(
          'Se eliminará el entrenamiento en curso y todas las series registradas. '
          'Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'Descartar',
              style: TextStyle(color: AppColors.of(context).error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted ||
        ref.read(activeWorkoutProvider).session?.id != sessionId) return;

    try {
      await ref.read(activeWorkoutProvider.notifier).cancelWorkout();
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo descartar la sesión. Revisa el entrenamiento actual.')));
      return;
    }
    if (context.mounted) Navigator.of(context).pop();
  }

  Future<void> _finish(BuildContext context) async {
    if (_isFinishing) return;
    MobileKeyboard.dismiss();

    final session = ref.read(activeWorkoutProvider).session;
    if (session == null) return;
    final retrying = ref.read(activeWorkoutProvider.notifier).hasPendingFinalization;
    final incompleteExercises = session.exercises.where((exercise) {
      final effective = exercise.sets
          .where((set) => set.setType == WorkoutSetType.working)
          .toList(growable: false);
      return effective.isNotEmpty && effective.any((set) => !EquipmentComparisonPolicy.resolved(set));
    }).length;

    if (!retrying && incompleteExercises > 0) {
      final continueFinish = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.of(context).surfaceHigh,
          title: const Text('Aún faltan ejercicios'),
          content: Text(
            incompleteExercises == 1
                ? 'Todavía tienes 1 ejercicio con series efectivas pendientes. Puedes seguir entrenando o finalizar ahora. Lo que ya registraste se guardará y podrás retomar los ejercicios pendientes después.'
                : 'Todavía tienes $incompleteExercises ejercicios con series efectivas pendientes. Puedes seguir entrenando o finalizar ahora. Lo que ya registraste se guardará y podrás retomar los ejercicios pendientes después.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Seguir entrenando'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Guardar sesión parcial'),
            ),
          ],
        ),
      );
      if (continueFinish != true || !context.mounted ||
          !identical(ref.read(activeWorkoutProvider).session, session)) return;
    }

    int? actualDurationMinutes;
    final lastActivity =
        ref.read(activeWorkoutRepositoryProvider).lastActivityAt ??
        session.startedAt;
    if (!retrying && UnfinishedWorkoutReminderPolicy.requiresFinishReview(session.startedAt,lastActivity,DateTime.now())) {
      final controller = TextEditingController();
      final minutes = await showDialog<int>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Finalizar entrenamiento pendiente'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Confirma la duración real desde el inicio del entrenamiento. '
                'La fecha de finalización se calculará con esa duración, aunque guardes hoy. '
                'Las series registradas se conservarán.',
              ),
              const SizedBox(height: 12),
              Text('Inicio: ${AppDateText.full(session.startedAt)} · ${AppDateText.clock(session.startedAt.toLocal().hour*60+session.startedAt.toLocal().minute)}'),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Duración real (minutos)',
                  hintText: 'Ej. 75',
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(valueListenable:controller,builder:(context,value,_){
                final parsed=NumericInput.parseInteger(value.text);
                final end=parsed==null?null:UnfinishedWorkoutReminderPolicy.reviewedFinishAt(
                  session.startedAt,DateTime.now(),parsed);
                return Text(end==null?'Introduce una duración real que no termine en el futuro.':
                  'Finalización: ${AppDateText.full(end)} · ${AppDateText.clock(end.toLocal().hour*60+end.toLocal().minute)}');
              }),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Seguir entrenando'),
            ),
            FilledButton(
              onPressed: () {
                final parsed = NumericInput.parseInteger(controller.text);
                if (parsed != null && UnfinishedWorkoutReminderPolicy.reviewedFinishAt(
                    session.startedAt,DateTime.now(),parsed)!=null) {
                  Navigator.pop(dialogContext, parsed);
                }
              },
              child: const Text('Confirmar fecha y duración'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (!context.mounted || minutes == null) return;
      actualDurationMinutes = minutes;
    }

    if (!context.mounted || !identical(ref.read(activeWorkoutProvider).session, session)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _isFinishing = true);
    // Paint the loading state and finish the native keyboard transition before
    // starting persistence/history analysis on the UI isolate.
    await WidgetsBinding.instance.endOfFrame;
    if (!context.mounted) return;
    if (!identical(ref.read(activeWorkoutProvider).session, session)) {
      setState(() => _isFinishing = false);
      return;
    }
    final result = await ref
        .read(activeWorkoutProvider.notifier)
        .finishWorkout(actualDurationMinutes: actualDurationMinutes);
    if (!context.mounted) return;
    setState(() => _isFinishing = false);

    if (result is WorkoutFinished) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => WorkoutSummaryPage(analysisResult: result.analysis),
        ),
      );
    } else if (result is EmptyWorkout) {
      _showEmptyWorkoutDialog(context, ref);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo finalizar. Tu sesión sigue disponible. Reintenta.'),
        ),
      );
    }
  }

  void _addRestSeconds(int seconds) {
    final accepted = ref.read(activeWorkoutProvider.notifier).addRestSeconds(seconds);
    if (!accepted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo ampliar: máximo 60 minutos de descanso.')),
      );
    }
  }

  Future<void> _askAdditionalRestSeconds() async {
    final additionalSeconds=await NumericDurationDialog.show(context,
      title:'Añadir segundos',label:'Segundos adicionales',
      helper:'Se aplican solo al descanso actual.',maxSeconds:3600,actionLabel:'Añadir tiempo');
    if (additionalSeconds != null && mounted) _addRestSeconds(additionalSeconds);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild the exercise editor only when the session changes, not every
    // second of an active rest countdown.
    final session = ref.watch(
      activeWorkoutProvider.select((state) => state.session),
    );
    final routineDisplayName = ref.watch(
      activeWorkoutProvider.select((state) => state.routineDisplayName),
    );

    if (session == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(
            'No hay entrenamiento activo',
            style: AppTypography.bodyMedium,
          ),
        ),
      );
    }

    if (session.exercises.isNotEmpty &&
        _focusIndex >= session.exercises.length) {
      _focusIndex = session.exercises.length - 1;
    }
    // Set progress is factual: completed working sets only, not warmups.
    final totalWorkingSets = session.exercises.fold<int>(0, (sum, exercise) =>
        sum + exercise.sets.where((set) =>
            set.setType == WorkoutSetType.working).length);
    final completedWorkingSets = session.exercises.fold<int>(0, (sum, exercise) =>
        sum + exercise.sets.where((set) =>
            set.setType == WorkoutSetType.working && set.completed).length);
    // Back/minimize returns to the app while the provider keeps the session alive.
    return MobileKeyboardScope(visible: MobileKeyboard.isVisible(context),child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                routineDisplayName,
                style: AppTypography.headlineMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Consumer(
                builder: (context, ref, child) {
                  final timerValue =
                      ref.watch(workoutTimerProvider).value ??
                      DateTime.now()
                          .difference(session.startedAt)
                          .inSeconds
                          .clamp(0, 1 << 30)
                          .toInt();
                  return Text(
                    '${_formatTime(timerValue)} · $completedWorkingSets/$totalWorkingSets efectivas${session.gymNameSnapshot==null?'':' · ${ref.watch(gymProfilesProvider).displayGym(session.gymNameSnapshot!)}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.labelLarge.copyWith(
                      color: AppColors.of(context).primary,
                    ),
                  );
                },
              ),
            ],
          ),
          titleSpacing: 0,
          toolbarHeight: MediaQuery.textScalerOf(context).scale(56).clamp(56.0,112.0).toDouble(),
          actions: [
            WorkoutFinishAction(onPressed: _isFinishing ? null : () => _finish(context)),
            IconButton(
              icon: Icon(
                _focusMode
                    ? Icons.view_agenda_outlined
                    : Icons.center_focus_strong_outlined,
                color: _focusMode
                    ? AppColors.of(context).primary
                    : AppColors.of(context).textSecondary,
              ),
              onPressed: session.exercises.isEmpty
                  ? null
                  : () => _toggleFocus(session),
              tooltip: _focusMode ? 'Ver todos los ejercicios' : 'Modo enfoque',
            ),
            AppContextMenu<String>(
              tooltip: 'Opciones del entrenamiento',
              icon: Icon(
                Icons.more_vert,
                color: AppColors.of(context).textSecondary,
              ),
              onSelected: (value) {
                switch (value) {
                  case 'water':
                    _recordWorkoutWater();
                    break;
                  case 'discard':
                    _confirmDiscard(context);
                    break;
                  case 'supersets':
                    _showSupersetManager();
                    break;
                  case 'plates':
                    BarbellCalculatorModal.show(context);
                    break;
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem<String>(value: 'water', enabled: !_recordingWorkoutWater,
                  child: AppMenuLabel(icon: Icons.water_drop_outlined, label: 'Registrar agua · ${ref.read(hydrationPreferencesProvider).bottleMl} ml')),
                PopupMenuItem<String>(
                  value: 'supersets',
                  enabled: session.exercises.length >= 2,
                  child: AppMenuLabel(icon: Icons.link, label: 'Superseries',
                    enabled: session.exercises.length >= 2),
                ),
                const PopupMenuItem<String>(
                  value: 'plates',
                  child: AppMenuLabel(icon: Icons.calculate_outlined, label: 'Calculadora de discos'),
                ),
                const PopupMenuDivider(height: 1),
                const PopupMenuItem<String>(
                  value: 'discard',
                  child: AppMenuLabel(icon: Icons.delete_outline,
                    label: 'Descartar entrenamiento', destructive: true),
                ),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            Consumer(
              builder: (context, restRef, _) {
                final isResting = restRef.watch(
                  activeWorkoutProvider.select((state) => state.isResting),
                );
                final remaining = restRef.watch(
                  activeWorkoutProvider.select((state) => state.restTimerSeconds),
                );
                return AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
                  child: isResting
                      ? WorkoutRestControls(
                          remainingSeconds: remaining,
                          onSkip: () => restRef
                              .read(activeWorkoutProvider.notifier).skipRest(),
                          onAdd15: () => _addRestSeconds(15),
                          onAdd30: () => _addRestSeconds(30),
                          onCustomize: _askAdditionalRestSeconds,
                        )
                      : const SizedBox.shrink(key: ValueKey('no_rest')),
                );
              },
            ),
            // Within the normal layout flow, never over timers or Finish.
            Offstage(offstage:MobileKeyboard.isVisible(context),
              child:const MotivationMiniPlayer(showLauncherWhenEmpty: false)),
            Expanded(
              child: _focusMode && session.exercises.isNotEmpty
                  ? _FocusedWorkoutView(
                      session: session,
                      focusIndex: _focusIndex,
                      onPrevious: _focusIndex > 0
                          ? () { MobileKeyboard.dismiss(); setState(() => _focusIndex--); }
                          : null,
                      onNext: _focusIndex < session.exercises.length - 1
                          ? () { MobileKeyboard.dismiss(); setState(() => _focusIndex++); }
                          : null,
                    )
                  : ReorderableListView.builder(
                      padding: SecondaryScreenInsets.scrollPadding(context, AppUiTokens.of(context).pageInsets(top: 8, bottom: 12)),
                      itemCount: session.exercises.length,
                      onReorder: (oldIndex, newIndex) {
                        MobileKeyboard.dismiss();
                        ref
                            .read(activeWorkoutProvider.notifier)
                            .reorderExercises(oldIndex, newIndex);
                      },
                      proxyDecorator: (child, index, animation) =>
                          Material(color: Colors.transparent, child: child),
                      footer: Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                          OutlinedButton.icon(
                          onPressed: () async {
                            final int epoch;
                            try{epoch=WorkoutOperationGuard.captureStorageEpoch();}on StateError{return;}
                            final Exercise? selected =
                                await Navigator.push<Exercise>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const ExerciseLibraryPage(
                                      isSelectionMode: true,
                                    ),
                                  ),
                                );
                            if (selected != null && context.mounted && ref.read(activeWorkoutProvider).session?.id==session.id) {
                              try{WorkoutOperationGuard.requireStorageEpoch(epoch);}on StateError{return;}
                              final live=ref.read(exerciseListProvider).where((e)=>e.id==selected.id).firstOrNull;
                              if(live==null||ref.read(gymProfilesProvider).isArchived(live.id)){
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('El ejercicio ya no está disponible.')));
                                return;
                              }
                              ref.read(activeWorkoutProvider.notifier).addExercise(live);
                            }
                          },
                          icon: Icon(
                            Icons.add,
                            color: AppColors.of(context).primary,
                          ),
                          label: Text(
                            'AÑADIR EJERCICIO',
                            style: TextStyle(
                              color: AppColors.of(context).primary,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: AppColors.of(
                                context,
                              ).primary.withValues(alpha: 0.35),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppUiTokens.of(context).buttonRadius),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            backgroundColor: AppColors.of(context).primaryFaded,
                          ),
                          ),
                          if (session.exercises.isNotEmpty || session.cardioRecords.isNotEmpty) ...[
                            SizedBox(height: AppUiTokens.of(context).sectionGap),
                            for (final record in session.cardioRecords) ...[
                              CardioRecordTile(key: ValueKey(record.id), record: record,
                                onEdit:()=>CardioRecordEditor.show(context,session:session,historyRecord:record),
                                onDelete:()=>removeCardioObservation(context,ref,session,record,active:true)),
                              SizedBox(height: AppUiTokens.of(context).itemGap),
                            ],
                            OutlinedButton.icon(
                              onPressed: () => CardioRecordEditor.show(context, session: session),
                              icon: const Icon(Icons.directions_walk),
                              label: const Text('Registrar cardio realizado'),
                            ),
                          ],
                          ],
                        ),
                      ),
                      itemBuilder: (context, exIndex) {
                        final currentActiveIndex = session.exercises.indexWhere(
                          (e) => !e.resolved,
                        );
                        final isCurrent =
                            exIndex == currentActiveIndex ||
                            (currentActiveIndex == -1 &&
                                exIndex == session.exercises.length - 1);

                        return Padding(
                          key: ValueKey('workout_${session.exercises[exIndex].instanceId}'),
                          padding: EdgeInsets.only(bottom: AppUiTokens.of(context).itemGap),
                          child: _ExerciseBlock(
                            exIndex: exIndex,
                            workoutExercise: session.exercises[exIndex],
                            isCurrent: isCurrent,
                          ),
                        );
                      },
                    ),
            ),
            KeyboardFieldNavigation(useActiveGroup:true,keyboardVisible:MobileKeyboard.isVisible(context)),
          ],
        ),
      ));
  }

  void _showEmptyWorkoutDialog(BuildContext context, WidgetRef ref) {
    final sessionId = ref.read(activeWorkoutProvider).session?.id;
    if (sessionId == null) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.of(context).surfaceHigh,
        title: Text(
          'Entrenamiento vacío',
          style: TextStyle(color: AppColors.of(context).textPrimary),
        ),
        content: Text(
          'No has completado ninguna serie. ¿Qué deseas hacer?',
          style: TextStyle(color: AppColors.of(context).textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Continuar',
              style: TextStyle(color: AppColors.of(context).primary),
            ),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (!context.mounted || ref.read(activeWorkoutProvider).session?.id != sessionId) return;
              try {
                await ref.read(activeWorkoutProvider.notifier).cancelWorkout();
              } catch (_) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('No se pudo descartar la sesión. Revisa el entrenamiento actual.')));
                return;
              }
              if (context.mounted) Navigator.pop(context);
            },
            child: Text(
              'Descartar',
              style: TextStyle(color: AppColors.of(context).error),
            ),
          ),
        ],
      ),
    );
  }
}

class _FocusedWorkoutView extends StatelessWidget {
  final WorkoutSession session;
  final int focusIndex;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  const _FocusedWorkoutView({
    required this.session,
    required this.focusIndex,
    required this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    final exercise = session.exercises[focusIndex];
    return ListView(
      padding: SecondaryScreenInsets.scrollPadding(context, AppUiTokens.of(context).pageInsets(top: 8, bottom: 12)),
      children: [
        Row(children: [
          IconButton(onPressed:onPrevious, icon:const Icon(Icons.chevron_left),tooltip:'Ejercicio anterior'),
          Expanded(child:Text('Ejercicio ${focusIndex + 1} de ${session.exercises.length}',
            textAlign:TextAlign.center,style:AppTypography.labelMedium)),
          IconButton(onPressed:onNext, icon:const Icon(Icons.chevron_right),tooltip:'Ejercicio siguiente'),
        ]),
        _ExerciseBlock(
          key: ValueKey('focus_${exercise.instanceId}'),
          exIndex: focusIndex,
          workoutExercise: exercise,
          isCurrent: true,
          forceExpanded: true,
        ),
      ],
    );
  }
}

class _ExerciseBlock extends ConsumerStatefulWidget {
  final int exIndex;
  final WorkoutExercise workoutExercise;
  final bool isCurrent;
  final bool forceExpanded;

  const _ExerciseBlock({
    super.key,
    required this.exIndex,
    required this.workoutExercise,
    required this.isCurrent,
    this.forceExpanded = false,
  });

  @override
  ConsumerState<_ExerciseBlock> createState() => _ExerciseBlockState();
}

class _ExerciseBlockState extends ConsumerState<_ExerciseBlock> {
  bool? _manuallyExpanded;
  bool _showGuidance = false;

  @override
  void didUpdateWidget(covariant _ExerciseBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.workoutExercise.resolved &&
        widget.workoutExercise.resolved &&
        !widget.forceExpanded) {
      _manuallyExpanded = false;
    }
  }

  Future<void> _configureUnilateral() async {
    final originalSession=ref.read(activeWorkoutProvider).session?.id;
    final originalExercise=widget.workoutExercise.instanceId;
    final originalMovement=widget.workoutExercise.exerciseId;
    bool unilateral = widget.workoutExercise.unilateral;
    UnilateralTarget target = widget.workoutExercise.unilateralTarget;
    bool preparationUnilateral = widget.workoutExercise.preparationUnilateral;
    final settings = ref.read(settingsProvider);
    int sideRestSeconds = widget.workoutExercise.sets.isEmpty
        ? settings.unilateralSideRestSeconds
        : widget.workoutExercise.sets.first.sideRestSeconds;
    int previousPause = sideRestSeconds > 0 ? sideRestSeconds :
        (settings.unilateralSideRestSeconds > 0
            ? settings.unilateralSideRestSeconds : 60);
    var preferredStartSide = widget.workoutExercise.preferredUnilateralStartSide;
    bool sameWeight=widget.workoutExercise.sameWeightForBothSides??settings.unilateralSameWeightByDefault;

    final result =
        await showDialog<
          (bool, UnilateralTarget, bool, int, PreferredWorkoutSide, bool)
        >(
          context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialogState) => AlertDialog(
              backgroundColor: AppColors.of(context).surfaceHigh,
              title: Text(
                'Registro unilateral',
                style: AppTypography.headlineMedium,
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Predeterminado unilateral'),
                      subtitle: const Text(
                        'Si cambias el predeterminado, se actualizarán las series sin registros. '
                        'Puedes personalizar una serie desde sus acciones.',
                      ),
                      value: unilateral,
                      onChanged: (value) =>
                          setDialogState(() => unilateral = value),
                    ),
                    if (unilateral || widget.workoutExercise.hasUnilateralSeries) ...[
                      SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Mismo peso en ambos lados'),value:sameWeight,
                        onChanged:(v)=>setDialogState(()=>sameWeight=v)),
                      AppSelectFormField<PreferredWorkoutSide>(initialValue:preferredStartSide,
                        decoration:const InputDecoration(labelText:'Lado inicial'),
                        items:PreferredWorkoutSide.values.map((side)=>DropdownMenuItem(value:side,child:Text(side.label))).toList(),
                        onChanged:(v){if(v!=null)setDialogState(()=>preferredStartSide=v);}),
                      AppSelectFormField<UnilateralTarget>(
                        initialValue: target,
                        decoration: const InputDecoration(labelText: 'Zona'),
                        items: UnilateralTarget.values
                            .map(
                              (value) => DropdownMenuItem(
                                value: value,
                                child: Text(value.label),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() => target = value);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Calentamiento y aproximación también unilaterales',
                        ),
                        subtitle: const Text(
                          'Déjalo apagado si solo las series efectivas se hacen '
                          'por lado.',
                        ),
                        value: preparationUnilateral,
                        onChanged: (value) =>
                            setDialogState(() => preparationUnilateral = value),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text('Cambio entre lados', style: AppTypography.labelMedium),
                      const SizedBox(height: AppSpacing.xs),
                      SegmentedButton<int>(
                        key: const ValueKey('active_unilateral_mode'),
                        segments: const [
                          ButtonSegment(value: 0, label: Text('Directo')),
                          ButtonSegment(value: 1, label: Text('Con pausa')),
                        ],
                        selected: {sideRestSeconds == 0 ? 0 : 1},
                        onSelectionChanged: (values) => setDialogState(() {
                          if (values.first == 0) {
                            if (sideRestSeconds > 0) previousPause = sideRestSeconds;
                            sideRestSeconds = 0;
                          } else {
                            sideRestSeconds = previousPause;
                          }
                        }),
                      ),
                      if (sideRestSeconds > 0) ...[
                        const SizedBox(height: AppSpacing.sm),
                        UnilateralPauseDurationField(
                          keyPrefix: 'active_side_rest',
                          seconds: sideRestSeconds,
                          onChanged: (value) => setDialogState(() {
                            sideRestSeconds = value;
                            previousPause = value;
                          }),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, (
                    unilateral,
                    target,
                    preparationUnilateral,
                    sideRestSeconds,
                    preferredStartSide,
                    sameWeight,
                  )),
                  child: const Text('Guardar'),
                ),
              ],
            ),
          ),
        );
    if (result == null || !mounted) return;
    final latest=ref.read(activeWorkoutProvider).session;
    if(latest==null||latest.id!=originalSession)return;
    final index=latest.exercises.indexWhere((e)=>e.instanceId==originalExercise && e.exerciseId==originalMovement);
    if(index<0)return;
    ref
        .read(activeWorkoutProvider.notifier)
        .configureExerciseUnilateral(
          index,
          unilateral: result.$1,
          target: result.$2,
          preparationUnilateral: result.$3,
          sideRestSeconds: result.$4,
          preferredStartSide: result.$5,
          sameWeightForBothSides:result.$6,
        );
  }

  Future<void> _editNotes() async {
    final originalSession=ref.read(activeWorkoutProvider).session?.id;
    final originalExercise=widget.workoutExercise.instanceId;
    final controller = TextEditingController(
      text: widget.workoutExercise.notes,
    );
    final saved = await BottomActionSheet.open<bool>(context: context, showClose: true, confirmDiscard: true, builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.viewInsetsOf(ctx).bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nota del ejercicio', style: AppTypography.headlineMedium),
            const SizedBox(height: 6),
            Text(
              widget.workoutExercise.exerciseNameSnapshot,
              style: AppTypography.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: 300,
              decoration: const InputDecoration(
                hintText:
                    'Ej.: cuidar técnica, agarre, dolor, ajuste del banco...',
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Guardar nota'),
              ),
            ),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      final latest=ref.read(activeWorkoutProvider).session;
      if(latest!=null&&latest.id==originalSession){
        final index=latest.exercises.indexWhere((e)=>e.instanceId==originalExercise);
        if(index>=0)ref.read(activeWorkoutProvider.notifier).updateExerciseNotes(index,controller.text);
      }
    }
    controller.dispose();
  }

  void _openExerciseTechnique() {
    final exerciseId = widget.workoutExercise.exerciseId;
    for (final item in ref.read(exerciseListProvider)) {
      if (item.id != exerciseId) continue;
      FocusManager.instance.primaryFocus?.unfocus();
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ExerciseDetailPage(exercise: item),
        ),
      );
      return;
    }
    // A deleted or unavailable exercise must not be reconstructed from a
    // snapshot: doing so would fabricate demonstration/technical data.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('La ficha técnica de este ejercicio no está disponible.'),
      ),
    );
  }

  Future<void> _changeEquipment() async {
    final original=ref.read(activeWorkoutProvider).session;
    final occurrence=widget.workoutExercise;
    if(original==null||!EquipmentIdentity.canChange(occurrence)){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text(
        'Este ejercicio ya tiene resultados. Conserva sus registros y añade otro ejercicio si cambias de máquina.')));
      return;
    }
    final int epoch;
    try{epoch=WorkoutOperationGuard.captureStorageEpoch();}on StateError{return;}
    final catalog=ref.read(exerciseListProvider);
    final base=catalog.where((e)=>e.id==EquipmentIdentity.baseId(occurrence.exerciseId)).firstOrNull;
    if(base==null)return;
    final gym=original.gymNameSnapshot;
    final profiles=ref.read(gymProfilesProvider);
    final saved=EquipmentIdentity.variantsFor(base.id,catalog).where((e)=>!profiles.isArchived(e.id)&&(gym==null||EquipmentIdentity.belongsToGym(e,gym))).toList();
    final choice=await BottomActionSheet.show<String>(context:context,title:'Equipamiento de esta sesión',
      contentBuilder:(sheetContext)=>Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('Cada máquina conserva su propio historial. No se transfieren cargas entre equipos. Comprueba la unidad indicada por la máquina antes de registrar un peso.'),
        if(gym==null)ListTile(title:Text(base.name),subtitle:const Text('Registro original · equipamiento sin identificar'),
          trailing:occurrence.exerciseId==base.id?const Icon(Icons.check):null,
          onTap:()=>Navigator.pop(sheetContext,base.id))
        else ListTile(title:const Text('Sin identificar para esta sesión'),
          subtitle:const Text('No utilizar registros previos de otras máquinas'),
          trailing:EquipmentIdentity.isUnidentified(occurrence.exerciseId)?const Icon(Icons.check):null,
          onTap:()=>Navigator.pop(sheetContext,'__unknown_equipment__')),
        for(final e in saved)ListTile(title:Text(gym==null?e.name:profiles.equipmentDisplayName(e,gym,catalog)),
          trailing:occurrence.exerciseId==e.id?const Icon(Icons.check):null,
          onTap:()=>Navigator.pop(sheetContext,e.id)),
        ListTile(leading:const Icon(Icons.add),title:const Text('Registrar otra máquina'),
          onTap:()=>Navigator.pop(sheetContext,'__new_equipment__')),
      ]));
    if(choice==null||!mounted)return;
    Exercise? target;
    if(choice=='__unknown_equipment__'&&gym!=null){
      target=EquipmentIdentity.unidentified(base,gym,'${original.id}:${occurrence.instanceId}');
    }else if(choice=='__new_equipment__'){
      var location=gym??'',machine='';
      final names=await showDialog<(String,String)>(context:context,builder:(ctx)=>
        StatefulBuilder(builder:(ctx,change)=>AlertDialog(scrollable:true,title:const Text('Registrar equipamiento'),
          content:Column(mainAxisSize:MainAxisSize.min,children:[
            Text(base.name),
            TextFormField(initialValue:location,enabled:gym==null,maxLength:80,decoration:const InputDecoration(labelText:'Gimnasio o lugar'),
              onChanged:(v)=>change(()=>location=v)),
            TextFormField(maxLength:80,decoration:const InputDecoration(labelText:'Identificación de la máquina'),
              onChanged:(v)=>change(()=>machine=v)),
            const Text('Usa una identificación estable para reconocer esta máquina en otra visita.'),
          ]),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
            FilledButton(onPressed:location.trim().isEmpty||machine.trim().isEmpty?null:()=>Navigator.pop(ctx,(location,machine)),
              child:const Text('Registrar'))])));
      if(names==null||!mounted)return;
      try{
        WorkoutOperationGuard.requireStorageEpoch(epoch);
        target=await ref.read(exerciseListProvider.notifier).registerEquipment(base.id,names.$1,names.$2);
      }catch(_){
        if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo registrar el equipamiento.')));
        return;
      }
    }else{
      target=ref.read(exerciseListProvider).where((e)=>e.id==choice).firstOrNull;
    }
    if(!mounted||target==null)return;
    try{WorkoutOperationGuard.requireStorageEpoch(epoch);}on StateError{return;}
    final current=ref.read(activeWorkoutProvider).session;
    if(current==null||current.id!=original.id)return;
    final index=current.exercises.indexWhere((e)=>e.instanceId==occurrence.instanceId&&e.exerciseId==occurrence.exerciseId);
    final changed=ref.read(activeWorkoutProvider.notifier).changeEquipment(index,target);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(changed?
      'Equipamiento seleccionado. Los datos anteriores corresponden solo a esta identidad.':
      'El ejercicio cambió o ya tiene resultados registrados.')));
  }

  Future<void> _recordResistance(WorkoutSet set,{WorkoutSide? side})async{
    final occurrence=widget.workoutExercise;
    final sessionId = ref.read(activeWorkoutProvider).session?.id;
    var label='';
    var reps='';
    final result=await showDialog<(String,int)>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(
      scrollable:true,title:const Text('Registrar nivel o ajuste'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('Anota lo que indica la máquina, sin convertirlo a peso.'),
        TextFormField(maxLength:40,decoration:const InputDecoration(labelText:'Nivel o ajuste'),onChanged:(v)=>change(()=>label=v)),
        TextFormField(keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Repeticiones realizadas'),onChanged:(v)=>change(()=>reps=v)),
      ]),actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
        FilledButton(onPressed:label.trim().isEmpty||(NumericInput.parseInteger(reps)??0)<=0?null:
          ()=>Navigator.pop(ctx,(label,NumericInput.parseInteger(reps)!)),child:const Text('Guardar registro')),
      ])));
    if(result==null||!mounted)return;
    final live = ref.read(activeWorkoutProvider).session;
    if (live == null || live.id != sessionId) return;
    final exIndex = live.exercises.indexWhere((e) => e.instanceId == occurrence.instanceId &&
        e.exerciseId == occurrence.exerciseId);
    if (exIndex < 0) return;
    final liveIndex = live.exercises[exIndex].sets.indexWhere((item) => item.setId == set.setId);
    if (liveIndex < 0 || set.setId.isEmpty) return;
    final saved=ref.read(activeWorkoutProvider.notifier).recordResistance(exIndex,liveIndex,
      instanceId:occurrence.instanceId,setId:set.setId,label:result.$1,reps:result.$2,side:side);
    if(!saved&&mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('La serie cambió o el registro no es válido.')));
  }

  Future<void> _addSeries(WorkoutSetType type) async {
    final sessionId = ref.read(activeWorkoutProvider).session?.id;
    final occurrence = widget.workoutExercise;
    final mode = await showDialog<SeriesRecordingMode>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Añadir serie de ${type.label.toLowerCase()}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(ctx, SeriesRecordingMode.unilateral), child: const Text('Unilateral')),
          FilledButton(onPressed: () => Navigator.pop(ctx, SeriesRecordingMode.bilateral), child: const Text('Bilateral')),
        ],
      ),
    );
    if (mode == null || !mounted) return;
    final live = ref.read(activeWorkoutProvider).session;
    if (live == null || live.id != sessionId) return;
    final index = live.exercises.indexWhere((e) => e.instanceId == occurrence.instanceId &&
        e.exerciseId == occurrence.exerciseId);
    if (index < 0) return;
    ref.read(activeWorkoutProvider.notifier).addSet(index, setType: type, recordingMode: mode);
  }

  Future<void> _omitExercise() async {
    final occurrence = widget.workoutExercise;
    final sessionId = ref.read(activeWorkoutProvider).session?.id;
    final hasRecords = occurrence.sets.any((set) => set.hasRecordedWork);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(hasRecords ? 'Omitir series pendientes' : 'Omitir ejercicio'),
        content: const Text('Se conservarán las series realizadas y los lados registrados. No se modifica la rutina. Puedes reabrir las omisiones.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Omitir')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final live = ref.read(activeWorkoutProvider).session;
    if (live == null || live.id != sessionId) return;
    final index = live.exercises.indexWhere((e) => e.instanceId == occurrence.instanceId &&
        e.exerciseId == occurrence.exerciseId);
    if (index < 0) return;
    final changed = ref.read(activeWorkoutProvider.notifier).omitExercise(index, occurrence.instanceId);
    if (changed && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Pendientes omitidos. Puedes reabrirlos desde las opciones del ejercicio.'),
      ));
    }
  }

  Future<void> _replaceExercise() async {
    final original = ref.read(activeWorkoutProvider).session;
    final occurrence = widget.workoutExercise;
    if (original == null || !occurrence.sets.any((set) => !set.hasEvidence)) return;
    final selected = await Navigator.push<Exercise>(
      context,
      MaterialPageRoute(
        builder: (_) => const ExerciseLibraryPage(isSelectionMode: true),
      ),
    );
    if (selected == null || !mounted || selected.id == occurrence.exerciseId) return;
    var live = ref.read(activeWorkoutProvider).session;
    if (live == null || live.id != original.id) return;
    var index = live.exercises.indexWhere((item) => item.instanceId == occurrence.instanceId &&
        item.exerciseId == occurrence.exerciseId);
    if (index < 0) return;
    final pending = live.exercises[index].sets.where((set) => !set.hasEvidence).length;
    if (pending == 0) return;
    final splitsSuperset=live.exercises[index].supersetGroupId!=null && live.exercises[index].sets.any((set)=>set.hasEvidence);
    final mode = await showDialog<SeriesRecordingMode>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Sustituir solo hoy'),
        content: Text('Cambiar $pending series pendientes a ${selected.name}. '
          'Las series registradas, parciales y omitidas del ejercicio original se conservarán. '
          'La próxima sesión de la rutina mantendrá el ejercicio original. '
          '${splitsSuperset?'La superserie se separará para conservar los registros originales. ':''}'
          'Los registros de la sustitución comenzarán vacíos. Elige su modalidad.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(ctx, SeriesRecordingMode.unilateral), child: const Text('Unilateral')),
          FilledButton(onPressed: () => Navigator.pop(ctx, SeriesRecordingMode.bilateral), child: const Text('Bilateral')),
        ],
      ),
    );
    if (mode == null || !mounted) return;
    live = ref.read(activeWorkoutProvider).session;
    if (live == null || live.id != original.id) return;
    index = live.exercises.indexWhere((item) => item.instanceId == occurrence.instanceId &&
        item.exerciseId == occurrence.exerciseId);
    if (index < 0) return;
    final current=live.exercises[index];
    if(current.sets.where((set)=>!set.hasEvidence).length!=pending ||
        (current.supersetGroupId!=null && current.sets.any((set)=>set.hasEvidence))!=splitsSuperset) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('El ejercicio cambió. Revisa la sustitución de nuevo.')));
      return;
    }
    final replaced = ref.read(activeWorkoutProvider.notifier).replacePendingExercise(
      index, occurrence.instanceId, selected, mode: mode,
    );
    if (!mounted) return;
    final expected=ref.read(activeWorkoutProvider).session;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
      replaced ? 'Sustitución guardada solo para esta sesión.' : 'La sesión cambió o no hay series disponibles para sustituir.',
    ),action:replaced&&expected!=null?SnackBarAction(label:'Deshacer',onPressed:(){
      if(!mounted)return;
      final undone=ref.read(activeWorkoutProvider.notifier).undoLastActionIfUnchanged(expected);
      if(!undone&&mounted)ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('La sesión cambió. Revisa las opciones del ejercicio.')));
    }):null));
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(gymProfilesProvider).settingsFor(widget.workoutExercise.exerciseId,ref.watch(settingsProvider));
    final nonMass=EquipmentIdentity.isNonMass(widget.workoutExercise.exerciseId);
    final canOmit = widget.workoutExercise.sets.any((set) => !set.resolved);
    final memoryAccess = ActiveWorkoutMemoryAccess.maybeOf(context);
    Exercise definition=Exercise(id:widget.workoutExercise.exerciseId,
      name:widget.workoutExercise.exerciseNameSnapshot,muscleGroup:widget.workoutExercise.muscleGroupSnapshot);
    for(final item in ref.watch(exerciseListProvider)){
      if(item.id==definition.id){definition=item;break;}
    }
    final toolAdvice=ExerciseToolAdvisor.forExercise(definition).primary;
    final suggestions = ref.watch(activeWorkoutSuggestionsProvider);
    final unilateral = widget.workoutExercise.hasUnilateralSeries;
    final mixed = unilateral && widget.workoutExercise.sets.any(
      (set) => !widget.workoutExercise.usesUnilateralTracking(set),
    );
    final canReplace = widget.workoutExercise.sets.any((set) => !set.hasEvidence);
    final canRestore = widget.workoutExercise.sets.any((set) =>
      set.recordedOutcome == 'skipped' || set.leftOmitted || set.rightOmitted);
    final hasRecords = widget.workoutExercise.sets.any((set) => set.hasRecordedWork);
    // Exercise-wide progression is ambiguous for mixed recordings.
    final mixedWorking = widget.workoutExercise.sets.where((set) => !set.warmup)
        .map(widget.workoutExercise.modalityFor).toSet().length > 1;
    final suggestion = mixedWorking ? null : suggestions[widget.workoutExercise.exerciseId];
    final sharedWeight = widget.workoutExercise.sameWeightForBothSides ?? settings.unilateralSameWeightByDefault;
    final leftSuggestion = unilateral && !mixedWorking ? ref.watch(activeWorkoutSideSuggestionsProvider(WorkoutSide.left))[widget.workoutExercise.exerciseId] : null;
    final rightSuggestion = unilateral && !mixedWorking ? ref.watch(activeWorkoutSideSuggestionsProvider(WorkoutSide.right))[widget.workoutExercise.exerciseId] : null;
    final commonIncrease = sharedWeight && leftSuggestion?.type == ProgressionType.increase &&
        rightSuggestion?.type == ProgressionType.increase &&
        leftSuggestion?.suggestedWeightKg == rightSuggestion?.suggestedWeightKg;
    final independentIncrease = unilateral && !sharedWeight && (leftSuggestion?.type == ProgressionType.increase || rightSuggestion?.type == ProgressionType.increase);
    final prevSession = ref.watch(activeWorkoutPreviousSessionProvider);
    final completed = widget.workoutExercise.completed;
    final resolved = widget.workoutExercise.resolved;
    final expanded =
        widget.forceExpanded ||
        (_manuallyExpanded ??
            (widget.isCurrent && !resolved));

    WorkoutExercise? prevExercise;
    if (prevSession != null) {
      for (final item in prevSession.exercises) {
        if (item.instanceId == widget.workoutExercise.instanceId) {
          prevExercise = item;
          break;
        }
      }
    }

    final workingSets = widget.workoutExercise.sets
        .where((set) => set.setType == WorkoutSetType.working)
        .toList();
    final doneWorking = workingSets.where((set) => set.completed).length;
    final displaySets = workingSets.isEmpty ? widget.workoutExercise.sets : workingSets;
    final displayDone = displaySets.where((set) => set.completed).length;
    final displayLabel = workingSets.isEmpty ? 'series' : 'efectivas';
    final unilateralSets = displaySets
        .where(widget.workoutExercise.usesUnilateralTracking)
        .toList(growable: false);
    final leftDone = unilateralSets.where((set) => set.leftCompleted).length;
    final rightDone = unilateralSets.where((set) => set.rightCompleted).length;
    final bilateralSets = displaySets.where(
      (set) => !widget.workoutExercise.usesUnilateralTracking(set),
    ).toList();
    final bilateralDone = bilateralSets.where((set) => set.completed).length;
    final skipped = widget.workoutExercise.sets.where((set) => set.resolution == SeriesResolution.skipped).length;
    final partial = widget.workoutExercise.sets.where((set) => set.resolution == SeriesResolution.partial).length;
    final failed = widget.workoutExercise.sets.where((set) => set.resolution == SeriesResolution.failed).length;
    final stateLabels = [
      if (skipped > 0) '$skipped omitidas',
      if (partial > 0) '$partial parciales',
      if (failed > 0) '$failed fallidas',
    ];

    double totalVolume = 0;
    for (final set in workingSets) {
      if (set.completed) totalVolume += set.performedVolume;
    }
    final volumeText =
        '${WeightConverter.displayWeight(totalVolume, settings.weightUnit).toStringAsFixed(1)} ${settings.weightUnit.label}';

    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
      decoration: AppCardSurface.decoration(context,
        background: expanded ? AppColors.of(context).surface : AppColors.of(context).surfaceHigh,
        border: completed
              ? AppColors.of(context).surfaceBorder
              : widget.workoutExercise.isInSuperset
              ? AppColors.of(context).primary.withValues(alpha: 0.5)
              : widget.isCurrent
              ? AppColors.of(context).primary.withValues(alpha: 0.32)
              : AppColors.of(context).surfaceBorder,
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppUiTokens.of(context).cardRadius),
            onTap: widget.forceExpanded
                ? null
                : () => setState(() => _manuallyExpanded = !expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: completed
                          ? Colors.transparent
                          : widget.isCurrent
                          ? AppColors.of(context).primaryFaded
                          : AppColors.of(context).background,
                    ),
                    child: Icon(
                      completed
                          ? Icons.check
                          : resolved ? Icons.remove_circle_outline
                          : widget.workoutExercise.isInSuperset
                          ? Icons.link
                          : Icons.fitness_center,
                      color: completed
                          ? AppColors.of(context).primary
                          : widget.workoutExercise.isInSuperset
                          ? AppColors.of(context).primary
                          : widget.isCurrent
                          ? AppColors.of(context).primary
                          : AppColors.of(context).textSecondary,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.workoutExercise.exerciseNameSnapshot,
                          style: AppTypography.headlineMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        if (unilateralSets.isNotEmpty)
                          Text(
                            '$displayDone/${displaySets.length} $displayLabel · ${bilateralSets.isNotEmpty ? 'Bil. $bilateralDone/${bilateralSets.length} · ' : ''}Izq. $leftDone/${unilateralSets.length} · Der. $rightDone/${unilateralSets.length}${widget.workoutExercise.isInSuperset ? ' · Superserie' : ''}',
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.of(context).textSecondary,
                            ),
                          )
                        else
                          Text(
                            '${completed&&!nonMass&&workingSets.isNotEmpty ? '$doneWorking series efectivas · $volumeText' : '$displayDone/${displaySets.length} $displayLabel'}${widget.workoutExercise.isInSuperset ? ' · Superserie' : ''}',
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.of(context).textSecondary,
                            ),
                          ),
                        if (stateLabels.isNotEmpty)
                          Text(stateLabels.join(' · '), style: AppTypography.bodySmall.copyWith(
                            color: AppColors.of(context).textSecondary,
                          )),
                      ],
                    ),
                  ),
                  if (memoryAccess != null)
                    IconButton(
                      key: ValueKey('workout_exercise_memory_${widget.exIndex}'),
                      tooltip: 'Memoria del ejercicio',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => memoryAccess.openForExercise(
                        widget.workoutExercise.instanceId,
                      ),
                      icon: Icon(
                        Icons.history_rounded,
                        color: AppColors.of(context).primary,
                        size: 20,
                      ),
                    ),
                  if (!widget.forceExpanded)
                    Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      color: AppColors.of(context).textSecondary,
                    ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.workoutExercise.muscleGroupSnapshot,
                          style: AppTypography.bodySmall,
                        ),
                      ),
                      // Secondary actions are contextual; keep set entry as
                      // the primary content, including at 320 dp and 200% text.
                      AppContextMenu<String>(
                        key: ValueKey('workout_exercise_options_${widget.exIndex}'),
                        tooltip: 'Opciones del ejercicio',
                        icon: Icon(
                          widget.workoutExercise.notes.trim().isNotEmpty
                              ? Icons.more_horiz
                              : Icons.more_vert,
                          color: AppColors.of(context).textSecondary,
                        ),
                        onSelected: (action) {
                          if (action == 'technique') {
                            _openExerciseTechnique();
                          } else if (action == 'note') {
                            _editNotes();
                          } else if (action == 'replace') {
                            _replaceExercise();
                          } else if (action == 'equipment') {
                            _changeEquipment();
                          } else if(action=='omit_exercise'){
                            _omitExercise();
                          } else if (action == 'restore_exercise') {
                            ref.read(activeWorkoutProvider.notifier).restoreExerciseOmissions(
                              widget.exIndex, widget.workoutExercise.instanceId,
                            );
                          } else if(action=='machine_settings'){
                            MachineSettingsSheet.show(context,widget.workoutExercise.exerciseId,widget.workoutExercise.exerciseNameSnapshot);
                          } else if (action == 'unilateral') {
                            _configureUnilateral();
                          } else if (action == 'exercise_plates') {
                            final reference=TrainingToolReference.forExercise(widget.workoutExercise,null);
                            BarbellCalculatorModal.show(context,
                              initialTargetWeight:reference==null?null:WeightConverter.displayWeight(reference.performanceWeight,settings.weightUnit),
                              contextLabel:widget.workoutExercise.exerciseNameSnapshot);
                          } else if (action == 'exercise_timer') {
                            TrainingTimerTool.show(context);
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem<String>(
                            value: 'technique',
                            child: AppMenuLabel(
                              icon: Icons.menu_book_outlined,
                              label: 'Técnica y ficha',
                            ),
                          ),
                          PopupMenuItem<String>(
                            value: 'note',
                            child: AppMenuLabel(
                              icon: Icons.edit_note_outlined,
                              label: 'Nota rápida',
                              active: widget.workoutExercise.notes.trim().isNotEmpty,
                            ),
                          ),
                          const PopupMenuItem<String>(value:'equipment',child:AppMenuLabel(icon:Icons.settings_outlined,label:'Cambiar equipamiento')),
                          if(canOmit)
                            PopupMenuItem<String>(value:'omit_exercise',child:AppMenuLabel(icon:Icons.remove_circle_outline,label:hasRecords ? 'Omitir series pendientes' : 'Omitir ejercicio')),
                          if (canRestore)
                            const PopupMenuItem<String>(value:'restore_exercise',child:AppMenuLabel(icon:Icons.undo,label:'Reabrir omisiones')),
                          if(GymProfiles.namedMachine(widget.workoutExercise.exerciseId))
                            const PopupMenuItem<String>(value:'machine_settings',child:AppMenuLabel(icon:Icons.tune_rounded,label:'Configurar máquina')),
                          if (canReplace) const PopupMenuItem<String>(
                            value: 'replace',
                            child: AppMenuLabel(
                              icon: Icons.swap_horiz,
                              label: 'Sustituir ejercicio',
                            ),
                          ),
                          if(!nonMass&&toolAdvice.contains(TrainingToolKind.plates))
                            const PopupMenuItem<String>(
                              value:'exercise_plates',child:AppMenuLabel(
                                icon:Icons.fitness_center,label:'Calculadora de discos')),
                          if(toolAdvice.contains(TrainingToolKind.timer))
                            const PopupMenuItem<String>(
                              value:'exercise_timer',child:AppMenuLabel(
                                icon:Icons.timer_outlined,label:'Temporizador')),
                          PopupMenuItem<String>(
                            value: 'unilateral',
                            child: AppMenuLabel(
                              icon: Icons.compare_arrows,
                              label: unilateral
                                  ? 'Opciones de modalidad'
                                  : 'Configurar unilateral',
                              active: unilateral,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (widget.workoutExercise.isInSuperset) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).primaryFaded,
                        borderRadius: AppRadius.sm_,
                        border: Border.all(
                          color: AppColors.of(context).cardBorder(
                            AppColors.of(context).primary.withValues(alpha: 0.22)),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.link,
                            size: 17,
                            color: AppColors.of(context).primary,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              'Superserie activa: completa la ronda en ambos ejercicios antes del descanso.',
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.of(context).primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (widget.workoutExercise.notes.trim().isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).surfaceHigh,
                        borderRadius: AppRadius.sm_,
                        border: Border.all(
                          color: AppColors.of(context).decorativeCardBorder,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.sticky_note_2_outlined,
                            size: 17,
                            color: AppColors.of(context).primary,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              widget.workoutExercise.notes,
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.of(context).textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 10),
                  if(nonMass)
                    const Text('Registro de niveles o ajustes · sin kg ni lb')
                  else ...[
                  if (!_showGuidance && !resolved && independentIncrease)
                    ListTile(
                      contentPadding: EdgeInsets.zero, dense: true,
                      leading: Icon(Icons.trending_up, color: AppColors.of(context).primary),
                      title: const Text('Revisar carga sugerida por lado'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => setState(() => _showGuidance = true),
                    ),
                  if (!_showGuidance && !resolved && (!unilateral || sharedWeight) && suggestion!=null && (suggestion.type==ProgressionType.increase||suggestion.reason==ProgressionReason.incrementExceedsSafeStep))
                    ListTile(
                      contentPadding:EdgeInsets.zero,dense:true,
                      leading:Icon(Icons.trending_up,color:AppColors.of(context).primary),
                      title:Text(suggestion.type==ProgressionType.increase?'Carga sugerida: ${FitnessFormatter.formatProgressionTarget(suggestion.suggestedWeightKg,suggestion.suggestedRepsMin,suggestion.suggestedRepsMax,settings.weightUnit)}':'Revisar salto de carga'),
                      trailing:const Icon(Icons.chevron_right),
                      onTap:()=>setState(()=>_showGuidance=true),
                    ),
                  Row(
                    children: [
                      SizedBox(
                        width:44,
                        child: Text('SERIE', style: AppTypography.labelSmall),
                      ),
                      if (_inlineSetHistory(context))
                        Expanded(
                          flex: 3,
                          child: Text(
                            'ANT.',
                            textAlign: TextAlign.center,
                            style: AppTypography.labelSmall,
                          ),
                        ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          settings.weightUnit.label.toUpperCase(),
                          textAlign: TextAlign.center,
                          style: AppTypography.labelSmall,
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          'REPS',
                          textAlign: TextAlign.center,
                          style: AppTypography.labelSmall,
                        ),
                      ),
                      if (settings.isRirEnabled)
                        Expanded(
                          flex: 2,
                          child: Text(
                            'RIR',
                            textAlign: TextAlign.center,
                            style: AppTypography.labelSmall,
                          ),
                        ),
                      const SizedBox(width:88),
                    ],
                  ),
                  ],
                  const SizedBox(height: 6),
                  ...List.generate(widget.workoutExercise.sets.length, (
                    setIndex,
                  ) {
                    final set = widget.workoutExercise.sets[setIndex];
                    final prevSet = prevExercise == null ? null :
                        widget.workoutExercise.previousSeriesReference(prevExercise, setIndex);
                    return _SetRow(
                      key: ValueKey(
                        '${widget.workoutExercise.instanceId}_${set.setId}_${set.recordingMode?.name}_${set.setId.isEmpty ? setIndex : ''}',
                      ),
                      exIndex: widget.exIndex,
                      instanceId:widget.workoutExercise.instanceId,
                      setIndex: setIndex,
                      initialSet: set,
                      nonMass: nonMass,
                      onRecordResistance: (side) => _recordResistance(set, side: side),
                      showMode: mixed && (setIndex == 0 ||
                        widget.workoutExercise.usesUnilateralTracking(set) !=
                        widget.workoutExercise.usesUnilateralTracking(widget.workoutExercise.sets[setIndex - 1])),
                      isRirEnabled:
                          settings.isRirEnabled &&
                          set.setType == WorkoutSetType.working,
                      showRirColumn: settings.isRirEnabled,
                      weightUnit: settings.weightUnit,
                      vibrationEnabled: settings.vibrationEnabled,
                      prevSet: prevSet,
                      unilateral: widget.workoutExercise.usesUnilateralTracking(
                        set,
                      ),
                      unilateralTarget: widget.workoutExercise.unilateralTarget,
                      preferredStartSide:
                          widget.workoutExercise.preferredUnilateralStartSide,
                      sameWeightForBothSides:widget.workoutExercise.sameWeightForBothSides,
                    );
                  }),
                  const SizedBox(height: 6),
                  AppContextMenu<WorkoutSetType>(
                    onSelected: _addSeries,
                    itemBuilder: (_) => WorkoutSetType.values
                        .map(
                          (type) => PopupMenuItem(
                            value: type,
                            child: Row(
                              children: [
                                _SetTypeBadge(type: type),
                                const SizedBox(width: 10),
                                Text('Serie de ${type.label.toLowerCase()}'),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: AppRadius.sm_,
                        border: Border.all(
                          color: AppColors.of(context).surfaceBorder,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add, size: 17),
                          SizedBox(width: 6),
                          Text('Añadir serie'),
                          Icon(Icons.arrow_drop_down, size: 17),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (!nonMass) ...[
                  // Keep weight/reps/RIR and set completion directly in view.
                  // References remain accessible without dominating every card.
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: ValueKey('workout_exercise_guidance_${widget.exIndex}'),
                      onPressed: () => setState(
                        () => _showGuidance = !_showGuidance,
                      ),
                      icon: Icon(
                        _showGuidance ? Icons.expand_less : Icons.expand_more,
                        size: 18,
                      ),
                      label: Text(
                        _showGuidance
                            ? 'Ocultar guía y progresión'
                            : 'Guía y progresión',
                        style: AppTypography.labelMedium,
                      ),
                    ),
                  ),
                  if (_showGuidance) ...[
                    ExerciseRepRangeNotice(
                      exerciseId: widget.workoutExercise.exerciseId,
                    ),
                    ExerciseIncrementControl(
                      exerciseId: widget.workoutExercise.exerciseId,
                    ),
                    if (!completed && AdaptiveRecovery.highEffort(workingSets)) ...[
                      const SizedBox(height: 8),
                      Text('Serie al límite: revisa la carga y deja margen en las siguientes series.',
                        style: AppTypography.bodySmall.copyWith(color: AppColors.of(context).warning)),
                    ],
                    if (unilateral && !mixedWorking && !sharedWeight) ...[
                      for (final side in [WorkoutSide.left, WorkoutSide.right]) ...[
                        const SizedBox(height: 10),
                        Text(side == WorkoutSide.left ? 'Lado izquierdo' : 'Lado derecho', style: AppTypography.labelMedium),
                        if ((side == WorkoutSide.left ? leftSuggestion : rightSuggestion) case final sideSuggestion?)
                          _ProgressionReferenceCard(
                            suggestion: sideSuggestion, unit: settings.weightUnit,
                            onApply: sideSuggestion.type == ProgressionType.increase && !completed ? () {
                              final latest = ref.read(activeWorkoutSideSuggestionsProvider(side))[widget.workoutExercise.exerciseId];
                              if (latest?.type != ProgressionType.increase || latest?.suggestedWeightKg != sideSuggestion.suggestedWeightKg) return;
                              ref.read(activeWorkoutProvider.notifier).applyUnilateralReferenceLoad(widget.exIndex, widget.workoutExercise.instanceId, sideSuggestion.suggestedWeightKg, side: side);
                            } : null,
                          )
                        else
                          const Text('Sin registros detallados suficientes para recomendar carga.'),
                      ],
                    ],
                    if (suggestion != null && (!unilateral || sharedWeight)) ...[
                      const SizedBox(height: 10),
                      _ProgressionReferenceCard(
                        suggestion: suggestion,
                        unit: settings.weightUnit,
                        onApply: suggestion.type==ProgressionType.increase&&!completed&&!unilateral?(){
                          final latest=ref.read(activeWorkoutSuggestionsProvider)[widget.workoutExercise.exerciseId];
                          if(latest==null||latest.type!=ProgressionType.increase||latest.suggestedWeightKg!=suggestion.suggestedWeightKg)return;
                          ref.read(activeWorkoutProvider.notifier).applyReferenceLoad(widget.exIndex,widget.workoutExercise.instanceId,latest.suggestedWeightKg);
                        }:unilateral && commonIncrease && suggestion.type == ProgressionType.increase && suggestion.suggestedWeightKg == leftSuggestion?.suggestedWeightKg && !completed ? () {
                          final left = ref.read(activeWorkoutSideSuggestionsProvider(WorkoutSide.left))[widget.workoutExercise.exerciseId];
                          final right = ref.read(activeWorkoutSideSuggestionsProvider(WorkoutSide.right))[widget.workoutExercise.exerciseId];
                          if (left == null || right == null || left.type != ProgressionType.increase || right.type != ProgressionType.increase || left.suggestedWeightKg != right.suggestedWeightKg || left.suggestedWeightKg != suggestion.suggestedWeightKg) return;
                          ref.read(activeWorkoutProvider.notifier).applyUnilateralReferenceLoad(widget.exIndex, widget.workoutExercise.instanceId, left.suggestedWeightKg);
                        }:null,
                      ),
                    ],
                  ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SetTypeBadge extends StatelessWidget {
  final WorkoutSetType type;

  const _SetTypeBadge({required this.type});

  @override
  Widget build(BuildContext context) {
    final color = switch (type) {
      WorkoutSetType.mobility => AppColors.of(context).info,
      WorkoutSetType.warmup => AppColors.of(context).warning,
      WorkoutSetType.approach => AppColors.of(context).gold,
      WorkoutSetType.working => AppColors.of(context).primary,
      WorkoutSetType.stretching => AppColors.of(context).success,
    };
    return Container(
      constraints: const BoxConstraints(minWidth: 26),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        type.shortLabel,
        textAlign: TextAlign.center,
        style: AppTypography.labelSmall.copyWith(color: color),
      ),
    );
  }
}

class _SetRow extends ConsumerStatefulWidget {
  final int exIndex;
  final String instanceId;
  final int setIndex;
  final WorkoutSet initialSet;
  final bool nonMass, showMode;
  final ValueChanged<WorkoutSide?> onRecordResistance;
  final bool isRirEnabled;
  final bool showRirColumn;
  final WeightUnit weightUnit;
  final bool vibrationEnabled;
  final WorkoutSet? prevSet;
  final bool unilateral;
  final UnilateralTarget unilateralTarget;
  final PreferredWorkoutSide preferredStartSide;
  final bool? sameWeightForBothSides;

  const _SetRow({
    super.key,
    required this.exIndex,
    required this.instanceId,
    required this.setIndex,
    required this.initialSet,
    required this.nonMass,
    required this.showMode,
    required this.onRecordResistance,
    required this.isRirEnabled,
    required this.showRirColumn,
    required this.weightUnit,
    required this.vibrationEnabled,
    required this.prevSet,
    required this.unilateral,
    required this.unilateralTarget,
    required this.preferredStartSide,
    this.sameWeightForBothSides,
  });

  @override
  ConsumerState<_SetRow> createState() => _SetRowState();
}

class _SetRowState extends ConsumerState<_SetRow> {
  late TextEditingController _weightCtrl;
  late TextEditingController _repsCtrl;
  late TextEditingController _rirCtrl;
  bool _weightFocused = false;
  bool _repsFocused = false;
  bool _rirFocused = false;
  final _bilateralNodes=List.generate(3,(_)=>FocusNode());
  final _sideNodes={for(final side in WorkoutSide.values)side:List.generate(3,(_)=>FocusNode())};
  List<FocusNode> get _bilateralFields=>[_bilateralNodes[0],_bilateralNodes[1],if(widget.isRirEnabled)_bilateralNodes[2]];

  String _fmt(double value) => value
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');

  String _displayWeight(double canonicalKg) {
    return _fmt(WeightConverter.displayWeight(canonicalKg, widget.weightUnit));
  }

  @override
  void initState() {
    super.initState();
    _weightCtrl = TextEditingController(
      text: _displayWeight(widget.initialSet.weight),
    );
    _repsCtrl = TextEditingController(
      text: widget.initialSet.reps == 0 ? '' : '${widget.initialSet.reps}',
    );
    _rirCtrl = TextEditingController(
      text: widget.initialSet.rir == null ? '' : '${widget.initialSet.rir}',
    );
  }

  @override
  void didUpdateWidget(_SetRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final unitChanged = oldWidget.weightUnit != widget.weightUnit;
    final weightChanged =
        oldWidget.initialSet.weight != widget.initialSet.weight;
    final repsChanged = oldWidget.initialSet.reps != widget.initialSet.reps;
    final rirChanged = oldWidget.initialSet.rir != widget.initialSet.rir;
    // Reflect the authoritative state after a completed set is reopened or
    // updated elsewhere. Do not overwrite a field while it is being typed.
    final completionChanged =
        oldWidget.initialSet.completed != widget.initialSet.completed;
    if (unitChanged || ((weightChanged || completionChanged) && !_weightFocused)) {
      final newText = _displayWeight(widget.initialSet.weight);
      if (_weightCtrl.text != newText) _weightCtrl.text = newText;
    }
    if ((repsChanged || completionChanged) && !_repsFocused) {
      final next = widget.initialSet.reps == 0
          ? ''
          : '${widget.initialSet.reps}';
      if (_repsCtrl.text != next) _repsCtrl.text = next;
    }
    if ((rirChanged || completionChanged) && !_rirFocused) {
      final next = widget.initialSet.rir == null
          ? ''
          : '${widget.initialSet.rir}';
      if (_rirCtrl.text != next) _rirCtrl.text = next;
    }
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    _repsCtrl.dispose();
    _rirCtrl.dispose();
    for(final node in [..._bilateralNodes,..._sideNodes.values.expand((nodes)=>nodes)]){node.dispose();}
    super.dispose();
  }

  WorkoutSet? _liveSet() => ref.read(activeWorkoutProvider.notifier).entrySet(
    widget.exIndex,widget.setIndex,instanceId:widget.instanceId,unilateral:widget.unilateral,setId:widget.initialSet.setId);

  WorkoutEntryValues _draft(WorkoutSet current)=>WorkoutEntryValues.draft(
    previous:WorkoutEntryValues.fromSet(current),weightText:_weightCtrl.text,
    repsText:_repsCtrl.text,rirText:_rirCtrl.text,
    displayedPreviousWeight:_displayWeight(current.weight),unit:widget.weightUnit,rirEnabled:widget.isRirEnabled);

  void _persistFields() {
    if(widget.unilateral)return;
    final current=_liveSet();
    if(current==null||current.resolved)return;
    final updated=_draft(current).applyTo(current);
    if(updated.weight==current.weight&&updated.reps==current.reps&&updated.rir==current.rir)return;
    ref.read(activeWorkoutProvider.notifier).updateSet(widget.exIndex,widget.setIndex,updated);
  }

  void _flushDebounce()=>_persistFields();
  void _onFieldChanged() => _persistFields();

  void _toggle() {
    final current=_liveSet();
    if(current==null||(!current.completed&&current.resolved))return;
    final notifier=ref.read(activeWorkoutProvider.notifier);
    if(current.completed){
      notifier.updateSet(widget.exIndex,widget.setIndex,current.copyWith(completed:false));
      return;
    }
    final entry=WorkoutEntryValues.completion(previous:WorkoutEntryValues.fromSet(current),
      weightText:_weightCtrl.text,repsText:_repsCtrl.text,rirText:_rirCtrl.text,
      displayedPreviousWeight:_displayWeight(current.weight),unit:widget.weightUnit,rirEnabled:widget.isRirEnabled);
    if(entry==null){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Revisa peso, repeticiones y RIR. Peso 0 válido; repeticiones mayores que cero.')));
      return;
    }
    if(notifier.recordBilateralEntry(widget.exIndex,widget.setIndex,instanceId:widget.instanceId,setId:widget.initialSet.setId,entry:entry)){
      MobileKeyboard.dismiss();
      if(widget.vibrationEnabled)HapticFeedback.mediumImpact();
    }
  }

  Future<void> _confirmRemoveSet() async {
    final session = ref.read(activeWorkoutProvider).session;
    if (session == null ||
        widget.exIndex >= session.exercises.length ||
        widget.setIndex >= session.exercises[widget.exIndex].sets.length) return;
    final exercise = session.exercises[widget.exIndex];
    if (exercise.instanceId != widget.instanceId ||
        exercise.sets[widget.setIndex].setId != widget.initialSet.setId ||
        exercise.sets[widget.setIndex].hasEvidence) return;
    final sessionId = session.id;
    final setId = widget.initialSet.setId;
    if (exercise.sets.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cada ejercicio necesita al menos una serie.')),
      );
      return;
    }
    final instanceId = exercise.instanceId;
    final exerciseId = exercise.exerciseId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.of(context).surfaceHigh,
        title: Text('Eliminar serie', style: AppTypography.headlineMedium),
        content: Text(
          '¿Deseas eliminar esta serie de ${widget.initialSet.setType.label.toLowerCase()}?',
          style: AppTypography.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('Eliminar', style: TextStyle(
              color: AppColors.of(context).error,
            )),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final live = ref.read(activeWorkoutProvider).session;
    if (live == null || live.id != sessionId ||
        widget.exIndex >= live.exercises.length ||
        live.exercises[widget.exIndex].instanceId != instanceId ||
        live.exercises[widget.exIndex].exerciseId != exerciseId ||
        widget.setIndex >= live.exercises[widget.exIndex].sets.length) return;
    ref.read(activeWorkoutProvider.notifier)
        .removePendingSeries(widget.exIndex, widget.setIndex, instanceId, setId);
  }

  Future<void> _applySeriesAction(String action) async {
    final original = ref.read(activeWorkoutProvider).session;
    if (original == null || widget.exIndex >= original.exercises.length ||
        original.exercises[widget.exIndex].instanceId != widget.instanceId) return;
    final sessionId = original.id;
    final exerciseId = original.exercises[widget.exIndex].exerciseId;
    final instanceId = widget.instanceId;
    final setId = widget.initialSet.setId;
    final mode = widget.unilateral ? SeriesRecordingMode.bilateral : SeriesRecordingMode.unilateral;
    if (action == 'mode') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cambiar modalidad de esta serie'),
          content: const Text('Solo afecta a esta sesión. Los valores pendientes de esta serie se reinician; no se convierten entre modalidades.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cambiar')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    final live = ref.read(activeWorkoutProvider).session;
    if (live == null || live.id != sessionId ||
        widget.exIndex >= live.exercises.length ||
        live.exercises[widget.exIndex].instanceId != instanceId ||
        live.exercises[widget.exIndex].exerciseId != exerciseId ||
        widget.setIndex >= live.exercises[widget.exIndex].sets.length ||
        live.exercises[widget.exIndex].sets[widget.setIndex].setId != setId) return;
    final notifier = ref.read(activeWorkoutProvider.notifier);
    final side = action.endsWith('_left') ? WorkoutSide.left :
        action.endsWith('_right') ? WorkoutSide.right : null;
    if (action == 'mode') {
      notifier.changeSeriesMode(widget.exIndex, widget.setIndex, instanceId, setId,
        mode);
    } else if (action == 'pending' || action.startsWith('restore_')) {
      notifier.restoreSeries(widget.exIndex, widget.setIndex, instanceId, setId, side: side);
    } else if (action == 'skipped' || action.startsWith('omit_')) {
      notifier.omitSeries(widget.exIndex, widget.setIndex, instanceId, setId, side: side);
    } else if (action == 'failed') {
      notifier.markSeriesFailed(widget.exIndex, widget.setIndex, instanceId, setId);
    }
  }

  Widget _outcomeMenu(bool done) => AppContextMenu<String>(
                        key: ValueKey('set_outcome_${widget.exIndex}_${widget.setIndex}'),
                        tooltip: 'Acciones de la serie',
                        icon: Icon(Icons.more_horiz,
                          color: switch (widget.initialSet.recordedOutcome) {
                            'skipped' => AppColors.of(context).warning,
                            'failed' => AppColors.of(context).error,
                            _ => AppColors.of(context).textSecondary,
                          },
                        ),
                        iconSize: 21,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                        onSelected: (outcome) {
                          if (outcome == 'delete') {
                            _confirmRemoveSet();
                            return;
                          }
                          _applySeriesAction(outcome);
                        },
                        itemBuilder: (_) => [
                          if (!widget.initialSet.hasEvidence)
                            PopupMenuItem(value: 'mode', child: AppMenuLabel(
                              icon: Icons.compare_arrows,
                              label: widget.unilateral ? 'Cambiar a bilateral' : 'Cambiar a unilateral',
                            )),
                          if (!widget.initialSet.resolved)
                            PopupMenuItem(value: 'skipped', child: AppMenuLabel(icon: Icons.remove_circle_outline,
                              label: widget.initialSet.hasRecordedWork ? 'Omitir lado pendiente' : 'Omitir serie')),
                          if (widget.unilateral && !done && widget.initialSet.recordedOutcome == null)
                            for (final side in WorkoutSide.values)
                              if (!widget.initialSet.completedForSide(side) && !widget.initialSet.omittedForSide(side))
                                PopupMenuItem(value: 'omit_${side.name}', child: AppMenuLabel(icon: Icons.remove_circle_outline, label: 'Omitir ${side.label.toLowerCase()}')),
                          if (widget.initialSet.leftOmitted || widget.initialSet.rightOmitted)
                            for (final side in WorkoutSide.values)
                              if (widget.initialSet.omittedForSide(side))
                                PopupMenuItem(value: 'restore_${side.name}', child: AppMenuLabel(icon: Icons.undo, label: 'Reabrir ${side.label.toLowerCase()}')),
                          if (!done && (widget.initialSet.recordedOutcome != null ||
                              widget.initialSet.leftOmitted || widget.initialSet.rightOmitted))
                            const PopupMenuItem(value: 'pending', child: AppMenuLabel(icon: Icons.undo, label: 'Reabrir serie')),
                          if (!widget.initialSet.hasEvidence)
                            const PopupMenuItem(value: 'failed', child: AppMenuLabel(icon: Icons.flag_outlined, label: 'Marcar fallida')),
                          PopupMenuItem(
                            enabled: !widget.initialSet.hasEvidence,
                            value: 'delete',
                            child: AppMenuLabel(icon: Icons.delete_outline, label: 'Eliminar serie', destructive: true),
                            // A recorded set must not be deleted by this action.
                          ),
                        ],
                      );

  Widget _resistanceSeries(BuildContext context) {
    final set = widget.initialSet;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        _SetTypeBadge(type: set.setType),
        const SizedBox(width: 6),
        Expanded(child: Text('${widget.setIndex + 1} · ${widget.unilateral ? 'Unilateral' : 'Bilateral'}',
          style: AppTypography.labelSmall)),
        _outcomeMenu(set.completed),
      ]),
      if (widget.unilateral && set.completed && !set.hasDetailedSideData)
        Text('Registro compartido · Ajuste ${set.resistanceLabel ?? 'sin identificar'} · ${set.reps} reps')
      else for (final side in <WorkoutSide?>[if (widget.unilateral) ...WorkoutSide.values else null])
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(side?.label ?? 'Nivel o ajuste'),
          subtitle: Text(
            (side == null ? set.completed : set.completedForSide(side))
              ? 'Ajuste ${(side == null ? set.resistanceLabel : side == WorkoutSide.left ? set.leftResistanceLabel : set.rightResistanceLabel) ?? 'sin identificar'} · ${side == null ? set.reps : set.repsForSide(side)} reps'
              : set.recordedOutcome == 'failed' ? 'Fallida'
              : set.recordedOutcome == 'skipped' || (side != null && set.omittedForSide(side)) ? 'Omitida'
              : 'Sin registrar',
          ),
          trailing: (side == null ? set.completed : set.completedForSide(side))
              ? const Icon(Icons.check_circle_outline)
              : set.resolved || set.recordedOutcome != null || (side != null && set.omittedForSide(side))
                ? null
                : TextButton(onPressed: () => widget.onRecordResistance(side), child: const Text('Registrar')),
        ),
    ]);
  }

  Widget _unilateralRow(BuildContext context) {
    final set=widget.initialSet;
    final bool defaultSameWeight = ref.watch(
      settingsProvider.select((s) => s.unilateralSameWeightByDefault),
    );
    final bool settings = widget.sameWeightForBothSides ?? defaultSameWeight;
    final order=widget.preferredStartSide==PreferredWorkoutSide.right
      ? const [WorkoutSide.right,WorkoutSide.left] : const [WorkoutSide.left,WorkoutSide.right];
    final fields=[for(final side in order)if(!set.completed&&!set.completedForSide(side)&&!set.omittedForSide(side)&&set.recordedOutcome==null)...[
      if(!settings||!set.completedForSide(side==WorkoutSide.left?WorkoutSide.right:WorkoutSide.left))_sideNodes[side]![0],
      _sideNodes[side]![1],if(widget.isRirEnabled)_sideNodes[side]![2],
    ]];
    return KeyboardFieldGroup(fields:fields,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[
        _SetTypeBadge(type:set.setType),
        const SizedBox(width:4),
        Text('${widget.setIndex+1}',style:AppTypography.labelSmall),
        const SizedBox(width:8),
        Expanded(child:Text(set.completed && !set.hasDetailedSideData ? 'Unilateral · compartido' : 'Unilateral · ${(set.leftCompleted?1:0)+(set.rightCompleted?1:0)}/2',
          style:AppTypography.labelSmall)),
        _outcomeMenu(set.completed),
      ]),
      if(widget.prevSet case final previous? when previous.completed && !previous.hasDetailedSideData)
        Text('Registro previo sin desglose: ${_compactPrevious(previous.performanceWeight,previous.performanceReps,widget.weightUnit)}',style:AppTypography.labelSmall),
      if (set.completed && !set.hasDetailedSideData)
        Text('Registro compartido · ${_compactPrevious(set.performanceWeight,set.performanceReps,widget.weightUnit)}',
          style: AppTypography.bodySmall)
      else for(final side in order)
        _UnilateralSideRow(
          key:ValueKey(side),
          side:side,set:set,previous:widget.prevSet,
          exerciseIndex:widget.exIndex,setIndex:widget.setIndex,instanceId:widget.instanceId,
          nodes:_sideNodes[side]!,fields:fields,
          weightUnit:widget.weightUnit,showRir:widget.showRirColumn,
          enableRir:widget.isRirEnabled,sameWeight:settings,
          vibration:widget.vibrationEnabled,
        ),
      if (set.leftOmitted || set.rightOmitted)
        Text('Lado omitido: ${[if (set.leftOmitted) 'Izquierda', if (set.rightOmitted) 'Derecha'].join(', ')}',
          style: AppTypography.labelSmall.copyWith(color: AppColors.of(context).textSecondary)),
      if(set.recordedOutcome=='skipped'||set.recordedOutcome=='failed')
        Text(set.recordedOutcome=='skipped'?'Serie omitida':'Serie fallida',
          style:AppTypography.labelSmall.copyWith(color:AppColors.of(context).textSecondary)),
      const SizedBox(height:8),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final done = widget.initialSet.completed;
    final editable = !widget.initialSet.resolved;
    if (widget.nonMass) return _resistanceSeries(context);
    if (widget.unilateral) return GestureDetector(onLongPress: _confirmRemoveSet, child: _unilateralRow(context));
    if (!done && !editable) {
      return Row(children: [
        _SetTypeBadge(type: widget.initialSet.setType),
        const SizedBox(width: 8),
        Expanded(child: Text('${widget.setIndex + 1} · ${widget.initialSet.recordedOutcome == 'failed' ? 'Fallida' : 'Omitida'}',
          style: AppTypography.bodySmall.copyWith(color: AppColors.of(context).textSecondary))),
        _outcomeMenu(done),
      ]);
    }
    String prevText = '-';
    if (widget.prevSet?.completed == true) {
      final prevW = WeightConverter.displayWeight(
        widget.prevSet!.weight,
        widget.weightUnit,
      );
      prevText = '${_fmt(prevW)}×${widget.prevSet!.reps}';
    }

    return KeyboardFieldGroup(fields:editable?_bilateralFields:const <FocusNode>[],child:GestureDetector(
      onLongPress: _confirmRemoveSet,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 5),
        padding: const EdgeInsets.symmetric(vertical: 3),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: AppRadius.sm_,
        ),
        child: Column(
          children: [
            if (widget.showMode)
              Align(alignment: Alignment.centerLeft, child: Text('Bilateral', style: AppTypography.labelSmall)),
            Row(
              children: [
                SizedBox(
                  width:44,
                  child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Row(
                    children: [
                      Tooltip(
                        message: 'Serie de ${widget.initialSet.setType.label.toLowerCase()}',
                        child: _SetTypeBadge(type: widget.initialSet.setType),
                      ),
                      const SizedBox(width: 4),
                      Text('${widget.setIndex + 1}',
                        style: AppTypography.labelSmall),
                    ],
                  )),
                ),
                if (_inlineSetHistory(context))
                  Expanded(
                    flex: 3,
                    child: _previousCell(context,prevText),
                  ),
                Expanded(
                  flex: 2,
                  child: _MinimalCell(
                    controller: _weightCtrl,
                    focusNode:_bilateralNodes[0],fields:_bilateralFields,
                    accessibilityLabel: 'Peso de la serie ${widget.setIndex + 1} en ${widget.weightUnit.label}',
                    enabled: editable,
                    done: done,
                    onChanged: (_) => _onFieldChanged(),
                    onEditingComplete: _flushDebounce,
                    onFocusChanged: (focused) => _weightFocused = focused,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: _MinimalCell(
                    controller: _repsCtrl,
                    focusNode:_bilateralNodes[1],fields:_bilateralFields,
                    accessibilityLabel: 'Repeticiones de la serie ${widget.setIndex + 1}',
                    integerOnly: true,
                    enabled: editable,
                    done: done,
                    onChanged: (_) => _onFieldChanged(),
                    onEditingComplete: _flushDebounce,
                    onFocusChanged: (focused) => _repsFocused = focused,
                  ),
                ),
                if (widget.showRirColumn)
                  Expanded(
                    flex: 2,
                    child: widget.isRirEnabled
                        ? _MinimalCell(
                            controller: _rirCtrl,
                    focusNode:_bilateralNodes[2],fields:_bilateralFields,
                            accessibilityLabel: 'Repeticiones en reserva de la serie ${widget.setIndex + 1}',
                            integerOnly: true,
                            enabled: editable,
                            done: done,
                            hint: '-',
                            onChanged: (_) => _onFieldChanged(),
                            onEditingComplete: _flushDebounce,
                            onFocusChanged: (focused) => _rirFocused = focused,
                          )
                        : const SizedBox.shrink(),
                  ),
                SizedBox(
                  width:88,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                        IconButton(
                          key: ValueKey('workout_set_toggle_${widget.exIndex}_${widget.setIndex}'),
                          tooltip: done ? 'Marcar serie pendiente' : 'Completar serie',
                          onPressed: done || editable ? _toggle : null,
                          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          icon: AppCompletionMark(completed:done),
                        ),
                      _outcomeMenu(done),
                    ],
                  ),
                ),
              ],
            ),
            if (!_inlineSetHistory(context) &&
                widget.prevSet?.completed == true)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 2, 0, 4),
                  child: Text(
                    prevText,
                    style: AppTypography.labelSmall.copyWith(
                      color: AppColors.of(context).textSecondary,
                    ),
                  ),
                ),
              ),
            if (widget.initialSet.recordedOutcome == 'skipped' ||
                widget.initialSet.recordedOutcome == 'failed')
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 0, 3),
                  child: Text(
                    widget.initialSet.recordedOutcome == 'skipped'
                        ? 'Serie omitida'
                        : 'Serie fallida',
                    style: AppTypography.labelSmall.copyWith(
                      color: widget.initialSet.recordedOutcome == 'skipped'
                          ? AppColors.of(context).warning
                          : AppColors.of(context).error,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ));
  }
}

/// The same row is used by both workout modes; Core owns edits/completion.
class _UnilateralSideRow extends ConsumerStatefulWidget {
  const _UnilateralSideRow({super.key,required this.side,required this.set,
    required this.previous,required this.exerciseIndex,required this.setIndex,
    required this.weightUnit,required this.showRir,required this.enableRir,
    required this.sameWeight,required this.vibration,required this.instanceId,required this.nodes,required this.fields});
  final WorkoutSide side;
  final WorkoutSet set;
  final WorkoutSet? previous;
  final int exerciseIndex,setIndex;
  final String instanceId;
  final List<FocusNode> nodes,fields;
  final WeightUnit weightUnit;
  final bool showRir,enableRir,sameWeight,vibration;
  @override
  ConsumerState<_UnilateralSideRow> createState()=>_UnilateralSideRowState();
}

class _UnilateralSideRowState extends ConsumerState<_UnilateralSideRow> {
  final _weight=TextEditingController(),_reps=TextEditingController(),_rir=TextEditingController();
  final _focused=[false,false,false];
  String _format(double v)=>v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'),'').replaceFirst(RegExp(r'\.$'),'');
  String _load(WorkoutSet s)=>_format(WeightConverter.displayWeight(s.weightForSide(widget.side),widget.weightUnit));
  List<String> _values()=>[
    _load(widget.set), '${widget.set.repsForSide(widget.side)}',
    widget.set.rirForSide(widget.side)?.toString()??'',
  ];
  void _sync({bool force=false,WorkoutSet? previous}){
    final values=_values(),controllers=[_weight,_reps,_rir];
    final changed=previous==null?[true,true,true]:[
      previous.weightForSide(widget.side)!=widget.set.weightForSide(widget.side),
      previous.repsForSide(widget.side)!=widget.set.repsForSide(widget.side),
      previous.rirForSide(widget.side)!=widget.set.rirForSide(widget.side),
    ];
    for(var i=0;i<controllers.length;i++){
      if((force||(!_focused[i]&&changed[i]))&&controllers[i].text!=values[i])controllers[i].text=values[i];
    }
  }
  @override
  void initState(){super.initState();_sync(force:true);}
  @override
  void didUpdateWidget(_UnilateralSideRow oldWidget){
    super.didUpdateWidget(oldWidget);
    _sync(previous:oldWidget.set,force:oldWidget.weightUnit!=widget.weightUnit ||
      oldWidget.set.completedForSide(widget.side)!=widget.set.completedForSide(widget.side));
    final other=widget.side==WorkoutSide.left?WorkoutSide.right:WorkoutSide.left;
    if(widget.sameWeight&&widget.set.completedForSide(other)&&_weight.text!=_load(widget.set)){
      _weight.text=_load(widget.set);
    }
  }
  @override
  void dispose(){_weight.dispose();_reps.dispose();_rir.dispose();super.dispose();}
  WorkoutSet? _liveSet()=>ref.read(activeWorkoutProvider.notifier).entrySet(widget.exerciseIndex,
    widget.setIndex,instanceId:widget.instanceId,unilateral:true,setId:widget.set.setId);
  void _save(){
    final current=_liveSet();
    if(current==null||current.completedForSide(widget.side)||current.omittedForSide(widget.side)||current.recordedOutcome!=null)return;
    final entry=WorkoutEntryValues.draft(previous:WorkoutEntryValues.fromSet(current,side:widget.side),
      weightText:_weight.text,repsText:_reps.text,rirText:_rir.text,
      displayedPreviousWeight:_load(current),unit:widget.weightUnit,rirEnabled:widget.enableRir);
    ref.read(activeWorkoutProvider.notifier).editUnilateralSide(
      widget.exerciseIndex,widget.setIndex,widget.side,weight:entry.weight,reps:entry.reps,rir:entry.rir);
  }
  void _complete(){
    final current=_liveSet();
    if(current==null||current.omittedForSide(widget.side)||current.recordedOutcome!=null)return;
    final notifier=ref.read(activeWorkoutProvider.notifier);
    WorkoutEntryValues? entry;
    if(!current.completedForSide(widget.side)){
      final other=widget.side==WorkoutSide.left?WorkoutSide.right:WorkoutSide.left;
      final locked=widget.sameWeight&&current.completedForSide(other);
      entry=WorkoutEntryValues.completion(previous:WorkoutEntryValues.fromSet(current,side:widget.side),
        weightText:locked?_load(current):_weight.text,repsText:_reps.text,rirText:_rir.text,
        displayedPreviousWeight:_load(current),unit:widget.weightUnit,rirEnabled:widget.enableRir);
      if(entry==null){
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Revisa peso, repeticiones y RIR de este lado.')));
        return;
      }
    }
    if(notifier.toggleUnilateralSide(widget.exerciseIndex,widget.setIndex,
      left:widget.side==WorkoutSide.left,useSideValues:true,entry:entry,instanceId:widget.instanceId)){
      MobileKeyboard.dismiss();
      if(widget.vibration)HapticFeedback.selectionClick();
    }
  }
  @override
  Widget build(BuildContext context){
    final done=widget.set.completedForSide(widget.side);
    final omitted=widget.set.omittedForSide(widget.side)||widget.set.recordedOutcome=='skipped';
    if (omitted || widget.set.recordedOutcome == 'failed') {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(widget.side.label),
        trailing: Text(omitted ? 'Omitida' : 'Fallida', style: AppTypography.bodySmall),
      );
    }
    final other=widget.side==WorkoutSide.left?WorkoutSide.right:WorkoutSide.left;
    final weightLocked=widget.sameWeight&&widget.set.completedForSide(other);
    final previous=widget.previous;
    final history=previous==null||!previous.completedForSide(widget.side)||
        !(widget.side==WorkoutSide.left?previous.hasLeftSideData:previous.hasRightSideData)
      ? null : _compactPrevious(previous.weightForSide(widget.side),previous.repsForSide(widget.side),widget.weightUnit);
    Widget cell(TextEditingController controller,int index,String label,{bool integer=false,bool enabled=true})=>
      _MinimalCell(controller:controller,focusNode:widget.nodes[index],fields:widget.fields,accessibilityLabel:'$label · ${widget.side.label} · serie ${widget.setIndex+1}',
        integerOnly:integer,enabled:enabled&&!done,done:done,onChanged:(_)=>_save(),
        onEditingComplete:_save,onFocusChanged:(v)=>_focused[index]=v);
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[
        SizedBox(width:44,child:Text(widget.side.shortLabel,semanticsLabel:widget.side.label,style:AppTypography.labelMedium)),
        if(_inlineSetHistory(context)) Expanded(flex:3,child:_previousCell(context,history)),
        Expanded(flex:2,child:cell(_weight,0,'Peso en ${widget.weightUnit.label}',enabled:!weightLocked)),
        Expanded(flex:2,child:cell(_reps,1,'Repeticiones',integer:true)),
        if(widget.showRir)Expanded(flex:2,child:widget.enableRir?cell(_rir,2,'RIR',integer:true):const SizedBox()),
        SizedBox(width:88,child:Align(alignment:Alignment.centerRight,child:IconButton(
          tooltip:done?'Reabrir ${widget.side.label}':'Completar ${widget.side.label}',
          onPressed:_complete,
          constraints:const BoxConstraints(minWidth:44,minHeight:44),
          icon:AppCompletionMark(completed:done),
        ))),
      ]),
      if(!_inlineSetHistory(context)&&history!=null) _previousCell(context,history,align:TextAlign.start),
    ]);
  }
}

// Preserve full-size input controls on very narrow screens or large text.
bool _inlineSetHistory(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 375 &&
    MediaQuery.textScalerOf(context).scale(13) <= 16.25;

String _compactPrevious(double kg,int reps,WeightUnit unit) {
  final value=WeightConverter.displayWeight(kg,unit);
  final label=value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'),'');
  return '$label×$reps';
}

Widget _previousCell(BuildContext context,String? value,{TextAlign align=TextAlign.center}) =>
    Semantics(label:value==null?'Sin registro anterior':'Anterior: $value',
      excludeSemantics:true,
      child:Text(value??'—',textAlign:align,maxLines:1,overflow:TextOverflow.ellipsis,
        style:AppTypography.labelSmall.copyWith(color:AppColors.of(context).textSecondary)));

class _MinimalCell extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final List<FocusNode> fields;
  final bool enabled;
  final bool done;
  final String hint;
  final String accessibilityLabel;
  final bool integerOnly;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onEditingComplete;
  final ValueChanged<bool>? onFocusChanged;

  const _MinimalCell({
    required this.controller,
    required this.focusNode,
    required this.fields,
    required this.enabled,
    required this.done,
    this.hint = '-',
    required this.accessibilityLabel,
    this.integerOnly = false,
    this.onChanged,
    this.onEditingComplete,
    this.onFocusChanged,
  });

  @override
  State<_MinimalCell> createState() => _MinimalCellState();
}

class _MinimalCellState extends State<_MinimalCell> {
  FocusNode get _focusNode=>widget.focusNode;
  bool _isFocused=false;

  void _focusChanged(){
    if(!mounted)return;
    final focused=_focusNode.hasFocus;
    widget.onFocusChanged?.call(focused);
    setState(()=>_isFocused=focused);
  }
  @override
  void initState(){super.initState();_focusNode.addListener(_focusChanged);}
  @override
  void didUpdateWidget(_MinimalCell oldWidget){
    super.didUpdateWidget(oldWidget);
    if(oldWidget.focusNode!=widget.focusNode){
      oldWidget.focusNode.removeListener(_focusChanged);
      _focusNode.addListener(_focusChanged);
      _isFocused=_focusNode.hasFocus;
    }
  }
  @override
  void dispose(){_focusNode.removeListener(_focusChanged);super.dispose();}

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: widget.done
                ? Colors.transparent
                : _isFocused
                ? AppColors.of(context).primary
                : AppColors.of(context).textSecondary.withValues(alpha: 0.3),
            width: _isFocused ? 2 : 1,
          ),
        ),
      ),
      child: Semantics(
        label: widget.accessibilityLabel,
        child: TextFormField(
        focusNode: _focusNode,
        controller: widget.controller,
        textAlign: TextAlign.center,
        keyboardType: widget.integerOnly
            ? TextInputType.number
            : const TextInputType.numberWithOptions(decimal: true),
        inputFormatters:[NumericDraftFormatter(integer:widget.integerOnly)],
        textInputAction:widget.fields.isNotEmpty&&widget.fields.last!=_focusNode?TextInputAction.next:TextInputAction.done,
        scrollPadding:const EdgeInsets.all(64),
        style: AppTypography.monoMedium.copyWith(
          color: widget.done
              ? AppColors.of(context).textSecondary
              : AppColors.of(context).textPrimary,
        ),
        decoration: InputDecoration(
          border: InputBorder.none,
          enabledBorder:InputBorder.none,focusedBorder:InputBorder.none,disabledBorder:InputBorder.none,
          filled: false,
          hintText: widget.hint,
          hintStyle: AppTypography.monoMedium.copyWith(
            color: AppColors.of(context).textDisabled,
          ),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 7),
        ),
        enabled: widget.enabled,
        onChanged: widget.onChanged,
        onEditingComplete: () {
          widget.onEditingComplete?.call();
          KeyboardFieldNavigation.next(_focusNode,widget.fields);
        },
        onTapOutside: (_) {
          widget.onEditingComplete?.call();
          _focusNode.unfocus();
        },
        ),
      ),
    );
  }
}

class _ProgressionReferenceCard extends StatelessWidget {
  final ProgressionSuggestion suggestion;
  final WeightUnit unit;
  final VoidCallback? onApply;

  const _ProgressionReferenceCard({
    required this.suggestion,
    required this.unit,
    this.onApply,
  });

  @override
  Widget build(BuildContext context) {
    final color = _progressionColor(context, suggestion);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AppRadius.sm_,
        border: Border.all(color: AppColors.of(context).cardBorder(color.withValues(alpha: 0.25))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(_progressionIcon(suggestion), color: color, size: 18),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  FitnessFormatter.progressionTitle(suggestion),
                  style: AppTypography.labelMedium.copyWith(color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            FitnessFormatter.progressionExplanation(suggestion),
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.of(context).textSecondary,
              height: 1.35,
            ),
          ),
          if (suggestion.type != ProgressionType.insufficientData) ...[
            const SizedBox(height: 5),
            Text(
              'Referencia: ${FitnessFormatter.formatProgressionTarget(suggestion.suggestedWeightKg, suggestion.suggestedRepsMin, suggestion.suggestedRepsMax, unit)}',
              style: AppTypography.bodySmall.copyWith(color: color),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            FitnessFormatter.progressionEvidence(suggestion),
            style: AppTypography.labelSmall.copyWith(
              color: AppColors.of(context).textDisabled,
            ),
          ),
          const SizedBox(height: 4),
          if(onApply!=null)TextButton(onPressed:onApply,child:const Text('Usar carga en series pendientes')),
          Text(
            FitnessFormatter.progressionSafetyNote,
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.of(context).textDisabled,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

Color _progressionColor(
  BuildContext context,
  ProgressionSuggestion suggestion,
) {
  if (suggestion.reason == ProgressionReason.recoveryCaution ||
      suggestion.reason == ProgressionReason.effortTooHigh) {
    return AppColors.of(context).warning;
  }
  return switch (suggestion.type) {
    ProgressionType.increase => AppColors.of(context).success,
    ProgressionType.maintain => AppColors.of(context).info,
    ProgressionType.deload => AppColors.of(context).warning,
    ProgressionType.insufficientData => AppColors.of(context).textSecondary,
  };
}

IconData _progressionIcon(ProgressionSuggestion suggestion) {
  return switch (suggestion.type) {
    ProgressionType.increase => Icons.trending_up,
    ProgressionType.maintain => Icons.horizontal_rule_rounded,
    ProgressionType.deload => Icons.south_rounded,
    ProgressionType.insufficientData => Icons.more_horiz_rounded,
  };
}

