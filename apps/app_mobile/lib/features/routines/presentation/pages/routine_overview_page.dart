import 'package:core/domain/models/routine.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/routines/application/routine_muscle_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';

/// Read-only routine inspection: no editor, no draft and no write on exit.
class RoutineOverviewPage extends ConsumerWidget {
  const RoutineOverviewPage({super.key, required this.routineId});
  final String routineId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routine = ref.watch(routineListProvider).where((r) => r.id == routineId).firstOrNull;
    final exercises = {for (final exercise in ref.watch(exerciseListProvider)) exercise.id: exercise};
    final ui = AppUiTokens.of(context);
    final colors = AppColors.of(context);
    if (routine == null) {
      return Scaffold(appBar: AppBar(title: const Text('Rutina')),
        body: const Center(child: Text('Esta rutina ya no está disponible.')));
    }
    final muscles = RoutineMuscleSummary.primaryLabels(routine, exercises);
    final ordered = List<RoutineExercise>.from(routine.exercises)..sort((a,b) => a.order.compareTo(b.order));
    return Scaffold(
      appBar: AppBar(title: Text(routine.name)),
      body: ListView(
        padding: SecondaryScreenInsets.scrollPadding(context, ui.pageInsets(top: ui.itemGap, bottom: ui.sectionGap)),
        children: [
          PremiumCard(padding:ui.compactCardInsets,child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.fitness_center_outlined, color: colors.primary),
              SizedBox(width: ui.itemGap),
              Expanded(child: Text('${ordered.length} ejercicios',
                style: AppTypography.headlineSmall)),
            ]),
            if (muscles.isNotEmpty) Text(muscles.join(' · '), style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
            if (routine.hasNotes) ...[
              SizedBox(height: ui.itemGap),
              Text('Notas', style: AppTypography.labelMedium),
              Text(routine.notes),
            ],
          ])),
          if (ordered.isEmpty) ...[
            SizedBox(height: ui.sectionGap),
            const Text('No hay ejercicios en esta rutina.'),
          ],
          for (final phase in RoutineExercisePhase.values)
            if (ordered.any((e) => e.phase == phase)) ...[
              SizedBox(height: ui.sectionGap),
              Semantics(header: true, child: Text(phase.label,
                style: AppTypography.headlineSmall.copyWith(color: colors.primary))),
              SizedBox(height: ui.itemGap/2),
              for (final exercise in ordered.where((e) => e.phase == phase))
                Padding(padding: EdgeInsets.only(bottom: ui.itemGap/2), child: PremiumCard(
                  padding: ui.compactCardInsets,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(exercises[exercise.exerciseId]?.name ?? 'Ejercicio no disponible', style: AppTypography.bodyLarge.copyWith(fontWeight:FontWeight.w600)),
                    const SizedBox(height: AppSpacing.xxs),
                    Text('${exercise.targetSets} series · ${exercise.targetRepsMin}–${exercise.targetRepsMax} repeticiones',
                      style: AppTypography.bodyMedium.copyWith(color: colors.primary)),
                    Text('Descanso: ${exercise.restSeconds} s', style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
                    if (exercise.warmupSets > 0 || exercise.approachSets > 0)
                      Text([if (exercise.warmupSets > 0) '${exercise.warmupSets} de calentamiento',
                        if (exercise.approachSets > 0) '${exercise.approachSets} de aproximación'].join(' · ')),
                    if (exercise.technicalNotes?.trim().isNotEmpty == true)
                      Text(exercise.technicalNotes!, style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
                    if (exercise.hasSeriesMode(SeriesRecordingMode.unilateral) || exercise.isInSuperset)
                      Text([
                        if (exercise.hasSeriesMode(SeriesRecordingMode.unilateral))
                          exercise.hasSeriesMode(SeriesRecordingMode.bilateral)
                              ? 'Bilateral y unilateral' : 'Unilateral',
                        if (exercise.isInSuperset) 'Superserie',
                      ].join(' · ')),
                  ]),
                )),
            ],
        ],
      ),
    );
  }
}

