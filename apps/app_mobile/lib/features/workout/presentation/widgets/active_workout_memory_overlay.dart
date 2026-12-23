import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/tools/application/training_tools.dart';
import 'package:gym_tracker/features/tools/presentation/training_tools_page.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/workout/application/active_workout_suggestions_provider.dart';
import 'package:core/features/workout/application/exercise_performance_memory.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/quick_set_entry_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Gives each exercise a direct entry into its own previous-performance tools.
/// Memory never floats over set inputs or the permanent Finish action.
class ActiveWorkoutMemoryAccess extends InheritedWidget {
  const ActiveWorkoutMemoryAccess({
    super.key,
    required this.openForExercise,
    required super.child,
  });

  final void Function(String instanceId) openForExercise;

  static ActiveWorkoutMemoryAccess? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ActiveWorkoutMemoryAccess>();

  @override
  bool updateShouldNotify(ActiveWorkoutMemoryAccess oldWidget) =>
      openForExercise != oldWidget.openForExercise;
}

/// Route boundary for contextual exercise memory and quick-entry actions.
class ActiveWorkoutMemoryOverlay extends ConsumerStatefulWidget {
  const ActiveWorkoutMemoryOverlay({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ActiveWorkoutMemoryOverlay> createState() =>
      _ActiveWorkoutMemoryOverlayState();
}

class _ActiveWorkoutMemoryOverlayState
    extends ConsumerState<ActiveWorkoutMemoryOverlay> {

  /// A modal sheet keeps memory tools reachable without a floating panel
  /// covering the rest countdown, set inputs or the Finish action.
  bool _memoryOpen=false;
  Future<void> _openCompactMemory(String requestedInstanceId) async {
    if(_memoryOpen)return;
    _memoryOpen=true;
    try {
    await BottomActionSheet.open<void>(context: context, builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, refreshSheet) => Consumer(
          builder: (sheetContext, sheetRef, _) {
            final session = sheetRef.watch(
              activeWorkoutProvider.select((state) => state.session),
            );
            if (session == null || session.exercises.isEmpty) {
              return AppSheetFrame(title:'Memoria del ejercicio',closeTooltip:'Cerrar memoria',onClose:()=>Navigator.of(sheetContext).pop(),content:const Text('No hay una sesión activa.'));
            }
            // Resolve by stable instance id, not by mutable list index.
            // Reordering exercises while a sheet is open cannot show memory
            // for a different exercise.
            final exerciseIndex = session.exercises.indexWhere(
              (item) => item.instanceId == requestedInstanceId,
            );
            if (exerciseIndex < 0) {
              // The selected exercise was deleted during this session.
              // Never silently display another exercise's performance.
              return AppSheetFrame(title:'Memoria del ejercicio',closeTooltip:'Cerrar memoria',onClose:()=>Navigator.of(sheetContext).pop(),content:const Text('Este ejercicio ya no está en la sesión.'));
            }
            final exercise = session.exercises[exerciseIndex];
            final memory = sheetRef.watch(
              activeWorkoutExerciseMemoryProvider.select(
                (items) => items[exercise.exerciseId],
              ),
            );
            if(EquipmentIdentity.isNonMass(exercise.exerciseId))return AppSheetFrame(title:'Memoria del equipamiento',onClose:()=>Navigator.pop(sheetContext),content:Column(mainAxisSize:MainAxisSize.min,children:[
              Text(exercise.exerciseNameSnapshot),
              if(memory==null)const Text('Sin registros anteriores para este ajuste.')
              else for(final set in memory.completedWorkingSets)Text(FitnessFormatter.formatRecordedSet(set,WeightUnit.kg)),
              const Text('Los ajustes no se comparan ni se convierten en peso.'),
            ]));
            final previousSession = sheetRef.watch(
              activeWorkoutPreviousSessionProvider,
            );
            final previousAligned = _findExercise(
              previousSession,
              exercise.instanceId,
            );
            final settings = sheetRef.watch(gymProfilesProvider).settingsFor(exercise.exerciseId,sheetRef.watch(settingsProvider));
            final canUndo = sheetRef.watch(
              activeWorkoutProvider.select((state) => state.canUndo),
            );
            final recommendedSide = exercise.hasUnilateralSeries
                ? _recommendedSide(sheetRef, exerciseIndex, exercise)
                : null;

            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Memoria del ejercicio',
                            style: Theme.of(sheetContext).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cerrar memoria',
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    _buildPanel(
                      sheetContext,
                      exerciseIndex: exerciseIndex,
                      exercise: exercise,
                      memory: memory,
                      previousAligned: previousAligned,
                      settings: settings,
                      recommendedSide: recommendedSide,
                      canUndo: canUndo,
                      onRefresh: () => refreshSheet(() {}),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    } finally {_memoryOpen=false;}
  }

  @override
  Widget build(BuildContext context) {
    // The contextual launcher lives in each exercise header, inside normal
    // layout flow. The sheet still supports previous sets, 1RM, quick entry
    // and undo without obscuring table cells or the Finish button.
    return ActiveWorkoutMemoryAccess(
      openForExercise: (instanceId) {
        FocusManager.instance.primaryFocus?.unfocus();
        _openCompactMemory(instanceId);
      },
      child: widget.child,
    );
  }

  Widget _buildPanel(
    BuildContext context, {
    required int exerciseIndex,
    required WorkoutExercise exercise,
    required ExercisePerformanceMemoryEntry? memory,
    required WorkoutExercise? previousAligned,
    required SettingsState settings,
    required WorkoutSide? recommendedSide,
    required bool canUndo,
    VoidCallback? onRefresh,
  }) {
    Exercise definition=Exercise(id:exercise.exerciseId,name:exercise.exerciseNameSnapshot,
      muscleGroup:exercise.muscleGroupSnapshot);
    for(final item in ref.read(exerciseListProvider)){
      if(item.id==exercise.exerciseId){definition=item;break;}
    }
    final advice=ExerciseToolAdvisor.forExercise(definition).primary;
    final reference=TrainingToolReference.forExercise(exercise,memory);
    return Material(
      elevation: settings.performanceMode == PerformanceMode.savings ? 0 : 8,
      borderRadius: BorderRadius.circular(14),
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (memory != null) ...[
                  const Icon(Icons.history, size: 18),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _memoryLabel(memory, settings.weightUnit),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (recommendedSide != null)
                          Text(
                            'Lado inicial: ${recommendedSide.label}',
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Usar última vez',
                    onPressed: previousAligned == null
                        ? null
                        : () => ref
                            .read(activeWorkoutProvider.notifier)
                            .applyPreviousExercise(
                              exerciseIndex,
                              previousAligned,
                            ),
                    icon: const Icon(Icons.history_toggle_off),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Copiar serie anterior',
                    onPressed: () => _copyFirstPending(
                      ref,
                      exerciseIndex,
                      exercise,
                    ),
                    icon: const Icon(Icons.copy_rounded),
                  ),
                ] else ...[
                  Expanded(
                    child: Text(
                      exercise.exerciseNameSnapshot,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
                if (QuickSetEntryDialog.canOpen(exercise)) IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Entrada rápida peso → reps → RIR',
                  onPressed: exercise.resolved
                      ? null
                      : () => QuickSetEntryDialog.show(
                            context,
                            ref,
                            exerciseIndex: exerciseIndex,
                            exercise: exercise,
                            settings: settings,
                          ),
                  icon: const Icon(Icons.keyboard_alt_outlined),
                ),
                if(advice.contains(TrainingToolKind.oneRm)) Semantics(
                  button: true,
                  label: '1RM del ejercicio activo',
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip:'Calculadora 1RM',
                    onPressed: () {
                      OneRmTool.show(context,exerciseId:exercise.exerciseId,
                        weightKg:reference?.performanceWeight,reps:reference?.performanceReps);
                      onRefresh?.call();
                    },
                    icon: const Icon(Icons.calculate_outlined),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Deshacer última acción',
                  onPressed: canUndo
                      ? () => ref
                          .read(activeWorkoutProvider.notifier)
                          .undoLastAction()
                      : null,
                  icon: const Icon(Icons.undo_rounded),
                ),

              ],
            ),
          ],
        ),
      ),
    );
  }

  static WorkoutSide? _recommendedSide(
    WidgetRef ref,
    int exerciseIndex,
    WorkoutExercise exercise,
  ) {
    for (var setIndex = 0; setIndex < exercise.sets.length; setIndex++) {
      if (!exercise.sets[setIndex].resolved &&
          exercise.usesUnilateralTracking(exercise.sets[setIndex])) {
        return ref
            .read(activeWorkoutProvider.notifier)
            .recommendedUnilateralFirstSide(exerciseIndex, setIndex);
      }
    }
    return null;
  }

  static WorkoutExercise? _findExercise(
    WorkoutSession? session,
    String instanceId,
  ) {
    if (session == null) return null;
    for (final exercise in session.exercises) {
      if (exercise.instanceId == instanceId) return exercise;
    }
    return null;
  }

  static void _copyFirstPending(
    WidgetRef ref,
    int exerciseIndex,
    WorkoutExercise exercise,
  ) {
    for (var index = 1; index < exercise.sets.length; index++) {
      final set = exercise.sets[index];
      if (set.hasEvidence) continue;
      if (ref
          .read(activeWorkoutProvider.notifier)
          .copyPreviousSet(exerciseIndex, index)) {
        return;
      }
    }
  }

  static String _memoryLabel(
    ExercisePerformanceMemoryEntry entry,
    WeightUnit unit,
  ) {
    final latest = entry.latestRepresentativeSet;
    final date = entry.performedAt.toLocal();
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final routine = entry.routineName.trim().isEmpty
        ? 'Entrenamiento libre'
        : entry.routineName.trim();
    if (latest == null) return 'Última vez $day/$month · $routine';

    return 'Última vez $day/$month · $routine · ${FitnessFormatter.formatRecordedSet(latest,unit)}';
  }
}
