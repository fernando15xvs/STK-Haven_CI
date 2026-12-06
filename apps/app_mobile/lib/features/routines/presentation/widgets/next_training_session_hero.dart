import 'package:core/domain/models/routine.dart';
import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/features/workout/application/workout_summary_snapshot.dart';
import 'package:gym_tracker/core/theme/components/app_summary_metrics.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:core/features/recovery/application/adaptive_recovery.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/programs/application/training_program_legacy_policy.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/programs/application/training_day_decision.dart';
import 'package:core/features/programs/application/program_week_plan.dart';
import 'package:core/features/programs/application/program_rotation_coordinator.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/recent_workout_details.dart';
import 'package:intl/intl.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/workout/application/unfinished_workout_reminder_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/adaptive_action_row.dart';
import 'package:gym_tracker/features/routines/application/routine_card_evidence.dart';
import 'package:gym_tracker/features/workout/application/workout_launcher.dart';
import 'package:gym_tracker/features/workout/presentation/active_workout_page.dart';

/// Read-only fallback for accounts that only have the old onboarding plan.
/// Modern paused plans suppress this fallback; there is no implicit rotation.
class LegacyTodaySession {
  const LegacyTodaySession(this.routine, this.programName);

  final Routine routine;
  final String programName;
}

final legacyTodaySessionProvider = Provider<LegacyTodaySession?>((ref) {
  final legacy = TrainingProgramLegacyPolicy.dashboardFallback(
    programs: ref.watch(trainingProgramListProvider),
    legacy: ref.watch(settingsProvider).activeProgram,
  );
  if (legacy == null) return null;
  final weekday = ref.watch(trainingDayClockProvider).weekday;
  for (final routine in ref.watch(routineListProvider)) {
    if (legacy.generatedRoutineIds.contains(routine.id) &&
        routine.scheduledDays.contains(weekday)) {
      return LegacyTodaySession(routine, legacy.programNameSnapshot);
    }
  }
  return null;
});

/// Read last activity from persistent draft only when an active session is
/// displayed. Overridable for widget QA without opening a user's Hive store.
final activeWorkoutLastActivityProvider = Provider<DateTime?>((ref) {
  // A saved set changes the immutable workout session; invalidate this
  // read rather than caching the last activity timestamp for the whole
  // exercise session and mislabeling recently edited workouts as stale.
  final session = ref.watch(
    activeWorkoutProvider.select((state) => state.session),
  );
  if (session == null) return null;
  return ref.read(activeWorkoutRepositoryProvider).lastActivityAt;
});

/// Entrenar owns the sole next-session hero. Inicio only offers a small link.
class NextTrainingSessionHero extends ConsumerStatefulWidget {
  const NextTrainingSessionHero({
    super.key,
    required this.routines,
    required this.historyByRoutine,
    required this.musclesFor,
    this.decision,
    this.routineMenu,
    this.completedRoutineMenu,
  });

  final List<Routine> routines;
  final Map<String, RoutineCardEvidence> historyByRoutine;
  final List<String> Function(Routine routine) musclesFor;
  final TrainingDayDecision? decision;
  final Widget Function(Routine routine)? routineMenu;
  final Widget Function(Routine routine)? completedRoutineMenu;

  @override
  ConsumerState<NextTrainingSessionHero> createState() =>
      _NextTrainingSessionHeroState();
}

