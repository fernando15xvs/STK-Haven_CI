import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/app_date_picker.dart';
import 'dart:convert';
import 'package:core/features/programs/application/program_plan_insights.dart';
import 'package:core/domain/models/program_adaptation.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/programs/application/program_adaptation_policy.dart';
import 'package:core/features/programs/application/program_rotation_coordinator.dart';
import 'package:core/features/programs/application/program_week_plan.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/workout/application/todays_workout_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/action_navigation_group.dart';
import 'package:intl/intl.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/recent_workout_details.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/app_weekday_selector.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';

typedef _PlanCommand = TrainingProgram Function(TrainingProgram, List<Routine>, DateTime);

class PlanningStart {
  const PlanningStart(this.routineId, this.occurrenceId);
  final String routineId;
  final String occurrenceId;
}

/// UI only: all transitions are delegated to Core. Opening the sheet is
/// read-only; only confirmed commands persist an adaptation.
class AdaptivePlanningSheet extends ConsumerStatefulWidget {
  const AdaptivePlanningSheet({super.key});
  static Future<PlanningStart?> show(BuildContext context) =>
    Navigator.of(context).push<PlanningStart>(MaterialPageRoute(builder: (_) => const AdaptivePlanningSheet()));

  @override
  ConsumerState<AdaptivePlanningSheet> createState() => _AdaptivePlanningSheetState();
}

class _AdaptivePlanningSheetState extends ConsumerState<AdaptivePlanningSheet> {
  bool _busy = false;
  bool _previewOpen = false;
  bool _nextWeek = false;
  bool _forecastNoMore = false;
  bool _showActions = false;
  String? _error;

