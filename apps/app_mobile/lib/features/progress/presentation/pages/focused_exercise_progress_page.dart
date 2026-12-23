import 'package:core/features/workout/application/equipment_comparison_policy.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:gym_tracker/features/progress/presentation/pages/progress_intelligence_page.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/features/exercises/presentation/pages/exercise_history_page.dart';

/// Uses the same analysis panel as Progreso > Ejercicios; no copied PR/chart
/// calculations. The route has a back button and cannot open itself via
/// 'Técnica', avoiding circular navigation from ExerciseDetailPage.
class FocusedExerciseProgressPage extends StatelessWidget {
  const FocusedExerciseProgressPage({
    super.key,
    required this.exercise,
    this.initialGymKey,this.initialModality,
  });

  final Exercise exercise;
  final String? initialGymKey;
  final RecordedSeriesModality? initialModality;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          toolbarHeight: 72,
          title: Tooltip(message:exercise.name,child:Text(
            EquipmentComparisonPolicy.baseId(exercise.id)==exercise.id?exercise.name:exercise.name.split(' · ').first,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.headlineSmall,
          )),
        ),
        body: ProgressExercisesPanel(
          initialExerciseId: exercise.id,
          initialGymKey:initialGymKey,initialModality:initialModality,
          nameInAppBar: true,
          onOpenSession: (item,id) => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => ExerciseHistoryPage(exercise:item,sessionId:id),
          )),
          onOpenHistory: (item) => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ExerciseHistoryPage(exercise: item),
            ),
          ),
        ),
      );
}