class _NextTrainingSessionHeroState
    extends ConsumerState<NextTrainingSessionHero> {
  bool _opening = false;

  Future<void> _open(Routine? routine) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      if (routine == null) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const ActiveWorkoutPage()),
        );
      } else {
        await WorkoutLauncher.launch(context, ref, routine);
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<bool> _saveNote(WorkoutSession session,String draft) async {
    if(!mounted||!ref.read(workoutHistoryProvider).any((current)=>
        current.id==session.id&&current.startedAt==session.startedAt))return false;
    final saved=await ref.read(workoutRepositoryProvider).updateSessionNote(session.id,draft);
    if(saved&&mounted)ref.read(workoutHistoryProvider.notifier).refresh();
    return saved;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final now = ref.watch(trainingDayClockProvider);
    final active = ref.watch(activeWorkoutProvider);
    final next = ref.watch(nextProgramSessionProvider);
    final currentProgram = ref.watch(activeTrainingProgramProvider);
    final legacyToday = ref.watch(legacyTodaySessionProvider);
    final history = ref.watch(workoutHistoryProvider);
    final plan = widget.decision != null || currentProgram == null ? null : ProgramWeekPlan.calculate(
        program: ProgramRotationCoordinator.reconcile(currentProgram, history),
        routines: widget.routines, now: now);
    final day = widget.decision ?? TrainingDayDecision.resolve(
      now: now, active: active.isActive ? active.session : null,
      history: history,
      next: next?.routine, mode: next?.program.scheduleMode,
      scheduledDate: next?.scheduledDate, isTrainingDay: next?.isTrainingDay ?? false,
      legacyToday: legacyToday?.routine, hasProgram: currentProgram != null,
      programPaused: plan?.isPaused ?? false, goalReached: plan?.goalReached ?? false,
      programFinalized: currentProgram != null && currentProgram.durationWeeks > 0 &&
          currentProgram.weekAt(now) > currentProgram.durationWeeks,
    );
    final routine = day.routine;
    if (day.kind == TrainingDayKind.none ||
        (routine != null && !widget.routines.any((r) => r.id == routine.id))) {
      if (widget.routines.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Text(currentProgram == null
            ? 'Elige una rutina de tu lista para comenzar.'
            : 'No hay una próxima sesión disponible en este programa.',
          key: const ValueKey('train_choose_routine'),
          style: AppTypography.bodyMedium.copyWith(color: colors.textSecondary)),
      );
    }

    final completed = day.kind == TrainingDayKind.completed;
    final rest = day.kind == TrainingDayKind.rest;
    final running = day.kind == TrainingDayKind.active;
    final session = day.session;
    final tint = rest ? colors.textSecondary : colors.primary;
    final background = rest ? colors.surface : colors.primaryFaded;
    final stale = running && session != null &&
        UnfinishedWorkoutReminderPolicy.isStale(
          ref.watch(activeWorkoutLastActivityProvider) ?? session.startedAt, now);
    final restName = switch (day.restReason) {
      TrainingRestReason.paused => 'Programa en pausa',
      TrainingRestReason.goalReached => 'Objetivo semanal cumplido',
      TrainingRestReason.unavailable => 'Sin sesión disponible',
      TrainingRestReason.scheduled => 'Día de descanso',
      TrainingRestReason.finalized => 'Programa finalizado',
    };
    final name = rest ? restName
        : running ? active.routineDisplayName
        : completed ? (session!.routineNameSnapshot.isEmpty
            ? 'Entrenamiento libre' : session.routineNameSnapshot)
        : routine!.name;
    final attributed=completed&&session!=null&&currentProgram!=null?ProgramRotationCoordinator.reconcile(currentProgram,history):null;
    final attribution=attributed==null||session==null?null:
      attributed.completions.any((c)=>c.workoutSessionId==session.id)?'Vinculada al programa':
      attributed.adaptation?.bindings[session.id]==''?'Entrenamiento independiente':
      'Sin contabilizar en el programa';
    final title = rest ? (switch(day.restReason) {
      TrainingRestReason.finalized=>'CICLO COMPLETADO',
      TrainingRestReason.goalReached=>'SEMANA COMPLETADA',
      TrainingRestReason.paused=>'PAUSA',
      TrainingRestReason.unavailable=>'PLANIFICACIÓN',
      TrainingRestReason.scheduled=>'RECUPERACIÓN',
    }) : completed ? 'FINALIZADO HOY'
        : running ? (stale ? 'PENDIENTE DE REVISAR' : 'SESIÓN EN CURSO')
        : 'SESIÓN DE HOY';
    final metrics = <AppSummaryMetric>[];
    Widget? action;
    double? exerciseProgress;
    if (day.allowsSuggestedStart && routine != null) {
      final minutes=widget.historyByRoutine[routine.id]?.typicalMinutes;
      metrics.addAll([
        AppSummaryMetric(icon:Icons.format_list_numbered,label:'Ejercicios',value:'${routine.exercises.length}'),
        AppSummaryMetric(icon:Icons.schedule,label:'Duración estimada',
          value:minutes==null?'Sin estimación':'~${FitnessFormatter.formatDurationMinutes(minutes)}'),
      ]);
      action=FilledButton.icon(key:const ValueKey('train_start_next_session'),
        style:AdaptiveActionRow.filledStyle(context),
        onPressed:_opening?null:()=>_open(routine),
        icon:const Icon(Icons.play_circle_outline),label:const Text('Iniciar sesión'));
    }
    if ((running||completed) && session != null) {
      final snapshot=WorkoutSummarySnapshot.fromSession(session);
      final total=session.exercises.length;
      final minutes=running?now.difference(session.startedAt).inMinutes.clamp(0,99999).toInt()
        :session.durationSeconds~/60;
      metrics.addAll([
        AppSummaryMetric(icon:Icons.format_list_numbered,label:'Ejercicios completados',
          value:'${snapshot.completedExercises}/$total'),
        AppSummaryMetric(icon:Icons.schedule,label:running?'Tiempo transcurrido':'Duración registrada',
          value:FitnessFormatter.formatDurationMinutes(minutes)),
      ]);
      if(running&&total>0)exerciseProgress=(snapshot.completedExercises/total).clamp(0.0,1.0).toDouble();
      action=running?FilledButton.icon(key:const ValueKey('train_resume_workout'),
        style:AdaptiveActionRow.filledStyle(context),
        onPressed:_opening?null:()=>_open(null),
        icon:const Icon(Icons.play_circle_outline),label:const Text('Continuar sesión')):
        FilledButton.icon(key:const ValueKey('train_view_completed'),
          style:AdaptiveActionRow.filledStyle(context),
          onPressed:()=>RecentWorkoutDetails.show(context,session,ref.read(settingsProvider).weightUnit,
            onSaveNote:(draft)=>_saveNote(session,draft)),
          icon:const Icon(Icons.receipt_long_outlined),label:const Text('Ver entrenamiento'));
    }

    final recovery = day.allowsSuggestedStart && routine != null
        ? AdaptiveRecovery.evaluate(now: now, routine: routine,
            exercises: ref.watch(exerciseListProvider),
            sleep: ref.watch(sleepDiaryProvider),
            checkIn: ref.watch(recoveryProvider),
            age: AdaptiveRecovery.consentedAge(ref.watch(userExperienceProfileProvider).value, now))
        : null;
    final ui = AppUiTokens.of(context);
    return SizedBox(
      width: double.infinity,
      child: PremiumCard(
        key: const ValueKey('train_next_session_hero'),
        backgroundColor: background,
        borderColor: tint.withValues(alpha: 0.38),
        padding: ui.compactCardInsets,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LayoutBuilder(builder: (context, constraints) {
            final leading = Container(
              width: 48, height: 48,
              decoration: BoxDecoration(
                color: rest ? colors.surfaceHigh : tint,
                borderRadius: BorderRadius.circular(AppUiTokens.of(context).buttonRadius)),
              child: Icon(rest ? (switch(day.restReason){
                  TrainingRestReason.paused=>Icons.pause_circle_outline,
                  TrainingRestReason.finalized=>Icons.flag_outlined,
                  TrainingRestReason.goalReached=>Icons.check_circle_outline,
                  TrainingRestReason.unavailable=>Icons.calendar_today_outlined,
                  TrainingRestReason.scheduled=>Icons.nightlight_round,
                }) : completed ? Icons.check_rounded : Icons.fitness_center_rounded,
                color: rest ? tint : colors.onPrimary),
            );
            final labels = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AppTypography.labelMedium.copyWith(color: tint)),
              const SizedBox(height: AppSpacing.xxs),
              Text(name, style: AppTypography.headlineMedium),
              if (day.allowsSuggestedStart && routine != null && widget.musclesFor(routine).isNotEmpty)
                Text(widget.musclesFor(routine).join(' · '),style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
              if(attribution!=null)Text(attribution,style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
            ]);
            return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              leading, const SizedBox(width: AppSpacing.sm),
              Expanded(child: labels),
            ]);
          }),
          if (stale) ...[
            const SizedBox(height: AppSpacing.xs),
            Text('Revisa la sesión antes de continuar o finalizar.',
                style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
          ],
          if (rest) ...[
            SizedBox(height:ui.itemGap),
            Divider(height:1,color:colors.surfaceBorder),
            SizedBox(height:ui.itemGap),
            if (routine != null && day.date != null)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.calendar_today_outlined, size: 20, color: colors.primary),
                const SizedBox(width: AppSpacing.xs),
                Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Text('Próxima sesión prevista',style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
                  Text(routine.name,style:AppTypography.headlineSmall),
                  Text(_dateLabel(day.date!,now),style:AppTypography.bodySmall.copyWith(color:colors.primary)),
                ])),
              ])
            else
              Text(switch (day.restReason) {
                TrainingRestReason.paused => 'Tu progreso se conserva durante la pausa.',
                TrainingRestReason.goalReached => 'Tu progreso semanal está registrado.',
                TrainingRestReason.unavailable => 'Consulta tu planificación o elige una rutina.',
                TrainingRestReason.scheduled => 'No tienes entrenamientos programados hoy.',
                TrainingRestReason.finalized => 'El periodo del programa terminó. Tu historial y progreso se conservan.',
              }, style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
          ],
          if (metrics.isNotEmpty) ...[
            SizedBox(height:ui.itemGap),
            Divider(height:1,color:colors.surfaceBorder),
            SizedBox(height:ui.itemGap),
            AppSummaryMetrics(key:const ValueKey('train_summary_metrics'),metrics:metrics),
          ],
          if(exerciseProgress!=null)...[
            SizedBox(height:ui.itemGap),
            LinearProgressIndicator(value:exerciseProgress, minHeight:5,
              borderRadius:BorderRadius.circular(AppRadius.full),
              color:colors.primary,backgroundColor:colors.surfaceBorder,
              semanticsLabel:'Progreso de ejercicios'),
          ],
          if(action!=null)...[
            SizedBox(height:ui.itemGap),
            SizedBox(width:double.infinity,child:action),
          ],
          if (recovery != null && recovery.needsReview) ...[
            const SizedBox(height: AppSpacing.sm),
            Divider(color: colors.surfaceBorder),
            InkWell(
              onTap: _opening ? null : () => _open(routine),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(children: [
                  Icon(Icons.favorite_border, color: colors.warning),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(recovery.pain ? 'Revisa tus molestias' : 'Revisa tu recuperación',
                      style: AppTypography.headlineSmall.copyWith(color: colors.warning)),
                    Text(recovery.reasons.first, style: AppTypography.bodySmall),
                  ])),
                  const Icon(Icons.chevron_right),
                ]),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  String _dateLabel(DateTime date, DateTime now) {
    final today = TrainingDayDecision.localDay(now);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    return date == tomorrow ? 'Mañana' : DateFormat('EEEE d MMM', 'es').format(date);
  }


}
