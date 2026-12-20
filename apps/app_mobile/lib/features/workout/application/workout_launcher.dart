import 'package:gym_tracker/features/workout/presentation/widgets/gym_context_sheet.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:core/features/recovery/application/adaptive_recovery.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:core/features/recovery/application/recovery_session_snapshot.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/workout/data/workout_operation_journal.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:gym_tracker/features/workout/presentation/active_workout_page.dart';
import 'package:gym_tracker/features/programs/presentation/widgets/adaptive_planning_sheet.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/workout/application/todays_workout_status.dart';
import 'package:core/features/programs/application/training_day_decision.dart';

class WorkoutLauncher {
  static bool _launching = false;

  static Future<void> launchFree(BuildContext context,WidgetRef ref)=>
    launch(context,ref,Routine.freeSession(DateTime.now()),independent:true,chooseGym:true);

  static Future<void> launch(BuildContext context, WidgetRef ref, Routine routine, {
    bool independent = false, String? occurrenceId, bool chooseGym=false,
  }) async {
    if (_launching) return;
    _launching = true;
    try {
      final int epoch;
      try{epoch=WorkoutOperationGuard.captureStorageEpoch();}
      on StateError {
        if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:Text('Los datos están siendo restaurados. Inténtalo de nuevo.')));
        return;
      }
      await _launch(context,ref,routine,independent:independent||routine.isFreeSession,
        occurrenceId:routine.isFreeSession?null:occurrenceId,chooseGym:chooseGym,storageEpoch:epoch);
    } finally {
      _launching = false;
    }
  }

  static Future<void> _launch(
    BuildContext context,
    WidgetRef ref,
    Routine routine, {
    bool independent = false,
    String? occurrenceId,
    bool chooseGym=false,
    required int storageEpoch,
  }) async {
    final activeState = ref.read(activeWorkoutProvider);
    final notifier = ref.read(activeWorkoutProvider.notifier);
    final replacementId = activeState.session?.id;
    if (replacementId != null) {
      final canPrepareReplacement = notifier.canPrepareReplacement;
      final choice = await showDialog<String>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: AppColors.of(context).surfaceHigh,
          title: Text(
            'Entrenamiento en curso',
            style: TextStyle(
              color: AppColors.of(context).textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            '${activeState.routineDisplayName} ya está en progreso.\n\n'
            '${canPrepareReplacement
              ? "Puedes revisar otra sesión sin perder la actual. Solo se descartará si confirmas el cambio al final."
              : "Termina la operación pendiente en la sesión actual antes de cambiar."}',
            style: TextStyle(color: AppColors.of(context).textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop('continue'),
              child: const Text('Seguir con el actual'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop('back'),
              child: const Text('Volver'),
            ),
            if (canPrepareReplacement)
              TextButton(
                onPressed: () => Navigator.of(context).pop('prepare'),
                child: const Text('Preparar otra sesión'),
              ),
          ],
        ),
      );
      if (context.mounted && choice == 'continue') {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ActiveWorkoutPage()),
        );
        return;
      }
      if (!context.mounted || choice != 'prepare') return;
    }

    if (!context.mounted) return;
    final exercises = ref.read(exerciseListProvider);
    if (replacementId == null && ref.read(activeTrainingProgramProvider) != null) {
      try {
        await ref.read(trainingProgramListProvider.notifier).recoverAbandonedReservations();
      } catch (_) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No se pudo revisar la planificación. Inténtalo de nuevo.')));
        return;
      }
    }
    if (!context.mounted) return;
    final programSession = replacementId == null
        ? ref.read(nextProgramSessionProvider)
        : ref.read(replacementProgramSessionProvider(replacementId));
    final currentProgram = ref.read(activeTrainingProgramProvider);
    final now = DateTime.now();
    final completedToday = TodaysWorkoutStatus.latestCompletedToday(ref.read(workoutHistoryProvider), now) != null;
    final scheduledDate = programSession?.scheduledDate;
    final future = scheduledDate != null && TrainingDayDecision.localDay(scheduledDate).isAfter(TrainingDayDecision.localDay(now));
    DateTime? advanceFrom;
    bool restOriginal=true;
    if(!independent&&!completedToday&&currentProgram!=null&&future&&
        programSession!=null&&programSession.routine.id==routine.id&&programSession.occurrenceId!=null&&
        TrainingProgram.localWeekStart(scheduledDate)==TrainingProgram.localWeekStart(now)){
      final choice=await showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(
        builder:(ctx,update)=>AlertDialog(scrollable:true,title:const Text('Adelantar sesión'),
          content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(routine.name),Text('Prevista: ${AppDateText.medium(scheduledDate)}'),
            Text('Nueva fecha: ${AppDateText.medium(now)}'),
            CheckboxListTile(contentPadding:EdgeInsets.zero,value:restOriginal,
              title:Text('Mantener ${AppDateText.medium(scheduledDate)} como descanso'),
              onChanged:(v)=>update(()=>restOriginal=v??true)),
            const Text('Solo cambia esta semana. El registro contará cuando se complete.'),
          ]),actions:[
            TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
            TextButton(onPressed:()=>Navigator.pop(ctx,'independent'),child:const Text('Independiente')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,'advance'),child:const Text('Adelantar sesión')),
          ])));
      if(choice==null||!context.mounted)return;
      if(choice=='advance'){
        advanceFrom=scheduledDate;
        occurrenceId=programSession.occurrenceId;
      }else{independent=true;occurrenceId=null;}
    }
    if (!independent && advanceFrom==null && currentProgram != null && (completedToday || (occurrenceId == null && (programSession == null || future)))) {
      final proceed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: Text(completedToday ? 'Ya entrenaste hoy' : 'No hay sesión disponible hoy'),
        content: const Text('Puedes realizar un entrenamiento independiente sin avanzar el programa.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Entrenar de forma independiente'))],
      ));
      if (proceed != true || !context.mounted) return;
      independent = true;
      occurrenceId = null;
    }
    if (!independent && occurrenceId == null && programSession != null && programSession.routine.id != routine.id) {
      final proceed = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Rutina fuera de la secuencia'),
          content: Text(
            'La siguiente sesión de “${programSession.program.name}” es '
            '“${programSession.routine.name}”. Puedes entrenar '
            '“${routine.name}”, pero esta sesión no avanzará la rotación del '
            'programa.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'cancel'),
              child: const Text('Cancelar'),
            ),
            if (replacementId == null)
              TextButton(onPressed: () => Navigator.pop(dialogContext, 'adapt'),
                child: const Text('Adaptar planificación')),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, 'independent'),
              child: const Text('Entrenamiento independiente'),
            ),
          ],
        ),
      );
      if (!context.mounted || proceed == null || proceed == 'cancel') return;
      if (proceed == 'adapt') {
        final selection = await AdaptivePlanningSheet.show(context);
        if (selection != null && context.mounted) {
          for (final selected in ref.read(routineListProvider)) {
            if (selected.id == selection.routineId) {
              await _launch(context, ref, selected, occurrenceId: selection.occurrenceId,chooseGym:chooseGym,storageEpoch:storageEpoch);
              break;
            }
          }
        }
        return;
      }
      independent = true;
    }

    // Keep the exact previewed occurrence for a planned replacement, even
    // if the routine appears more than once in the weekly sequence.
    if (replacementId != null && !independent && occurrenceId == null &&
        programSession?.routine.id == routine.id) {
      occurrenceId = programSession?.occurrenceId;
    }

    // Review before reserving a program occurrence. No template mutation.
    final recovery = ref.read(recoveryProvider);
    final sleep = ref.read(sleepDiaryProvider);
    final advice = AdaptiveRecovery.evaluate(now: DateTime.now(), routine: routine,
      exercises: exercises, sleep: sleep, checkIn: recovery,
      age: AdaptiveRecovery.consentedAge(ref.read(userExperienceProfileProvider).value, DateTime.now()));
    final muscleWork = AdaptiveRecovery.recentMuscleWork(now: DateTime.now(),
      sessions: ref.read(workoutHistoryProvider), exercises: exercises,
      selectedAreas: recovery?.fatiguedAreas ?? const []);
    final rirEnabled = ref.read(settingsProvider).isRirEnabled;
    var selectedRoutine = routine;
    var recoveryAdapted = false;
    if (advice.needsReview) {
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(advice.pain ? 'Revisa tus molestias' : 'Adaptar sesión de hoy'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(routine.name, style: AppTypography.headlineSmall),
              const SizedBox(height: AppSpacing.sm),
              for (final reason in advice.reasons) Text('• $reason'),
              const SizedBox(height: AppSpacing.md),
              if (advice.pain)
                const Text('Evita los ejercicios que provoquen dolor. Si el dolor es agudo, intenso o persistente, busca valoración profesional.')
              else ...[
                const Text('Mantén un margen de esfuerzo y revisa la técnica. No se aumenta la carga por el check-in.'),
                if (rirEnabled && advice.suggestedRir != null)
                  Text('Margen orientativo: RIR ${advice.suggestedRir}. Ajusta según técnica y sensación real.'),
                for (final evidence in muscleWork)
                  Text('${evidence.area} · últimos 7 días: ${evidence.primarySets} series directas, ${evidence.secondarySets} exposiciones secundarias; ${evidence.highEffortSets} con RIR 0–1.'),
                for (final entry in advice.reducedSets.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('${exercises.where((e) => e.id == routine.exercises[entry.key].exerciseId).firstOrNull?.name ?? 'Ejercicio'}: ${routine.exercises[entry.key].targetSets} → ${entry.value} series efectivas'),
                  ),
                const SizedBox(height: 8),
                const Text('Los ajustes solo afectan a esta sesión; la rutina y el calendario se conservan.'),
              ],
            ],
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            if (!advice.pain)
              TextButton(onPressed: () => Navigator.pop(ctx,'original'), child: const Text('Mantener sesión original')),
            if (!advice.pain && advice.reducedSets.isNotEmpty)
              FilledButton(onPressed: () => Navigator.pop(ctx,'adapted'), child: const Text('Iniciar sesión adaptada')),
            if (advice.pain)
              TextButton(onPressed: () => Navigator.pop(ctx,'planning'), child: const Text('Revisar planificación')),
          ],
        ),
      );
      if (!context.mounted || choice == null) return;
      if (choice == 'planning') {
        await AdaptivePlanningSheet.show(context);
        return;
      }
      if (choice == 'adapted') {
        selectedRoutine = advice.adapt(routine);
        recoveryAdapted = true;
      }
    }
    final profiles=ref.read(gymProfilesProvider);
    GymSessionSelection? gymContext;
    Map<String, String>? gymPreferences;
    if(chooseGym||profiles.names.isNotEmpty){
      final choice=await GymContextSheet.choose(context,profiles,selectedRoutine,exercises);
      if(choice==null||!context.mounted)return;
      gymContext=choice.selection;
      gymPreferences = choice.rememberedChoices;
    }
    // No destructive write occurs while the calendar, recovery or gym
    // dialogs are open. The last confirmation refers to the exact draft.
    if (!context.mounted) return;
    final expected = ref.read(activeWorkoutProvider).session;
    if (expected?.id != replacementId ||
        ref.read(activeTrainingProgramProvider)?.id != currentProgram?.id) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('La sesión o la planificación cambió. Revisa antes de continuar.')));
      return;
    }
    if (expected != null) {
      if (!notifier.canPrepareReplacement) return;
      final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('¿Cambiar de sesión?'),
        content: Text(
          'Se descartarán los registros pendientes de “${expected.routineNameSnapshot}” '
          'al guardar correctamente “${selectedRoutine.name}”. '
          'Si cancelas o falla antes de guardar la nueva, se conservará la sesión anterior. '
          'Esta acción no se puede deshacer una vez guardado el cambio.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmar cambio')),
        ],
      ));
      if (confirmed != true || !context.mounted) return;
      if (!identical(ref.read(activeWorkoutProvider).session, expected) ||
          ref.read(activeTrainingProgramProvider)?.id != currentProgram?.id) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('La sesión o la planificación cambió. Confirma de nuevo.')));
        return;
      }
    }

    // The dialog can outlive a dataset replacement, even with identical IDs.
    try{WorkoutOperationGuard.requireStorageEpoch(storageEpoch);}
    on StateError{
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content:Text('Los datos cambiaron. Revisa la sesión antes de continuar.')));
      return;
    }
    final currentCatalog=ref.read(exerciseListProvider);

    final adapted = ref.read(activeTrainingProgramProvider) != null;
    final programNotifier = ref.read(trainingProgramListProvider.notifier);
    final workoutId = RecoverySessionSnapshot.newSessionId();
    final startedAt = DateTime.now();
    var ownsLaunch = false;
    var settled = false;
    var needsRecovery = false;
    try {
      if (expected == null) {
        await WorkoutOperationJournal.beginLaunch(workoutId);
      } else {
        await notifier.beginWorkoutReplacement(workoutId, expected);
      }
      ownsLaunch = true;
      if (adapted || independent || occurrenceId != null) {
        await programNotifier.bindWorkoutStart(routine.id,
          occurrenceId: occurrenceId, independent: independent,
          advanceFrom: advanceFrom, restOriginal: restOriginal,
          expectedProgramId: currentProgram?.id,
          expectedDay: currentProgram!=null&&!independent ? TrainingDayDecision.localDay(now) : null,
          sessionId: workoutId);
      }
      if (!context.mounted) return;
      await RecoverySessionSnapshot.capture(workoutId, startedAt, advice, sleep,
        recovery, adapted: recoveryAdapted);
      if (!context.mounted) return;
      if (expected == null) {
        await notifier.startWorkoutPersisted(selectedRoutine, currentCatalog,
          sessionId: workoutId, startedAt: startedAt, gymContext: gymContext);
      } else {
        await notifier.replaceWorkoutPersisted(selectedRoutine, currentCatalog,
          expected: expected, sessionId: workoutId, startedAt: startedAt,
          gymContext: gymContext);
      }
    } catch (_) {
      // Settle the journal before telling the user which draft survived.
    } finally {
      if (ownsLaunch || WorkoutOperationJournal.launchId == workoutId) {
        try {
          await notifier.settleWorkoutLaunch(workoutId);
          settled = true;
        } catch (_) {
          needsRecovery = true;
        }
      }
    }
    if (!context.mounted) return;
    if (needsRecovery) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Hay un inicio pendiente de recuperación. Reinicia STK Haven.')));
      return;
    }
    if (!settled || ref.read(activeWorkoutProvider).session?.id != workoutId) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No se pudo iniciar la sesión. No se aplicó el cambio.')));
      return;
    }
    // Preferences are an explicit secondary write. Never publish them if
    // the launch was cancelled or rolled back; failure cannot undo a saved draft.
    if(gymContext!=null&&gymPreferences!=null){
      try{
        WorkoutOperationGuard.requireStorageEpoch(storageEpoch);
        final profiles=ref.read(gymProfilesProvider);
        if(profiles.match(gymContext.gymName)!=null){
          await ref.read(gymProfilesProvider.notifier).remember(
            gymContext.gymName,gymPreferences,ref.read(exerciseListProvider));
        }
      }catch(_){
        if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:Text('La sesión se guardó; no se pudieron guardar las preferencias.')));
      }
    }
    if(!context.mounted||ref.read(activeWorkoutProvider).session?.id!=workoutId)return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ActiveWorkoutPage()),
    );
  }
}
