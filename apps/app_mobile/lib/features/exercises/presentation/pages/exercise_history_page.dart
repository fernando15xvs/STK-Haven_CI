import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/features/exercises/presentation/widgets/exercise_history_set_row.dart';
import 'package:intl/intl.dart';
import 'package:core/features/workout/application/workout_history_date_policy.dart';

/// Complete, read-only history for one exercise. Unlike the five-row
/// previews, this renders every matching session, including partial sets.
class ExerciseHistoryPage extends ConsumerWidget {
  const ExerciseHistoryPage({super.key, required this.exercise,this.sessionId});

  final Exercise exercise;
  final String? sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weightUnit = ref.watch(settingsProvider).weightUnit;
    final sessions = ref
        .watch(workoutHistoryProvider)
        .where(
          (session) => (sessionId==null||session.id==sessionId)&&session.exercises.any(
            (item) => item.exerciseId == exercise.id,
          ),
        )
        .toList(growable: false)
      ..sort(WorkoutHistoryDatePolicy.latestFirst);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${sessionId==null?'Historial':'Sesión'} · ${exercise.name}',
          style: AppTypography.headlineSmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: sessions.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Text(
                  'Aún no hay sesiones registradas para este ejercicio.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.of(context).textSecondary,
                  ),
                ),
              ),
            )
          : ListView.builder(
              padding: SecondaryScreenInsets.scrollPadding(context, const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.xxl,
              )),
              itemCount: sessions.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(
                      bottom: AppSpacing.md,
                    ),
                    child: Text(
                      '${sessions.length} ${sessions.length == 1 ? 'sesión registrada' : 'sesiones registradas'}',
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.of(context).textSecondary,
                      ),
                    ),
                  );
                }
                final session = sessions[index - 1];
                final matchingExercises = session.exercises
                    .where((item) => item.exerciseId == exercise.id)
                    .toList(growable: false);
                final hasSets =
                    matchingExercises.any((item) => item.sets.isNotEmpty);

                return Padding(
                  key: ValueKey('exercise_history_${session.id}'),
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: PremiumCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.routineNameSnapshot.isEmpty
                              ? 'Entrenamiento libre'
                              : session.routineNameSnapshot,
                          style: AppTypography.headlineSmall,
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          DateFormat('dd MMM yyyy', 'es')
                              .format(WorkoutHistoryDatePolicy.localCompletionTime(session)),
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.of(context).textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        if (!hasSets)
                          Text(
                            'Sin series registradas',
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppColors.of(context).textSecondary,
                            ),
                          )
                        else
                          for (final item in matchingExercises)
                            for (final set in item.sets)
                              ExerciseHistorySetRow(
                                set: set,
                                weightUnit: weightUnit,
                              ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