  Future<bool> _confirm(String title, String message) async =>
    await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(title), content: Text(message), actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmar')),
      ])) == true;

  Future<void> _apply(String title, String description, _PlanCommand command) async {
    if (_busy) return;
    final active = ref.read(activeTrainingProgramProvider);
    if (active == null) return;
    // Lock actions while the preview is open, but animate progress only
    // while persisting; a preview awaits a human decision, not I/O.
    setState(() { _busy = true; _previewOpen = true; _error = null; });
    try {
      final routines = ref.read(routineListProvider);
      final now = ref.read(trainingDayClockProvider);
      final before = ProgramAdaptationPolicy.prepare(
        ProgramRotationCoordinator.reconcile(active, ref.read(workoutHistoryProvider)), routines, now);
      final after = command(before,routines,now);
      final preview = ProgramWeekPlan.calculate(program:after,routines:routines,now:now);
      final names = {for(final r in routines) r.id:r.name};
      String label(String id) => names[id] ?? 'Rutina no disponible';
      final accepted = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        scrollable:true,title:Text(title),
        content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(description),
          const SizedBox(height:AppSpacing.md),
          Text('Esta semana · ${preview.completed}/${preview.target}',style:AppTypography.headlineSmall),
          for(final slot in preview.slots.where((s)=>!s.isCompleted))
            Padding(padding:const EdgeInsets.only(top:AppSpacing.xs),
              child:Text('${label(slot.routineId)} · ${slot.status==PlanOccurrenceStatus.omitted?'Omitida':slot.isPaused?'Pausada':slot.date==null?'Pendiente':DateFormat('d/M').format(slot.date!)}',
                style:AppTypography.bodySmall)),
          const SizedBox(height:AppSpacing.md),
          Text('Próxima semana · estimación',style:AppTypography.headlineSmall),
          Text(preview.nextWeekRoutineIds.isEmpty?'Sin sesiones previstas':preview.nextWeekRoutineIds.map(label).join(' → '),
            style:AppTypography.bodySmall),
          if(preview.isPaused) const Text('Programa en pausa. La proyección puede cambiar al reanudar.'),
        ]),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirmar'))],
      ));
      if(accepted!=true||!mounted)return;
      setState(() => _previewOpen = false);
      final expected = jsonEncode(before.toJson());
      await ref.read(trainingProgramListProvider.notifier).adaptActive((p,r,n) {
        final latest=ProgramAdaptationPolicy.prepare(p,r,n);
        if (ProgramAdaptationPolicy.day(n)!=ProgramAdaptationPolicy.day(now) ||
            jsonEncode(latest.toJson())!=expected) {
          throw StateError('La planificación cambió. Revisa la vista previa.');
        }
        return command(latest,r,n);
      });
      if (mounted && _showActions) setState(() => _showActions = false);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo aplicar el cambio. Revisa las sesiones pendientes.');
    } finally {
      if (mounted) setState(() { _busy = false; _previewOpen = false; });
    }
  }

  Future<PlanOccurrence?> _choose(String title, List<PlanOccurrence> rows,
      Map<String,Routine> byId) => showDialog<PlanOccurrence>(context: context,
    builder: (ctx) => SimpleDialog(title: Text(title), children: [
      for (final (index, row) in rows.indexed)
        SimpleDialogOption(onPressed: () => Navigator.pop(ctx, row),
          child: Text('${index+1}. ${byId[row.routineId]?.name ?? 'Rutina no disponible'}'
            '${row.date == null ? '' : ' · ${DateFormat('d/M').format(row.date!)}'}')),
    ]));

  Future<void> _editAvailability(TrainingProgram prepared, DateTime now) async {
    final today = ProgramAdaptationPolicy.day(now);
    final end = TrainingProgram.shiftCalendarDays(prepared.adaptation!.week,7);
    final selected = prepared.adaptation!.unavailableDays.where((d)=>!d.isBefore(today)).toSet();
    final days = <DateTime>[];
    for (var d=today; d.isBefore(end); d=TrainingProgram.shiftCalendarDays(d,1)) {
      days.add(d);
    }
    final result = await showDialog<Set<DateTime>>(context:context,builder:(ctx)=>
      StatefulBuilder(builder:(ctx,change)=>AlertDialog(
        title:const Text('Disponibilidad de esta semana'),
        content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
          const Text('Marca los días en que no podrás entrenar. No se omiten sesiones ni cambia tu objetivo habitual.'),
          for(final d in days) CheckboxListTile(value:selected.contains(d),
            title:Text(DateFormat('EEE d/M','es').format(d)),
            onChanged:(v)=>change((){if(v==true){selected.add(d);}else{selected.remove(d);}})),
        ])),actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,selected),child:const Text('Continuar')),
        ])));
    if (result==null||!mounted) return;
    await _apply('Guardar disponibilidad','El cambio solo aplica esta semana. Las sesiones pendientes no se marcarán como completadas.',
      (p,r,n)=>ProgramAdaptationPolicy.setUnavailableDays(p,r,n,result));
  }

  Future<void> _repairRotation(TrainingProgram prepared, List<Routine> routines,
      Map<String,Routine> byId, DateTime now) async {
    final selected = await showDialog<String>(context:context,builder:(ctx)=>SimpleDialog(
      title:const Text('¿Qué rutina debe seguir?'),children:[
        const Padding(padding:EdgeInsets.all(16),child:Text('Elige la próxima rutina del orden base. Solo se reconstruirán las sesiones pendientes; se conservarán las completadas y omitidas.')),
        for(final id in prepared.routineIds)
          SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,id),child:Text(byId[id]?.name??'Rutina no disponible')),
      ]));
    if(selected==null||!mounted) return;
    try {
      final preview=ProgramAdaptationPolicy.repairRolling(prepared,routines,now,selected);
      final names=ProgramAdaptationPolicy.current(preview)
        .where((o)=>o.status==PlanOccurrenceStatus.pending)
        .map((o)=>byId[o.routineId]?.name??'Rutina').join(' → ');
      await _apply('Reparar orden pendiente',
        'Nuevo orden: $names. Se reemplazarán intercambios y posposiciones pendientes. Las pausas, ausencias, omisiones e historial se conservan.',
        (p,r,n)=>ProgramAdaptationPolicy.repairRolling(p,r,n,selected));
    } catch (_) {
      if(mounted) setState(()=>_error='Finaliza o descarta la sesión en curso antes de reparar el orden.');
    }
  }

  Future<void> _pauseRoutines(List<Routine> routines) async {
    final selected = <String>{};
    final ids = await showDialog<Set<String>>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, change) => AlertDialog(title: const Text('Pausar rutinas'),
        content: SizedBox(width: 360, child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min, children: [
            for (final routine in routines)
              CheckboxListTile(value: selected.contains(routine.id),
                title: Text(routine.name), onChanged: (v) => change(() {
                  if (v == true) { selected.add(routine.id); } else { selected.remove(routine.id); }
                })),
          ]))), actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: selected.isEmpty ? null : () => Navigator.pop(ctx, selected),
            child: const Text('Continuar')),
        ])));
    if (ids != null && mounted) await _pause(ids);
  }

  Future<void> _pause(Set<String>? ids) async {
    final choice = await showDialog<String>(context: context, builder: (ctx) =>
      SimpleDialog(title: Text(ids == null ? 'Pausar programa' : 'Duración de la pausa'), children: [
        SimpleDialogOption(onPressed: () => Navigator.pop(ctx,'tomorrow'), child: const Text('Hasta mañana')),
        SimpleDialogOption(onPressed: () => Navigator.pop(ctx,'week'), child: const Text('Hasta el próximo lunes')),
        SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'manual'),
          child: const Text('Hasta que decida reanudar')),
        SimpleDialogOption(onPressed: () => Navigator.pop(ctx, 'date'),
          child: const Text('Hasta una fecha')),
      ]));
    if (choice == null || !mounted) return;
    DateTime? until;
    final today = ProgramAdaptationPolicy.day(DateTime.now());
    if (choice == 'tomorrow') until = TrainingProgram.shiftCalendarDays(today,1);
    if (choice == 'week') until = TrainingProgram.shiftCalendarDays(TrainingProgram.localWeekStart(today),7);
    if (choice == 'date') {
      final now = DateTime.now();
      final tomorrow = TrainingProgram.shiftCalendarDays(now, 1);
      until = await AppDatePicker.show(context: context, initialDate: tomorrow,
        firstDate: tomorrow, lastDate: TrainingProgram.shiftCalendarDays(now, 365));
      if (until == null || !mounted) return;
    }
    await _apply('Confirmar pausa', 'Se conserva tu historial. Las rutinas pausadas no se sugerirán.',
      (p,r,n) => ProgramAdaptationPolicy.pause(p,r,n,routineIds: ids,until: until));
  }

  Future<void> _slotActions(TrainingProgram prepared, PlanOccurrence row,
      List<PlanOccurrence> pending, Map<String,Routine> byId, DateTime now) async {
    final name = byId[row.routineId]?.name ?? 'Rutina';
    final plan = ProgramWeekPlan.calculate(program:prepared,routines:ref.read(routineListProvider),now:now);
    final completedToday=TodaysWorkoutStatus.latestCompletedToday(ref.read(workoutHistoryProvider),now)!=null;
    final available=ProgramAdaptationPolicy.scheduledOpportunity(prepared,ref.read(routineListProvider),row,now);
    final mayRecover=!completedToday&&!plan.goalReached&&!plan.isPaused&&
        !prepared.adaptation!.routinePausedAt(row.routineId,now);
    final programs=ref.read(trainingProgramListProvider);
    final recorded=ref.read(workoutHistoryProvider).where((s)=>ProgramAdaptationPolicy.canLinkRecorded(prepared,row,s,now,programs)).toList();
    final action = await BottomActionSheet.open<String>(context: context, builder:(ctx){
        ActionNavigationTile tile(String id,String title,String subtitle,IconData icon)=>
          ActionNavigationTile(icon:icon,title:title,subtitle:subtitle,onTap:()=>Navigator.pop(ctx,id));
        return SafeArea(top:false,child:SingleChildScrollView(
          padding:AppUiTokens.of(ctx).pageInsets(top:0,bottom:AppSpacing.md),
          child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Row(children:[Expanded(child:Text(name,style:AppTypography.headlineMedium)),
              IconButton(tooltip:'Cerrar acciones',onPressed:()=>Navigator.pop(ctx),icon:const Icon(Icons.close))]),
            if(available!=null)Text(DateFormat('EEE d/M','es').format(available),style:AppTypography.bodySmall),
            SizedBox(height:AppUiTokens.of(ctx).itemGap),
            ActionNavigationGroup(children:[
              if(row.status==PlanOccurrenceStatus.omitted)
                tile('restore','Restaurar sesión','Volver a dejarla pendiente',Icons.restore),
              if(row.status==PlanOccurrenceStatus.pending)...[
                if(recorded.isNotEmpty&&!plan.goalReached)tile('link','Vincular entrenamiento realizado','Elegir un registro existente',Icons.link),
                tile('postpone','Posponer sesión','Elegir otro día',Icons.event_outlined),
                if(pending.any((o)=>o.id!=row.id))
                  tile('swap','Intercambiar sesión','Cambiar dos posiciones',Icons.swap_horiz),
                if(mayRecover)
                  tile('recover','Recuperar hoy y desplazar pendientes','Priorizar esta sesión',Icons.event_available_outlined),
                if(mayRecover&&available==ProgramAdaptationPolicy.day(now))
                  tile('start','Entrenar esta sesión','Vincularla al programa',Icons.play_circle_outline),
                tile('omit','Omitir sesión','No contará como realizada',Icons.skip_next),
              ],
            ]),
          ])));
      });
    if (action == null || !mounted) return;
    switch (action) {
      case 'link':
        final chosen=recorded.length==1?recorded.single:await showDialog<WorkoutSession>(context:context,builder:(ctx)=>SimpleDialog(
          title:const Text('Entrenamiento realizado'),children:[for(final session in recorded)
            SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,session),child:Text('${session.routineNameSnapshot} · ${AppDateText.medium(session.finishedAt)}'))]));
        if(chosen!=null&&mounted)await _link(prepared,row,chosen,now,available);
        break;
      case 'postpone':
        final today = ProgramAdaptationPolicy.day(now);
        final tomorrow = TrainingProgram.shiftCalendarDays(today, 1);
        final end = (prepared.repeatsWeekly || prepared.scheduleMode == ProgramScheduleMode.fixed)
            ? TrainingProgram.shiftCalendarDays(prepared.adaptation!.week, 6)
            : TrainingProgram.shiftCalendarDays(today, 365);
        if (tomorrow.isAfter(end)) {
          setState(() => _error = 'Esta semana termina hoy. Puedes recuperar la sesión la próxima semana.');
          return;
        }
        final date = await AppDatePicker.show(context: context, initialDate: tomorrow,
          firstDate: tomorrow, lastDate: end);
        if (date != null && mounted) await _apply('Posponer sesión', '$name quedará pendiente hasta la fecha elegida.',
          (p,r,n) => ProgramAdaptationPolicy.postpone(p,r,row.id,n,date));
        break;
      case 'swap':
        final other = await _choose('Intercambiar con', pending.where((o) => o.id != row.id).toList(), byId);
        if (other != null && mounted) await _apply('Intercambiar sesiones',
          'Cambiará el orden de ambas sesiones, no la plantilla ni el historial.',
          (p,r,n) => ProgramAdaptationPolicy.exchange(p,r,row.id,other.id,n));
        break;
      case 'recover':
        await _apply('Recuperar sesión', 'Esta sesión se priorizará hoy y las pendientes podrán desplazarse.',
          (p,r,n) => ProgramAdaptationPolicy.recover(p,r,row.id,n,shiftFollowing:true));
        break;
      case 'omit':
        await _apply('Omitir sesión', 'No contará como completada. Puedes restaurarla durante esta semana.',
          (p,r,n) => ProgramAdaptationPolicy.omit(p,r,row.id,n));
        break;
      case 'restore':
        await _apply('Restaurar sesión', 'Volverá a estar pendiente.',
          (p,r,n) => ProgramAdaptationPolicy.restoreOmitted(p,r,row.id,n));
        break;
      case 'start':
        // Persist the prepared identity before returning it to the launcher.
        if (!await _confirm('Entrenar esta sesión', 'Se vinculará a esta posición del programa. No se alterará el historial.') || !mounted) return;
        if(_busy)return;
        setState(()=>_busy=true);
        try {
          await ref.read(trainingProgramListProvider.notifier).adaptActive((p,r,n) {
            if(p.id!=prepared.id)throw StateError('El programa activo cambió.');
            return ProgramAdaptationPolicy.prepare(p,r,n);
          });
          if (mounted) Navigator.pop(context, PlanningStart(row.routineId,row.id));
        } catch (_) {
          if (mounted) setState(() => _error = 'No se pudo preparar la sesión.');
        } finally {if(mounted)setState(()=>_busy=false);}
        break;
    }
  }

  Future<void> _link(TrainingProgram program, PlanOccurrence row, WorkoutSession session, DateTime now, DateTime? planned) async {
    if(_busy)return;
    final mayRest=planned!=null&&planned.isAfter(ProgramAdaptationPolicy.day(session.finishedAt))&&
      !planned.isBefore(ProgramAdaptationPolicy.day(now))&&TrainingProgram.localWeekStart(planned)==program.adaptation!.week;
    bool rest=mayRest;
    final summary=ProgramWeekPlan.calculate(program:program,routines:ref.read(routineListProvider),now:now);
    final accepted=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>AlertDialog(
      scrollable:true,title:const Text('Vincular entrenamiento'),content:Column(mainAxisSize:MainAxisSize.min,
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(session.routineNameSnapshot),Text('Realizado: ${AppDateText.full(session.finishedAt)}'),
          if(planned!=null)Text('Previsto: ${AppDateText.full(planned)}'),
          if(mayRest)CheckboxListTile(contentPadding:EdgeInsets.zero,value:rest,
            title:Text('Mantener ${AppDateText.medium(planned)} como descanso'),onChanged:(v)=>update(()=>rest=v??false)),
          Text('Progreso semanal: ${summary.completed}/${summary.target} → ${summary.completed+1}/${summary.target}'),
          const Text('Se vinculará el registro existente. No cambiarán los ejercicios ni la fecha real.'),
        ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirmar'))])));
    if(accepted!=true||!mounted||_busy)return;
    setState((){_busy=true;_error=null;});
    try{
      await ref.read(trainingProgramListProvider.notifier).linkRecordedWorkout(program.id,row.id,session.id,
        restDay:rest?planned:null,expectedWeek:program.adaptation!.week);
    }catch(_){if(mounted)setState(()=>_error='No se pudo vincular. Revisa la planificación y el historial.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }

  Future<void> _dismissRecorded(TrainingProgram program, WorkoutSession session) async {
    if(_busy)return;
    setState((){_busy=true;_error=null;});
    try{await ref.read(trainingProgramListProvider.notifier).dismissRecordedWorkout(program.id,session.id,program.adaptation!.week);}
    catch(_){if(mounted)setState(()=>_error='No se pudo guardar la preferencia.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }

  Future<void> _chooseRecordedSlot(TrainingProgram program,WorkoutSession session,List<PlanOccurrence> matches,
      Map<String,DateTime?> dates,DateTime now) async {
    final row=matches.length==1?matches.single:await showDialog<PlanOccurrence>(context:context,builder:(ctx)=>SimpleDialog(
      title:const Text('¿A qué sesión corresponde?'),children:[
        for(final slot in matches)SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,slot),
          child:Text('${session.routineNameSnapshot} · posición ${ProgramAdaptationPolicy.current(program).indexOf(slot)+1}${dates[slot.id]==null?'':' · ${AppDateText.medium(dates[slot.id]!)}'}')),
      ]));
    if(row!=null&&mounted)await _link(program,row,session,now,dates[row.id]);
  }

  Future<void> _unlink(TrainingProgram program, PlanOccurrence row) async {
    if(_busy||!await _confirm('Desvincular entrenamiento','La sesión volverá a quedar pendiente. El historial y tus ajustes de descanso se conservarán.')||!mounted||_busy)return;
    setState((){_busy=true;_error=null;});
    try{await ref.read(trainingProgramListProvider.notifier).unlinkRecordedWorkout(program.id,row.id,program.adaptation!.week);}
    catch(_){if(mounted)setState(()=>_error='No se pudo corregir la vinculación.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }

  AppWeekStripDay _calendarDay({
    required DateTime date, required ProgramWeekPlan plan, required List<PlanOccurrence> rows,
    required Set<int> habitualDays, required Iterable<DateTime> unavailable,
    required Set<String> reservedIds, required DateTime now, required bool finalized,
  }) {
    final slots = plan.slots.where((s) => s.date != null &&
      ProgramAdaptationPolicy.day(s.date!) == date).toList();
    final raw = rows.where((r) => r.date != null &&
      ProgramAdaptationPolicy.day(r.date!) == date).toList();
    final status = slots.any((s) => s.isCompleted) ? AppWeekDayStatus.completed
      : unavailable.contains(date) ? AppWeekDayStatus.adjustedRest
      : slots.any((s) => reservedIds.contains(s.id)) ? AppWeekDayStatus.pendingReview
      : slots.any((s) => s.isPaused) ? AppWeekDayStatus.paused
      : slots.any((s) => s.status == PlanOccurrenceStatus.omitted) ||
          raw.any((r) => r.status == PlanOccurrenceStatus.omitted) ? AppWeekDayStatus.omitted
      : !finalized && slots.any((s) => s.status == PlanOccurrenceStatus.pending)
          ? AppWeekDayStatus.planned : AppWeekDayStatus.none;
    return AppWeekStripDay(weekday: date.weekday, date: date,
      habitual: habitualDays.isEmpty ? null : habitualDays.contains(date.weekday),
      status: status, isToday: date == ProgramAdaptationPolicy.day(now));
  }

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(activeTrainingProgramProvider);
    final routines = ref.watch(routineListProvider);
    final history = ref.watch(workoutHistoryProvider);
    final now = ref.watch(trainingDayClockProvider);
    final colors = AppColors.of(context);
    final ui = AppUiTokens.of(context);
    if (active == null) return Scaffold(appBar:AppBar(title:const Text('Planificación')),
      body:SafeArea(child:Center(child:Padding(padding:ui.pageInsets(),child:const Text('No hay programa activo.')))));
    final prepared = ProgramAdaptationPolicy.prepare(
      ProgramRotationCoordinator.reconcile(active, history), routines, now);
    final plan = ProgramWeekPlan.calculate(program: prepared,routines:routines,now:now);
    final state = prepared.adaptation!;
    final rows = ProgramAdaptationPolicy.current(prepared);
    final projectedDates = {for (final slot in plan.slots) slot.id: slot.date};
    final nextMonday=TrainingProgram.shiftCalendarDays(state.week,7);
    final noMore=ProgramAdaptationPolicy.current(ProgramAdaptationPolicy.prepare(prepared,routines,nextMonday)).map((o)=>o.routineId).toList();
    final finalized = active.durationWeeks > 0 && active.weekAt(now) > active.durationWeeks;
    final forecastOutsideCycle = active.durationWeeks > 0 && active.weekAt(nextMonday) > active.durationWeeks;
    final forecastIds = finalized || forecastOutsideCycle ? const <String>[] :
        _forecastNoMore ? noMore : plan.nextWeekRoutineIds;
    final habitualDays = active.scheduleMode == ProgramScheduleMode.fixed
        ? active.fixedWeekdayRoutineIds.keys.toSet() : active.trainingWeekdays;

    final pending = rows.where((o) => o.status == PlanOccurrenceStatus.pending &&
      !state.bindings.containsValue(o.id)).toList();
    final past = state.occurrences.where((o) => !o.archived && o.week.isBefore(state.week) &&
      (o.status == PlanOccurrenceStatus.expired || o.status == PlanOccurrenceStatus.omitted) &&
      prepared.routineIds.contains(o.routineId)).toList().reversed.toList();
    final byId = {for (final r in routines) r.id:r};
    final flexible = active.scheduleMode == ProgramScheduleMode.flexible;
    final pausedIds = state.pauses.where((p) => p.routineId != null && p.activeAt(now))
      .map((p) => p.routineId!).toSet();
    final mode = flexible ? 'Flexible' : active.scheduleMode == ProgramScheduleMode.fixed ? 'Fijo' : 'Continuo';
    final policy = active.scheduleMode == ProgramScheduleMode.fixed ? '' :
      active.repeatsWeekly ? ' · Repetición semanal' : ' · Rotación por sesiones';
    final canRepair = !active.repeatsWeekly &&
        active.scheduleMode != ProgramScheduleMode.fixed && pending.isNotEmpty;
    final canReview = rows.any((o) => o.status == PlanOccurrenceStatus.pending &&
        state.bindings.containsValue(o.id));
    final allPrograms=ref.watch(trainingProgramListProvider);
    final activeWorkoutId=ref.watch(activeWorkoutProvider).session?.id;
    final candidates=<String,(WorkoutSession,List<PlanOccurrence>)>{};
    if(!plan.goalReached)for(final session in history){
      if(state.dismissedRecordedWorkoutIds.contains(session.id)||TrainingProgram.localWeekStart(session.finishedAt)!=state.week)continue;
      final matches=pending.where((row)=>ProgramAdaptationPolicy.canLinkRecorded(prepared,row,session,now,allPrograms)).toList();
      if(matches.isNotEmpty)candidates[session.id]=(session,matches);
    }
    if (_showActions) {
      return PopScope<PlanningStart>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !_busy) setState(() { _showActions = false; _error = null; });
        },
        child: Scaffold(appBar:AppBar(title:const Text('Adaptar planificación'),leading:IconButton(
          tooltip:'Volver a planificación',onPressed:_busy?null:()=>setState((){_showActions=false;_error=null;}),icon:const Icon(Icons.arrow_back))),
          body:SafeArea(top:false,bottom:false,child:Column(children:[
              if (_busy && !_previewOpen) const LinearProgressIndicator(),
              Flexible(
                child: SingleChildScrollView(
                  key: const ValueKey('adaptive_actions_scroll'),
                  padding: SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (_error != null) Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Text(_error!, style: AppTypography.bodyMedium.copyWith(color: colors.error)),
                    ),
                    const ActionSectionHeading('Disponibilidad'),
                    ActionNavigationGroup(children: [
                      if (TodaysWorkoutStatus.latestCompletedToday(history, now) == null &&
                          !plan.goalReached && !plan.isPaused &&
                          plan.nextSuggestion != null && (plan.nextSuggestion!.date == null ||
                            plan.nextSuggestion!.date == ProgramAdaptationPolicy.day(now)))
                      ActionNavigationTile(icon: Icons.event_busy_outlined, title: 'No puedo entrenar hoy',
                        subtitle: 'Conservar las sesiones; no es una omisión',
                        onTap:_busy?null:()=>_apply('Descansar hoy','La sesión quedará pendiente. En modo fijo podrás recuperarla explícitamente.',
                          (p,r,n)=>ProgramAdaptationPolicy.setUnavailableDays(p,r,n,{
                    ...ProgramAdaptationPolicy.prepare(p,r,n).adaptation!.unavailableDays.where((d)=>!d.isBefore(ProgramAdaptationPolicy.day(n))),
                    ProgramAdaptationPolicy.day(n)}))),
                      ActionNavigationTile(icon: Icons.calendar_month_outlined, title: 'Tengo menos días disponibles',
                        subtitle: 'Solo esta semana',onTap:_busy?null:()=>_editAvailability(prepared,now)),
                    ]),
                    if (pending.length > 1 || canRepair || canReview) ...[
                      const SizedBox(height: AppSpacing.md),
                      const ActionSectionHeading('Orden de entrenamiento'),
                      ActionNavigationGroup(children: [
                      if(pending.length>1)
                        ActionNavigationTile(icon: Icons.swap_horiz_rounded, title: 'Cambiar mi próximo entrenamiento',
                          subtitle: 'Intercambiar dos sesiones sin cambiar el programa',
                          onTap:_busy?null:()async{
                    final first=await _choose('Sesión que quieres cambiar',pending,byId);
                    if(first==null||!mounted)return;
                    final second=await _choose('Entrenar en su lugar',pending.where((o)=>o.id!=first.id).toList(),byId);
                    if(second==null||!mounted)return;
                    await _apply('Intercambiar sesiones','Ambas seguirán en el programa, con el orden intercambiado.',
                      (p,r,n)=>ProgramAdaptationPolicy.exchange(p,r,first.id,second.id,n));
                          }),
                      if (canRepair)
                        ActionNavigationTile(icon: Icons.reorder_rounded, title: 'Reparar orden de rotación',
                          subtitle: 'Reconstruir solo las sesiones pendientes',onTap:_busy?null:()=>_repairRotation(prepared,routines,byId,now)),
                      if (canReview)
                        ActionNavigationTile(icon: Icons.fact_check_outlined, title: 'Revisar sesión en curso',
                          subtitle: 'Liberar únicamente reservas sin entrenamiento guardado',
                          onTap:_busy?null:()async{
                    if(!await _confirm('Revisar reservas','Se conservará cualquier entrenamiento activo o guardado.')||!mounted)return;
                    if (_busy) return;
                    setState(() { _busy = true; _error = null; });
                    try {
                      await ref.read(trainingProgramListProvider.notifier).recoverAbandonedReservations();
                      if (mounted) setState(() => _showActions = false);
                    } catch (_) {
                      if (mounted) setState(() => _error = 'No se pudo revisar las reservas.');
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                          }),
                      ]),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    const ActionSectionHeading('Pausas y recuperación'),
                    ActionNavigationGroup(children: [
                      ActionNavigationTile(
                        icon: plan.isPaused ? Icons.play_circle_outline : Icons.pause_circle_outline,
                        title: plan.isPaused ? 'Reanudar programa' : 'Pausar programa',
                        subtitle: plan.isPaused ? 'Continuar con las sesiones pendientes' : 'Suspender temporalmente',
                        onTap:_busy?null:() => plan.isPaused?
                          _apply('Reanudar programa','Se conservará tu progreso.',
                    (p,r,n)=>ProgramAdaptationPolicy.resume(p,n)):_pause(null)),
                      ActionNavigationTile(icon: Icons.healing_outlined, title: 'Lesión o molestia física',
                        subtitle: 'Pausar temporalmente rutinas afectadas',
                        onTap:_busy?null:()=>_pauseRoutines(routines.where((r)=>active.routineIds.contains(r.id)).toList())),
                      if(pausedIds.isNotEmpty)
                        ActionNavigationTile(icon: Icons.play_circle_outline, title: 'Reanudar rutinas pausadas',
                          subtitle:pausedIds.map((id)=>byId[id]?.name??id).join(' · '),
                          onTap:_busy?null:()=>_apply('Reanudar rutinas','Se volverán a incluir en el plan.',
                    (p,r,n)=>ProgramAdaptationPolicy.resume(p,n,routineIds:pausedIds))),
                      if(past.isNotEmpty && pending.isNotEmpty)
                        ActionNavigationTile(icon: Icons.history_rounded, title: 'Recuperar sesión de otra semana',
                          subtitle: 'Elegir una sesión anterior pendiente de recuperar',
                          onTap:_busy?null:()async{
                    final old=await _choose('Sesión anterior',past,byId);
                    if(old==null||!mounted)return;
                    final replace=await _choose('Sustituir sesión pendiente',pending,byId);
                    if(replace==null||!mounted)return;
                    await _apply('Recuperar sesión anterior','La pendiente elegida quedará omitida, no completada.',
                      (p,r,n)=>ProgramAdaptationPolicy.recoverPrevious(p,r,old.id,replace.id,n));
                          }),
                    ]),
                    const SizedBox(height: AppSpacing.md),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.shield_outlined, color: colors.primary, size: 20),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(child: Text('Tu historial de entrenamiento se conserva.',
                        style: AppTypography.bodySmall.copyWith(color: colors.textSecondary))),
                    ]),
                    const SizedBox(height: AppSpacing.xs),
                    Text('Para entrenar sin cambiar el programa, inicia una rutina independiente desde Mis rutinas.',
                      style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
                  ]),
                ),
              ),
            ])),
        ),
      );
    }
    return PopScope<PlanningStart>(canPop:!_busy,child:Scaffold(
      appBar:AppBar(title:Text(flexible?'Planificación flexible':'Planificación'),leading:IconButton(
        tooltip:'Cerrar planificación',onPressed:_busy?null:()=>Navigator.pop(context),icon:const Icon(Icons.arrow_back)),
        actions:[IconButton(key:const ValueKey('adaptive_open_actions'),tooltip:'Adaptar planificación',
          onPressed:_busy?null:()=>setState((){_showActions=true;_error=null;}),icon:const Icon(Icons.tune_rounded))]),
      body:SafeArea(top:false,bottom:false,child:SingleChildScrollView(
        key: const ValueKey('adaptive_calendar_scroll'),
        padding: SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PremiumCard(
            key: const ValueKey('adaptive_program_summary'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Programa activo', style: AppTypography.labelMedium.copyWith(color: colors.textSecondary)),
              const SizedBox(height: AppSpacing.xxs),
              Text(active.name, style: AppTypography.headlineMedium),
              SizedBox(height: ui.itemGap),
              Text(active.durationWeeks > 0
                ? 'Semana ${active.weekAt(now).clamp(1, active.durationWeeks)} de ${active.durationWeeks}'
                : 'Semana ${active.weekAt(now)}',
                style: AppTypography.headlineLarge),
              const SizedBox(height: AppSpacing.xxs),
              Text('$mode$policy', style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
              SizedBox(height: ui.itemGap),
              Divider(height: 1, color: colors.surfaceBorder),
              SizedBox(height: ui.itemGap),
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: AppSpacing.xs, runSpacing: AppSpacing.xxs, children: [
                Text('${plan.completed}/${plan.target}', key: const ValueKey('adaptive_week_count'),
                  style: AppTypography.displaySmall.copyWith(color: colors.primary)),
                Text('sesiones completadas', style: AppTypography.bodyMedium.copyWith(color: colors.textSecondary)),
              ]),
              const SizedBox(height: AppSpacing.xs),
              LinearProgressIndicator(key: const ValueKey('adaptive_week_progress'),
                value: plan.target == 0 ? 0 : (plan.completed / plan.target).clamp(0.0, 1.0).toDouble(),
                minHeight: 6, color: colors.primary, backgroundColor: colors.surfaceHigh,
                borderRadius: BorderRadius.circular(AppRadius.full)),
              const SizedBox(height: AppSpacing.xs),
              Text('${AppDateText.short(state.week)} – ${AppDateText.short(TrainingProgram.shiftCalendarDays(state.week,6))}',
                style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
            ]),
          ),
          if (finalized) const Padding(padding: EdgeInsets.only(top: AppSpacing.xs), child: Text('Programa finalizado')),
          if (plan.isPaused) const Padding(padding:EdgeInsets.only(top:8),child:Text('Programa en pausa')),
          if (plan.goalReached) const Padding(padding:EdgeInsets.only(top:8),child:Text('Objetivo semanal cumplido')),
          if (plan.closedBelowGoal) Padding(padding:const EdgeInsets.only(top:8),child:Text('Planificación cerrada · ${plan.completed} de ${plan.target} sesiones realizadas')),
          if (state.unavailableDays.any((d)=>!d.isBefore(ProgramAdaptationPolicy.day(now))))
            const Padding(padding:EdgeInsets.only(top:8),child:Text('Disponibilidad temporal ajustada esta semana')),
          if (_error != null) Padding(padding:const EdgeInsets.only(top:8),
            child:Text(_error!,style:TextStyle(color:colors.error))),
          if(candidates.isNotEmpty) ...[
            SizedBox(height:ui.sectionGap),
            PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Entrenamientos sin vincular',style:AppTypography.headlineSmall),
            const Text('Puedes asociar un registro existente a la sesión pendiente correspondiente.'),
            for(final (session,matches) in candidates.values) ...[
              ListTile(contentPadding:EdgeInsets.zero,title:Text(session.routineNameSnapshot),
                subtitle:Text(AppDateText.medium(session.finishedAt)),leading:Icon(Icons.link,color:colors.primary)),
              Wrap(spacing:ui.itemGap,children:[
                TextButton(onPressed:_busy?null:()=>_chooseRecordedSlot(prepared,session,matches,projectedDates,now),child:const Text('Vincular al programa')),
                TextButton(onPressed:_busy?null:()=>_dismissRecorded(prepared,session),child:const Text('Mantener independiente')),
              ]),
            ],
          ])),
          ],
          if(!flexible)...[
            SizedBox(height: ui.sectionGap),
            Text(habitualDays.isNotEmpty ? 'Días habituales' : 'Esta semana', style: AppTypography.headlineMedium),
            SizedBox(height: ui.itemGap),
            AppWeekStrip(key: const ValueKey('adaptive_week_strip'), days: [
              for (var i = 0; i < 7; i++) _calendarDay(
                date: TrainingProgram.shiftCalendarDays(state.week, i),
                plan: plan, rows: rows, habitualDays: habitualDays,
                unavailable: state.unavailableDays, reservedIds: state.bindings.values.toSet(),
                now: now, finalized: finalized),
            ]),
            const SizedBox(height: AppSpacing.xs),
            Text(habitualDays.isNotEmpty
              ? 'Días resaltados: habituales · Iconos: estado de esta semana'
              : 'Iconos: estado de esta semana',
              style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
          ],
          SizedBox(height: ui.sectionGap),
          Text(flexible ? 'Orden de rotación' : 'Sesiones de la semana',style:AppTypography.headlineMedium),
          const SizedBox(height:AppSpacing.xs),
          if (rows.isNotEmpty)
            ActionNavigationGroup(children: [
          for (final (index,row) in rows.indexed)
            Builder(builder:(context){
              final done = row.status == PlanOccurrenceStatus.completed;
              final omitted = row.status == PlanOccurrenceStatus.omitted;
              final paused = state.routinePausedAt(row.routineId,now);
              final next = row.id == plan.nextSuggestion?.occurrenceId;
              final reserved = state.bindings.containsValue(row.id);
              final live=activeWorkoutId!=null&&state.bindings[activeWorkoutId]==row.id;
              final recorded=history.where((s)=>s.id==row.workoutId).firstOrNull;
              final date = flexible ? row.notBefore : projectedDates[row.id];
              final missed = !flexible && active.scheduleMode == ProgramScheduleMode.fixed &&
                row.status == PlanOccurrenceStatus.pending && date != null && date.isBefore(ProgramAdaptationPolicy.day(now));
              final label = done?(row.retrospective?'Completada · Vinculada':'Completada'):omitted?'Omitida':paused?'Pausada':reserved?(live?'En curso':'Pendiente de revisar'):
                missed?'Pendiente de recuperar':row.notBefore!=null&&row.notBefore!.isAfter(ProgramAdaptationPolicy.day(now))?'Pospuesta':
                next?'Siguiente sesión':!flexible&&date==null&&active.scheduleMode==ProgramScheduleMode.continuous?'Pendiente · sin día disponible':'Pendiente';
              return ListTile(key:ValueKey('adaptive_slot_${row.id}'),
                contentPadding: EdgeInsets.symmetric(horizontal: ui.cardPadding, vertical: AppSpacing.xxs),
                titleTextStyle: AppTypography.headlineSmall.copyWith(color: colors.textPrimary),
                subtitleTextStyle: AppTypography.bodySmall.copyWith(color: colors.textSecondary),
                leading:done?Icon(Icons.check_circle_outline,color:colors.success):
                  paused?Icon(Icons.pause_circle_outline,color:colors.textSecondary):
                  omitted?const Icon(Icons.skip_next):next?Icon(Icons.radio_button_checked,color:colors.primary):
                  Text('${index+1}',style:AppTypography.labelMedium),
                title:Text(recorded?.routineNameSnapshot??byId[row.routineId]?.name??'Rutina no disponible'),
                onTap:done&&recorded!=null&&!_busy?()=>RecentWorkoutDetails.show(context,recorded,ref.read(settingsProvider).weightUnit):null,
                subtitle:Text([if (!flexible && date!=null) DateFormat('EEE d/M','es').format(date),
                  if (!done && row.notBefore!=null && (flexible||date==null)) 'Pospuesta hasta ${DateFormat('d/M').format(row.notBefore!)}',
                  label].join(' · ')),
                trailing:done?(row.retrospective?IconButton(tooltip:'Corregir vinculación',onPressed:_busy?null:()=>_unlink(prepared,row),icon:const Icon(Icons.link_off)):recorded!=null?const Icon(Icons.chevron_right):null):reserved?null:IconButton(tooltip:'Adaptar sesión ${index+1}',
                  onPressed:_busy?null:()=>_slotActions(prepared,row,pending,byId,now),
                  icon:const Icon(Icons.more_horiz)));
            }),
          ]),
          if (rows.isEmpty) const Text('No hay sesiones previstas.'),
          const SizedBox(height:AppSpacing.md),
          ActionNavigationGroup(children: [
          ExpansionTile(key:const ValueKey('adaptive_next_week'),
            tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            childrenPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            initiallyExpanded:_nextWeek,onExpansionChanged:(v)=>_nextWeek=v,
            leading: Icon(Icons.date_range_outlined, color: colors.primary),
            title:const Text('Próxima semana'),subtitle:const Text('Estimación según lo que entrenes esta semana'),
            children:[
              SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Si no entreno más esta semana'),
                subtitle:const Text('Desactiva para estimar las sesiones disponibles'),value:_forecastNoMore,
                onChanged:(v)=>setState(()=>_forecastNoMore=v)),
              for (final (i,id) in forecastIds.indexed)
              ListTile(dense:true,contentPadding:EdgeInsets.zero,leading:Text('${i+1}'),
                title:Text(byId[id]?.name??'Rutina no disponible'))]),
          ]),
          SizedBox(height:ui.itemGap),
          ActionNavigationGroup(children:[
            ExpansionTile(title:const Text('Distribución prevista por rutina'),
              subtitle:const Text('Resto de esta semana y próxima'),
              children:[
                for(final entry in ProgramPlanInsights.calculate(program:prepared,routines:routines,now:now).next14RoutineCounts.entries)
                  ListTile(dense:true,title:Text(byId[entry.key]?.name??'Rutina no disponible'),
                    trailing:Text('×${entry.value}')),
              ]),
          ]),
          if(_busy && !_previewOpen) const LinearProgressIndicator(),
        ], // Column children
        ), // Column
      ), // SingleChildScrollView
      ), // SafeArea
    ), // Scaffold
    ); // PopScope
  }
}
