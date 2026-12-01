import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/features/programs/presentation/pages/training_programs_page.dart';

/// Fast entry point; the same editor owns all program creation.
class QuickTrainingPlanSheet {
  const QuickTrainingPlanSheet._();
  static Future<void> show(BuildContext context, WidgetRef ref) =>
      TrainingProgramsPage.createPlan(context, ref, ref.read(routineListProvider));
}
