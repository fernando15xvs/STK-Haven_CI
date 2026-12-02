import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:core/core/utils/fitness_formatter.dart';

/// Opens only the selected recent session; does not render all historical sets.
class RecentWorkoutDetails {
  const RecentWorkoutDetails._();

  static Future<void> show(
    BuildContext context,
    WorkoutSession session,
    WeightUnit unit,
  ) {
    return BottomActionSheet.show<void>(
      context:context,
      title:session.routineNameSnapshot.isEmpty?'Entrenamiento libre':session.routineNameSnapshot,
      children:[
              Text(
                AppDateText.medium(session.finishedAt.toLocal()),
              ),
              Text('Duración: ${session.durationSeconds ~/ 60} min'),
              if (session.notes.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(session.notes),
              ],
              const SizedBox(height: 16),
              for (final exercise in session.exercises)
                PremiumCard(
                  child: ExpansionTile(
                    initiallyExpanded: session.exercises.length <= 2,
                    title: Text(exercise.exerciseNameSnapshot),
                    subtitle: Text(
                      '${exercise.sets.where((s) => s.completed).length} '
                      'de ${exercise.sets.length} series completadas',
                    ),
                    children: [
                      for (var index = 0; index < exercise.sets.length; index++)
                        ListTile(
                          dense: true,
                          title: Text(
                            '${exercise.sets[index].setType.label} ${index + 1}',
                          ),
                          subtitle: Text(
                            '${FitnessFormatter.formatRecordedSet(exercise.sets[index],unit)}'
                            '${exercise.sets[index].completed ? '' : ' · sin completar'}',
                          ),
                        ),
                      if (exercise.notes.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(exercise.notes),
                        ),
                    ],
                  ),
                ),
      ],
    );
  }
}
