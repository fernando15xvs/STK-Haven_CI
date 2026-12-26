import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/app_reorderable_row.dart';
import 'package:gym_tracker/core/theme/components/adaptive_action_row.dart';
import 'package:gym_tracker/core/theme/components/app_date_picker.dart';
import 'dart:convert';
import 'package:core/features/programs/application/program_schedule_projector.dart';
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

  Widget _footer(BuildContext ctx, VoidCallback? confirm,{String label='Confirmar'}) =>
    AdaptiveActionRow(children:[
      OutlinedButton(style:AdaptiveActionRow.outlinedStyle(ctx),onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
      FilledButton(style:AdaptiveActionRow.filledStyle(ctx),onPressed:confirm,child:Text(label)),
    ]);

  Future<bool> _confirm(String title,String message) async =>
    await BottomActionSheet.show<bool>(context:context,title:title,
      children:[Text(message)],footerBuilder:(ctx)=>_footer(ctx,()=>Navigator.pop(ctx,true)))==true;

  Future<T?> _select<T>(String title,List<T> options,String Function(T) label,
      {String? description}) => BottomActionSheet.show<T>(context:context,title:title,
    contentBuilder:(ctx)=>Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      if(description!=null)...[Text(description),SizedBox(height:AppUiTokens.of(ctx).itemGap)],
      ActionNavigationGroup(children:[
        for(final option in options)ActionNavigationTile(icon:Icons.list_alt_outlined,
          title:label(option),onTap:()=>Navigator.pop(ctx,option)),
      ]),
    ]));

  Future<T?> _form<T>(String title,Widget Function(BuildContext,StateSetter) body,
      T? Function() result,{String label='Continuar'}) => BottomActionSheet.open<T>(
    context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AppSheetFrame(
      title:title,onClose:()=>Navigator.pop(ctx),content:body(ctx,change),
      footer:_footer(ctx,result()==null?null:()=>Navigator.pop(ctx,result()),label:label))));

  Future<void> _apply(String title, String description, _PlanCommand command, {bool record = true}) async {
    if (_busy||ref.read(activeWorkoutProvider).isActive) return;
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
      if(active.durationWeeks>0&&active.weekAt(now)>active.durationWeeks)throw StateError('El programa finalizó.');
      final after = command(before,routines,now);
      final preview = ProgramWeekPlan.calculate(program:after,routines:routines,now:now);
      final names = {for(final r in routines) r.id:r.name};
      String label(String id) => names[id] ?? 'Rutina no disponible';
      final accepted = await BottomActionSheet.show<bool>(context:context,title:title,
        contentBuilder:(ctx)=>Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(description),
          const SizedBox(height:AppSpacing.md),
          Text('Esta semana · ${preview.completed}/${preview.target}',style:AppTypography.headlineSmall),
          for(final slot in preview.slots.where((s)=>!s.isCompleted))
            Padding(padding:const EdgeInsets.only(top:AppSpacing.xs),
              child:Text('${label(slot.routineId)} · ${slot.status==PlanOccurrenceStatus.omitted?'Omitida':slot.isPaused?'Pausada':slot.date==null?(after.scheduleMode==ProgramScheduleMode.flexible?'Pendiente · orden flexible':'Sin fecha asignada'):DateFormat('d/M').format(slot.date!)}',
                style:AppTypography.bodySmall)),
          const SizedBox(height:AppSpacing.md),
          Text('Próxima semana · estimación',style:AppTypography.headlineSmall),
          if(preview.nextWeekRoutineIds.isEmpty)const Text('Sin sesiones previstas'),
          for(final (index,id) in preview.nextWeekRoutineIds.indexed)
            Padding(padding:const EdgeInsets.only(top:AppSpacing.xs),
              child:Text('${index+1}. ${label(id)}',style:AppTypography.bodySmall)),
          const Text('Estimación según las oportunidades restantes. Si cambia la disponibilidad, cambia la proyección.'),
          if(preview.isPaused) const Text('Programa en pausa. La proyección puede cambiar al reanudar.'),
        ]),
        footerBuilder:(ctx)=>_footer(ctx,()=>Navigator.pop(ctx,true)),
      );
      if(accepted!=true||!mounted)return;
      setState(() => _previewOpen = false);
      final expected = jsonEncode(before.toJson());
      await ref.read(trainingProgramListProvider.notifier).adaptActive((p,r,n) {
        final latest=ProgramAdaptationPolicy.prepare(p,r,n);
        if (ref.read(activeWorkoutProvider).isActive || ProgramAdaptationPolicy.day(n)!=ProgramAdaptationPolicy.day(now) ||
            jsonEncode(latest.toJson())!=expected) {
          throw StateError('La planificación cambió. Revisa la vista previa.');
        }
        final updated=command(latest,r,n);
        return record?ProgramAdaptationPolicy.recordChange(latest,updated,n,title):updated;
      });
      if (mounted && _showActions) setState(() => _showActions = false);
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message.toString());
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo aplicar el cambio. Revisa las sesiones pendientes.');
    } finally {
      if (mounted) setState(() { _busy = false; _previewOpen = false; });
    }
  }

  String _slotLabel(PlanOccurrence row,Map<String,Routine> byId) {
    final active=ref.read(activeTrainingProgramProvider);
    final now=ref.read(trainingDayClockProvider);
    DateTime? date;
    if(active!=null) {
      final plan=ProgramWeekPlan.calculate(program:active,
        routines:ref.read(routineListProvider),now:now);
      if(row.week==plan.weekStart) {
        date=plan.slots.where((slot)=>slot.id==row.id).firstOrNull?.date;
      } else {
        date=row.date;
      }
    }
    final name=byId[row.routineId]?.name??'Rutina no disponible';
    return '$name · ${date==null?'Sin fecha asignada':AppDateText.medium(date)}';
  }

  Future<PlanOccurrence?> _choose(String title,List<PlanOccurrence> rows,Map<String,Routine> byId) =>
    _select(title,rows,(row)=>'${rows.indexOf(row)+1}. ${_slotLabel(row,byId)}');

  Future<void> _exchange(List<PlanOccurrence> pending,Map<String,Routine> byId) async {
    final programId=ref.read(activeTrainingProgramProvider)?.id;
    final today=ProgramAdaptationPolicy.day(ref.read(trainingDayClockProvider));
    final selected=<String>[];
    final result=await _form<(String,String)>('Intercambiar sesiones',(ctx,change)=>
      Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const Text('Selecciona dos sesiones pendientes. El orden base y el historial se conservan.'),
        SizedBox(height:AppUiTokens.of(ctx).itemGap),
        Text('${selected.length}/2 seleccionadas',style:AppTypography.bodySmall),
        for(final row in pending) CheckboxListTile(
          contentPadding:EdgeInsets.zero,
          value:selected.contains(row.id),
          title:Text(_slotLabel(row,byId)),
          onChanged:selected.length==2&&!selected.contains(row.id)?null:(checked)=>change((){
            if(checked==true){selected.add(row.id);}else{selected.remove(row.id);}
          }),
        ),
      ]),()=>selected.length==2?(selected[0],selected[1]):null,label:'Revisar cambio');
    if(result==null||!mounted)return;
    await _apply('Intercambiar sesiones','Ambas seguirán en el programa, con el orden intercambiado.',
      (p,r,n){
        if(p.id!=programId||ProgramAdaptationPolicy.day(n)!=today)throw StateError('La planificación cambió.');
        return ProgramAdaptationPolicy.exchange(p,r,result.$1,result.$2,n);
      });
  }

  Future<void> _advance(TrainingProgram prepared,PlanOccurrence row,DateTime original,DateTime now,Map<String,Routine> byId) async {
    final today=ProgramAdaptationPolicy.day(now);
    final name=byId[row.routineId]?.name??'Rutina';
    await _apply('Adelantar sesión',
      'Antes: ${AppDateText.full(original)} · $name.\nDespués: ${AppDateText.full(today)} · $name.\nEl día original quedará como descanso. No se iniciará ni completará ninguna sesión.',
      (p,r,n){
        if(p.id!=prepared.id||ProgramAdaptationPolicy.day(n)!=today||
            ref.read(activeWorkoutProvider).isActive||
            TodaysWorkoutStatus.latestCompletedToday(ref.read(workoutHistoryProvider),n)!=null){
          throw StateError('La planificación cambió.');
        }
        return ProgramAdaptationPolicy.advance(p,r,row.id,n,original);
      });
  }

  Future<void> _absenceToday(TrainingProgram prepared,DateTime now) async {
    final routines=ref.read(routineListProvider);
    final today=ProgramAdaptationPolicy.day(now), state=prepared.adaptation!;
    final options=<DateTime>[
      for(var d=TrainingProgram.shiftCalendarDays(today,1);
          d.isBefore(TrainingProgram.shiftCalendarDays(state.week,7));d=TrainingProgram.shiftCalendarDays(d,1))
        if(!ProgramAdaptationPolicy.isAvailableOn(prepared,routines,d)&&
          !prepared.completions.any((c)=>ProgramAdaptationPolicy.day(c.completedAt)==d))d,
    ];
    final action=await _select('No puedo entrenar hoy',[
      if(options.isNotEmpty)'swap','availability','rest'
    ],(id)=>switch(id){
      'swap'=>'Intercambiar con un día de descanso',
      'availability'=>'Reorganizar disponibilidad semanal',
      _=>'Descansar hoy',
    });
    if(action==null||!mounted)return;
    if(action=='availability'){await _editAvailability(prepared,now);return;}
    if(action=='swap'){
      final date=await _select('Elegir día disponible',options,AppDateText.full);
      if(date==null||!mounted)return;
      await _apply('Intercambiar días','El cambio solo afecta esta semana. No se completa ninguna sesión automáticamente.',
        (p,r,n)=>ProgramAdaptationPolicy.exchangeRestDay(p,r,n,today,date));
      return;
    }
    await _apply('Descansar hoy','La sesión queda pendiente. Puedes continuar cuando estés disponible.',
      (p,r,n)=>ProgramAdaptationPolicy.setUnavailableDays(p,r,n,{
        ...ProgramAdaptationPolicy.prepare(p,r,n).adaptation!.unavailableDays.where((d)=>!d.isBefore(today)&&TrainingProgram.localWeekStart(d)==state.week),today}));
  }

  Future<void> _editAvailability(TrainingProgram prepared, DateTime now) async {
    final today = ProgramAdaptationPolicy.day(now);
    final end = TrainingProgram.shiftCalendarDays(prepared.adaptation!.week,7);
    final routines=ref.read(routineListProvider);
    final state=prepared.adaptation!;
    final days=<DateTime>[for(var d=state.week;d.isBefore(end);d=TrainingProgram.shiftCalendarDays(d,1))d];
    final completed=prepared.completions.map((c)=>ProgramAdaptationPolicy.day(c.completedAt)).toSet();
    final editable=days.where((d)=>!d.isBefore(today)&&!completed.contains(d)).toSet();
    final original={for(final d in editable)d:ProgramAdaptationPolicy.availabilityOverride(prepared,d)};
    final selected=Map<DateTime,bool?>.from(original);
    final result=await _form<Map<DateTime,bool?>>('Disponibilidad de esta semana',(ctx,change)=>
      Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const Text('Habitual conserva la configuración del programa. Los cambios explícitos solo afectan esta semana.'),
        for(final d in days) Padding(padding:const EdgeInsets.only(top:AppSpacing.sm),child:
          editable.contains(d)?Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(AppDateText.full(d)),
            AppSelectFormField<String>(initialValue:selected[d]==null?'habitual':selected[d]==true?'available':'blocked',
              isExpanded:true,items:[
                DropdownMenuItem(value:'habitual',child:Text(ProgramScheduleProjector.isTrainingDay(prepared,routines,d)?'Habitual · Disponible':'Habitual · Descanso')),
                const DropdownMenuItem(value:'available',child:Text('Disponible excepcional')),
                const DropdownMenuItem(value:'blocked',child:Text('No disponible')),
              ],
              onChanged:(value)=>change(()=>selected[d]=value=='habitual'?null:value=='available')),
          ]):ListTile(contentPadding:EdgeInsets.zero,title:Text(AppDateText.full(d)),
            subtitle:Text(completed.contains(d)?'Sesión registrada':'Fecha anterior · sin cambios'))),
      ]),()=>selected.entries.any((e)=>e.value!=original[e.key])?
        {for(final e in selected.entries)if(e.value!=original[e.key])e.key:e.value}:null,label:'Revisar cambio');
    if(result==null||result.isEmpty||!mounted)return;
    await _apply('Guardar disponibilidad','Solo se modificarán los días seleccionados. No se alteran los entrenamientos registrados.',
      (p,r,n){
        if(p.id!=prepared.id||ProgramAdaptationPolicy.day(n)!=today||
            result.keys.any((d)=>ProgramAdaptationPolicy.availabilityOverride(p,d)!=original[d]))throw StateError('La planificación cambió.');
        return ProgramAdaptationPolicy.editAvailability(p,r,n,result);
      });
  }

  Future<void> _repairRotation(TrainingProgram prepared, List<Routine> routines,
      Map<String,Routine> byId, DateTime now) async {
    final selected=await _select('¿Qué rutina debe seguir?',prepared.routineIds,
      (id)=>byId[id]?.name??'Rutina no disponible',
      description:'Solo se reconstruirán las sesiones pendientes. Se conservan las completadas y omitidas.');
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

  Future<void> _editRotationOrder(TrainingProgram prepared, Map<String,Routine> byId) async {
    final order=prepared.routineIds.toList();
    final selected=await _form<List<String>>('Corregir ciclo de rotación',(ctx,change)=>
      Column(mainAxisSize:MainAxisSize.min,children:[
        const Text('Orden base que continúa entre semanas. Se conservan los registros completados.'),
        ReorderableListView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles:false,itemCount:order.length,
          onReorder:(from,to)=>change((){
            if(to>from)to--;
            final id=order.removeAt(from);order.insert(to,id);
          }),
          itemBuilder:(context,index)=>AppReorderableRow(key:ValueKey(order[index]),index:index,
            title:Text(byId[order[index]]?.name??order[index]),
            subtitle:Text('Posición ${index+1}'))),
      ]),()=>List<String>.of(order));
    if(selected==null||!mounted)return;
    final next=await _select('¿Qué rutina debe seguir?',selected,(id)=>byId[id]?.name??id);
    if(next==null||!mounted)return;
    await _apply('Corregir ciclo de rotación',
      'Se reconstruirán solo las posiciones pendientes según el nuevo ciclo. Historial, omisiones y pausas se conservan.',
      (p,r,n)=>ProgramAdaptationPolicy.repairRotationOrder(p,r,n,selected,next));
  }

  Future<void> _pauseRoutines(List<Routine> routines) => _pause(null,routines:routines);

  Future<void> _pause(Set<String>? ids,{List<Routine>? routines}) async {
    final selected=<String>{...?ids};
    String? choice;
    DateTime? until;
    final now=ref.read(trainingDayClockProvider);
    final today=ProgramAdaptationPolicy.day(now);
    final tomorrow=TrainingProgram.shiftCalendarDays(today,1);
    final monday=TrainingProgram.shiftCalendarDays(TrainingProgram.localWeekStart(today),7);
    final programId=ref.read(activeTrainingProgramProvider)?.id;
    final result=await _form<bool>(routines!=null?'Pausar rutinas':'Pausar programa',(ctx,change)=>
      Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(routines!=null)...[
          const Text('Selecciona las rutinas afectadas.'),
          for(final routine in routines)CheckboxListTile(contentPadding:EdgeInsets.zero,
            value:selected.contains(routine.id),title:Text(routine.name),
            onChanged:(v)=>change((){if(v==true){selected.add(routine.id);}else{selected.remove(routine.id);}})),
          SizedBox(height:AppUiTokens.of(ctx).itemGap),
        ],
        Text('Duración de la pausa',style:AppTypography.headlineSmall),
        for(final option in [('tomorrow','Hasta mañana'),('week','Hasta el próximo lunes'),('manual','Hasta que decida reanudar'),('date','Hasta una fecha')])
          RadioListTile<String>(contentPadding:EdgeInsets.zero,value:option.$1,groupValue:choice,
            title:Text(option.$2),onChanged:(v)=>change(()=>choice=v)),
        if(choice=='date')ActionNavigationTile(icon:Icons.calendar_today_outlined,
          title:until==null?'Elegir fecha':AppDateText.full(until!),onTap:()async{
            final date=await AppDatePicker.show(context:ctx,initialDate:until??tomorrow,
              firstDate:tomorrow,lastDate:TrainingProgram.shiftCalendarDays(today,365));
            if(date!=null&&ctx.mounted)change(()=>until=date);
          }),
      ]),()=>choice!=null&&(choice!='date'||until!=null)&&(routines==null||selected.isNotEmpty)?true:null,
      label:'Revisar pausa');
    if(result!=true||!mounted)return;
    final end=switch(choice){'tomorrow'=>tomorrow,'week'=>monday,'date'=>until,_=>null};
    await _apply('Confirmar pausa','Se conserva tu historial. Las rutinas pausadas no se sugerirán.',
      (p,r,n){
        if(p.id!=programId||ProgramAdaptationPolicy.day(n)!=today)throw StateError('La planificación cambió.');
        return ProgramAdaptationPolicy.pause(p,r,n,routineIds:routines!=null?selected:ids,until:end);
      });
  }

  Future<void> _resumeRoutines(Set<String> pausedIds,Map<String,Routine> byId) async {
    final selected=<String>{};
    final result=await _form<Set<String>>('Reanudar rutinas',(ctx,change)=>Column(
      mainAxisSize:MainAxisSize.min,children:[
        for(final id in pausedIds)CheckboxListTile(contentPadding:EdgeInsets.zero,
          value:selected.contains(id),title:Text(byId[id]?.name??id),
          onChanged:(v)=>change((){if(v==true){selected.add(id);}else{selected.remove(id);}})),
      ]),()=>selected.isEmpty?null:selected,label:'Revisar cambio');
    if(result==null||!mounted)return;
    await _apply('Reanudar rutinas','Las rutinas seleccionadas volverán a estar disponibles.',
      (p,r,n)=>ProgramAdaptationPolicy.resume(p,n,routineIds:result));
  }

  Future<void> _slotActions(TrainingProgram prepared, PlanOccurrence row,
      List<PlanOccurrence> pending, Map<String,Routine> byId, DateTime now) async {
    final name = byId[row.routineId]?.name ?? 'Rutina';
    final plan = ProgramWeekPlan.calculate(program:prepared,routines:ref.read(routineListProvider),now:now);
    final completedToday=TodaysWorkoutStatus.latestCompletedToday(ref.read(workoutHistoryProvider),now)!=null;
    final available=ProgramAdaptationPolicy.scheduledOpportunity(prepared,ref.read(routineListProvider),row,now);
    final mayRecover=!completedToday&&!plan.goalReached&&!plan.isPaused&&!ref.read(activeWorkoutProvider).isActive&&
        !prepared.adaptation!.routinePausedAt(row.routineId,now)&&
        !prepared.adaptation!.unavailableDays.contains(ProgramAdaptationPolicy.day(now));
    final programs=ref.read(trainingProgramListProvider);
    final recorded=ref.read(workoutHistoryProvider).where((s)=>ProgramAdaptationPolicy.canLinkRecorded(prepared,row,s,now,programs)).toList();
    final action=await BottomActionSheet.show<String>(context:context,title:name,
      contentBuilder:(ctx){
        ActionNavigationTile tile(String id,String title,String subtitle,IconData icon)=>
          ActionNavigationTile(icon:icon,title:title,subtitle:subtitle,onTap:()=>Navigator.pop(ctx,id));
        return Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          if(available!=null)...[Text(AppDateText.full(available)),SizedBox(height:AppUiTokens.of(ctx).itemGap)],
          ActionNavigationGroup(children:[
            if(row.status==PlanOccurrenceStatus.omitted)
              tile('restore','Restaurar sesión','Volver a dejarla pendiente',Icons.restore),
            if(row.status==PlanOccurrenceStatus.pending)...[
              if(recorded.isNotEmpty&&!plan.goalReached)tile('link','Vincular entrenamiento realizado','Elegir un registro existente',Icons.link),
              tile('postpone',row.notBefore==null?'Posponer sesión':'Cambiar fecha','Elegir desde cuándo estará disponible',Icons.event_outlined),
              if(row.notBefore!=null||(prepared.scheduleMode==ProgramScheduleMode.fixed&&available==null))
                tile('cancel_postpone',prepared.scheduleMode==ProgramScheduleMode.fixed?'Corregir fecha':'Cancelar aplazamiento',
                  'Quitar la restricción de fecha sin modificar registros',Icons.undo),
              if(prepared.adaptation!.unavailableDays.contains(ProgramAdaptationPolicy.day(now)))
                tile('availability','Revisar disponibilidad','Hoy está marcado como no disponible',Icons.event_busy),
              if(pending.any((o)=>o.id!=row.id))tile('swap','Intercambiar sesión','Cambiar dos posiciones',Icons.swap_horiz),
              if(mayRecover)tile('recover','Recuperar hoy y desplazar pendientes','Priorizar esta sesión',Icons.event_available_outlined),
              if(mayRecover&&available==ProgramAdaptationPolicy.day(now))
                tile('start','Entrenar esta sesión','Vincularla al programa',Icons.play_circle_outline),
              tile('omit','Omitir sesión','No contará como realizada',Icons.skip_next),
            ],
          ]),
        ]);
      });
    if (action == null || !mounted) return;
    switch (action) {
      case 'link':
        final chosen=recorded.length==1?recorded.single:await _select('Entrenamiento realizado',recorded,(session)=>'${session.routineNameSnapshot} · ${AppDateText.medium(session.finishedAt)}');
        if(chosen!=null&&mounted)await _link(prepared,row,chosen,now,available);
        break;
      case 'postpone':
        final today = ProgramAdaptationPolicy.day(now);
        final tomorrow = row.notBefore!=null||prepared.scheduleMode==ProgramScheduleMode.fixed&&row.date==null?today:TrainingProgram.shiftCalendarDays(today, 1);
        final end = (prepared.repeatsWeekly || prepared.scheduleMode == ProgramScheduleMode.fixed)
            ? TrainingProgram.shiftCalendarDays(prepared.adaptation!.week, 6)
            : TrainingProgram.shiftCalendarDays(today, 365);
        if (tomorrow.isAfter(end)) {
          setState(() => _error = 'Esta semana termina hoy. Puedes recuperar la sesión la próxima semana.');
          return;
        }
        final date = await AppDatePicker.show(context: context, initialDate: tomorrow,
          firstDate: tomorrow, lastDate: end);
        if (date != null && mounted) await _apply('Posponer sesión', 'La fecha elegida es la primera fecha posible; revisa la fecha realmente asignada antes de confirmar.',
          (p,r,n) => ProgramAdaptationPolicy.postpone(p,r,row.id,n,date));
        break;
      case 'availability':
        await _editAvailability(prepared,now);
        break;
      case 'cancel_postpone':
        DateTime? fixedDate;
        bool prioritize=false;
        if(prepared.scheduleMode==ProgramScheduleMode.fixed) {
          final today=ProgramAdaptationPolicy.day(now);
          fixedDate=await AppDatePicker.show(context:context,initialDate:today,firstDate:today,
            lastDate:TrainingProgram.shiftCalendarDays(prepared.adaptation!.week,6));
          if(fixedDate==null||!mounted)return;
        } else {
          final position=await _select('Cancelar aplazamiento',['keep','first'],
            (value)=>value=='keep'?'Conservar posición actual':'Colocar al inicio de las pendientes',
            description:'La disponibilidad y el historial se conservarán.');
          if(position==null||!mounted)return;
          prioritize=position=='first';
        }
        await _apply('Cancelar aplazamiento',
          'Se retirará la restricción de fecha sin cambiar los días de descanso. Revisa la distribución resultante.',
          (p,r,n)=>ProgramAdaptationPolicy.cancelPostponement(p,r,row.id,n,fixedDate:fixedDate,prioritize:prioritize));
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
    final accepted=await _form<bool>('Vincular entrenamiento',(ctx,update)=>Column(
      mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(session.routineNameSnapshot),Text('Realizado: ${AppDateText.full(session.finishedAt)}'),
        if(planned!=null)Text('Previsto: ${AppDateText.full(planned)}'),
        if(mayRest)CheckboxListTile(contentPadding:EdgeInsets.zero,value:rest,
          title:Text('Mantener ${AppDateText.medium(planned)} como descanso'),onChanged:(v)=>update(()=>rest=v??false)),
        Text('Progreso semanal: ${summary.completed}/${summary.target} → ${summary.completed+1}/${summary.target}'),
        const Text('Se vinculará el registro existente. No cambiarán los ejercicios ni la fecha real.'),
      ]),()=>true,label:'Confirmar');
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
    final row=matches.length==1?matches.single:await _select('¿A qué sesión corresponde?',matches,
      (slot)=>'${session.routineNameSnapshot} · posición ${ProgramAdaptationPolicy.current(program).indexOf(slot)+1}${dates[slot.id]==null?'':' · ${AppDateText.medium(dates[slot.id]!)}'}');
    if(row!=null&&mounted)await _link(program,row,session,now,dates[row.id]);
  }

  Future<void> _unlink(TrainingProgram program, PlanOccurrence row) async {
    if(_busy)return;
    final day=row.retrospectiveRestDay;
    bool restoreRest=false;
    final accepted=await _form<bool>('Desvincular entrenamiento',(ctx,change)=>Column(
      mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('La sesión volverá a quedar pendiente. No se borrará el entrenamiento ni se cambiará su fecha real.'),
        if(day!=null&&!day.isBefore(ProgramAdaptationPolicy.day(ref.read(trainingDayClockProvider))))
          CheckboxListTile(contentPadding:EdgeInsets.zero,value:restoreRest,
            title:Text('Quitar el descanso creado el ${AppDateText.medium(day)}'),
            onChanged:(v)=>change(()=>restoreRest=v??false)),
      ]),()=>true,label:'Confirmar');
    if(accepted!=true||!mounted||_busy)return;
    setState((){_busy=true;_error=null;});
    try{await ref.read(trainingProgramListProvider.notifier).unlinkRecordedWorkout(program.id,row.id,program.adaptation!.week,restoreGeneratedRest:restoreRest);}
    catch(_){if(mounted)setState(()=>_error='No se pudo corregir la vinculación.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }

  Future<void> _changeHistory(TrainingProgram p,DateTime now) async {
    final changes=p.adaptation!.changes.reversed.toList();
    final selected=await BottomActionSheet.show<PlanChange>(context:context,title:'Cambios de planificación',
      contentBuilder:(ctx)=>Column(mainAxisSize:MainAxisSize.min,children:[
        if(changes.isEmpty)const Text('Todavía no hay cambios registrados.'),
        for(final change in changes) ListTile(contentPadding:EdgeInsets.zero,
          title:Text(change.label),
          subtitle:Text('${AppDateText.medium(change.at)} · ${change.reverted?'Deshecho':ProgramAdaptationPolicy.canUndoChange(p,now,change)?'Se puede deshacer':'Conservado'}'),
          trailing:ProgramAdaptationPolicy.canUndoChange(p,now,change)?const Icon(Icons.undo):null,
          onTap:ProgramAdaptationPolicy.canUndoChange(p,now,change)?()=>Navigator.pop(ctx,change):null),
      ]));
    if(selected==null||!mounted)return;
    await _apply('Deshacer cambio','Solo se restaurará el ajuste si la planificación sigue siendo compatible. No se eliminarán registros.',
      (p,r,n)=>ProgramAdaptationPolicy.undoChange(p,r,n,selected.at,selected.label),record:false);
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
    final finalized = active.durationWeeks > 0 && active.weekAt(now) > active.durationWeeks;
    final forecast = ProgramWeekForecast.calculate(
      program: prepared, routines: routines, now: now,
      assumeRemainingAvailable: !_forecastNoMore,
    );
    final forecastIds = forecast.nextWeekRoutineIds;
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
    final canEditRotation = !active.repeatsWeekly && active.scheduleMode != ProgramScheduleMode.fixed;
    final canRepair = canEditRotation && pending.isNotEmpty;
    final canInitial=ProgramAdaptationPolicy.canConfigureInitialCredits(prepared,now);
    final canReview = rows.any((o) => o.status == PlanOccurrenceStatus.pending &&
        state.bindings.containsValue(o.id));
    final allPrograms=ref.watch(trainingProgramListProvider);
    final activeWorkout=ref.watch(activeWorkoutProvider);
    final activeWorkoutId=activeWorkout.session?.id;
    final today=ProgramAdaptationPolicy.day(now);
    final projected=plan.nextSuggestion;
    final upcoming=pending.where((row)=>row.id==projected?.occurrenceId).firstOrNull;
    final original=projected?.date;
    final canAdapt=!finalized&&!activeWorkout.isActive;
    final canAdvance=canAdapt&&!plan.isPaused&&!plan.goalReached&&upcoming!=null&&original!=null&&original.isAfter(today)&&
      !state.unavailableDays.contains(today)&&!state.occurrences.any((o)=>o.status==PlanOccurrenceStatus.pending&&state.bindings.containsValue(o.id))&&
      TodaysWorkoutStatus.latestCompletedToday(history,now)==null&&
      (TrainingProgram.localWeekStart(original)==state.week||(!active.repeatsWeekly&&active.scheduleMode!=ProgramScheduleMode.fixed&&TrainingProgram.localWeekStart(original)==nextMonday));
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
                    if(!canAdapt) ...[
                      Text(finalized?'El programa finalizó.':'Finaliza o descarta la sesión en curso antes de cambiar la planificación.',
                        style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
                      SizedBox(height:ui.itemGap),
                    ],
                    const ActionSectionHeading('Disponibilidad'),
                    ActionNavigationGroup(children: [
                      if(canAdvance)
                        ActionNavigationTile(icon:Icons.event_available_outlined,title:'Adelantar sesión',
                          subtitle:'Mover una sesión pendiente y conservar el descanso',onTap: _busy ? null : () => _advance(prepared, upcoming, original, now, byId)),
                      if (canAdapt && TodaysWorkoutStatus.latestCompletedToday(history, now) == null &&
                          !plan.goalReached && !plan.isPaused &&
                          plan.nextSuggestion != null && (plan.nextSuggestion!.date == null ||
                            plan.nextSuggestion!.date == ProgramAdaptationPolicy.day(now)))
                      ActionNavigationTile(icon: Icons.event_busy_outlined, title: 'No puedo entrenar hoy',
                        subtitle: 'Conservar las sesiones; no es una omisión',
                        onTap:_busy?null:()=>_absenceToday(prepared,now)),
                      ActionNavigationTile(icon: Icons.calendar_month_outlined, title: 'Tengo menos días disponibles',
                        subtitle: 'Solo esta semana',onTap:_busy||!canAdapt?null:()=>_editAvailability(prepared,now)),
                    ]),
                    if (pending.length > 1) ...[
                      const SizedBox(height: AppSpacing.md),
                      const ActionSectionHeading('Orden de entrenamiento'),
                      ActionNavigationGroup(children: [
                      if(pending.length>1)
                        ActionNavigationTile(icon: Icons.swap_horiz_rounded, title: 'Intercambiar sesiones',
                          subtitle: 'Intercambiar dos sesiones sin cambiar el programa',
                          onTap:_busy||!canAdapt?null:()=>_exchange(pending,byId)),

                      ]),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    const ActionSectionHeading('Pausas y recuperación'),
                    ActionNavigationGroup(children: [
                      ActionNavigationTile(
                        icon: plan.isPaused ? Icons.play_circle_outline : Icons.pause_circle_outline,
                        title: plan.isPaused ? 'Reanudar programa' : 'Pausar programa',
                        subtitle: plan.isPaused ? 'Continuar con las sesiones pendientes' : 'Suspender temporalmente',
                        onTap:_busy||!canAdapt?null:() => plan.isPaused?
                          _apply('Reanudar programa','Se conservará tu progreso.',
                    (p,r,n)=>ProgramAdaptationPolicy.resume(p,n)):_pause(null)),
                      if(active.routineIds.any((id)=>!pausedIds.contains(id)))
                      ActionNavigationTile(icon: Icons.healing_outlined, title: 'Lesión o molestia física',
                        subtitle: 'Pausar temporalmente rutinas afectadas',
                        onTap:_busy||!canAdapt?null:()=>_pauseRoutines(routines.where((r)=>active.routineIds.contains(r.id)&&!pausedIds.contains(r.id)).toList())),
                      if(pausedIds.isNotEmpty)
                        ActionNavigationTile(icon: Icons.play_circle_outline, title: 'Reanudar rutinas pausadas',
                          subtitle:pausedIds.map((id)=>byId[id]?.name??id).join(' · '),
                          onTap:_busy||!canAdapt?null:()=>_resumeRoutines(pausedIds,byId)),
                      if(past.isNotEmpty && pending.isNotEmpty)
                        ActionNavigationTile(icon: Icons.history_rounded, title: 'Recuperar sesión de otra semana',
                          subtitle: 'Elegir una sesión anterior pendiente de recuperar',
                          onTap:_busy||!canAdapt?null:()async{
                    final old=await _choose('Sesión anterior',past,byId);
                    if(old==null||!mounted)return;
                    final replace=await _choose('Sustituir sesión pendiente',pending,byId);
                    if(replace==null||!mounted)return;
                    await _apply('Recuperar sesión anterior','La pendiente elegida quedará omitida, no completada.',
                      (p,r,n)=>ProgramAdaptationPolicy.recoverPrevious(p,r,old.id,replace.id,n));
                          }),
                    ]),
                    if(canEditRotation||canReview||canInitial)...[
                      SizedBox(height:ui.sectionGap),
                      ActionNavigationGroup(children:[
                        ExpansionTile(shape:const Border(),collapsedShape:const Border(),title:const Text('Opciones avanzadas'),
                          subtitle:const Text('Reparación y revisión'),leading:Icon(Icons.build_outlined,color:colors.primary),
                          children:[
                            if(canRepair)ActionNavigationTile(icon:Icons.reorder_rounded,title:'Reparar orden de rotación',
                              subtitle:'Cambiar próxima sesión sin cambiar el ciclo',onTap:_busy||!canAdapt?null:()=>_repairRotation(prepared,routines,byId,now)),
                            if(canEditRotation)ActionNavigationTile(icon:Icons.swap_vert,title:'Corregir ciclo de rotación',
                              subtitle:'Reordenar todas las rutinas del ciclo',onTap:_busy||!canAdapt?null:()=>_editRotationOrder(prepared,byId)),
                            if(canInitial)ActionNavigationTile(icon:Icons.history,title:'Incorporar actividad anterior',
                              subtitle:'Registros anteriores a la activación de esta semana',
                              onTap:_busy||!canAdapt?null:()async{
                                final credits=await ProgramStartCreditsSheet.show(context,ref,prepared.routineIds,
                                  {for(final r in routines)r.id:r.name},activationDate:prepared.startedAt);
                                if(credits==null||credits.isEmpty||!mounted)return;
                                await _apply('Incorporar actividad anterior',
                                  'Solo se atribuyen las fechas y rutinas confirmadas. Las declaraciones no generan estadísticas.',
                                  (p,r,n)=>ProgramAdaptationPolicy.configureInitialCredits(p,r,n,credits,
                                    ref.read(workoutHistoryProvider),ref.read(trainingProgramListProvider)));
                              }),
                            if(canReview)ActionNavigationTile(icon:Icons.fact_check_outlined,title:'Revisar sesión en curso',
                              subtitle:'Liberar reservas sin entrenamiento guardado',onTap:_busy?null:()async{
                                if(!await _confirm('Revisar reservas','Se conservará cualquier entrenamiento activo o guardado.')||!mounted||_busy)return;
                                setState((){_busy=true;_error=null;});
                                try{
                                  await ref.read(trainingProgramListProvider.notifier).recoverAbandonedReservations();
                                  if(mounted)setState(()=>_showActions=false);
                                }catch(_){if(mounted)setState(()=>_error='No se pudo revisar las reservas.');}
                                finally{if(mounted)setState(()=>_busy=false);}
                              }),
                          ]),
                      ]),
                    ],
                    SizedBox(height:ui.sectionGap),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.shield_outlined, color: colors.primary, size: 20),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(child: Text('Tu historial de entrenamiento se conserva.',
                        style: AppTypography.bodySmall.copyWith(color: colors.textSecondary))),
                    ]),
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
        actions:[if(flexible) IconButton(key:const ValueKey('adaptive_open_actions'),tooltip:'Adaptar planificación',
          onPressed:_busy?null:()=>setState((){_showActions=true;_error=null;}),icon:const Icon(Icons.tune_rounded))]),
      body:SafeArea(top:false,bottom:false,child:SingleChildScrollView(
        key: const ValueKey('adaptive_calendar_scroll'),
        padding: SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PremiumCard(
            key: const ValueKey('adaptive_program_summary'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(active.durationWeeks > 0
                ? 'Semana ${active.weekAt(now).clamp(1, active.durationWeeks)} de ${active.durationWeeks}'
                : 'Semana ${active.weekAt(now)}',
                style: AppTypography.headlineMedium),
              const SizedBox(height: AppSpacing.xxs),
              Text('${active.name} · $mode$policy', style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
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
              if(state.initialWeekTarget!=null&&state.week==TrainingProgram.localWeekStart(active.startedAt))
                const Text('Primera semana · objetivo ajustado a las oportunidades disponibles.'),
              if(!active.repeatsWeekly && active.scheduleMode != ProgramScheduleMode.fixed)
                Text('La rotación continúa sin acumular sesiones adicionales.',
                  style: AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
              Text('${AppDateText.short(state.week)} – ${AppDateText.short(TrainingProgram.shiftCalendarDays(state.week,6))}',
                style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
            ]),
          ),
          if(!flexible)...[
            SizedBox(height: ui.sectionGap),
            Row(children:[Expanded(child:Text('Esta semana', style: AppTypography.headlineMedium)),
              Tooltip(message:'Adaptar planificación',child:TextButton.icon(key:const ValueKey('adaptive_open_actions'),onPressed:_busy?null:()=>setState((){_showActions=true;_error=null;}),
                icon:const Icon(Icons.tune_rounded),label:const Text('Adaptar')))]),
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
          if (finalized) const Padding(padding: EdgeInsets.only(top: AppSpacing.xs), child: Text('Programa finalizado')),
          if (plan.isPaused) const Padding(padding:EdgeInsets.only(top:8),child:Text('Programa en pausa')),
          if (plan.goalReached) const Padding(padding:EdgeInsets.only(top:8),child:Text('Objetivo semanal cumplido')),
          if (plan.closedBelowGoal) Padding(padding:const EdgeInsets.only(top:8),child:Text('Planificación cerrada · ${plan.completed} de ${plan.target} sesiones realizadas')),
          if(state.changes.isNotEmpty) Align(alignment:Alignment.centerRight,
            child:TextButton.icon(onPressed:_busy||!canAdapt?null:()=>_changeHistory(prepared,now),
              icon:const Icon(Icons.history),label:const Text('Cambios de planificación'))),
          if ([...state.unavailableDays,...state.exceptionalAvailableDays].any((d)=>!d.isBefore(ProgramAdaptationPolicy.day(now))))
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
                TextButton(onPressed:_busy||!canAdapt?null:()=>_chooseRecordedSlot(prepared,session,matches,projectedDates,now),child:const Text('Vincular al programa')),
                TextButton(onPressed:_busy?null:()=>_dismissRecorded(prepared,session),child:const Text('Mantener independiente')),
              ]),
            ],
          ])),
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
                row.status == PlanOccurrenceStatus.pending && row.date != null && row.date!.isBefore(ProgramAdaptationPolicy.day(now));
              final declared=prepared.completions.any((c)=>c.workoutSessionId==row.workoutId&&c.declared);
              final label = done?(declared?'Declarada · Sin datos de series':row.retrospective?'Completada · Vinculada':'Completada'):omitted?'Omitida':paused?'Pausada':reserved?(live?'En curso':'Pendiente de revisar'):
                missed?'Pendiente de recuperar':row.notBefore!=null&&row.notBefore!.isAfter(ProgramAdaptationPolicy.day(now))?'Pospuesta':
                next?'Siguiente sesión':!flexible&&date==null?'Sin fecha disponible':date!=null?'Prevista':'Pendiente';
              return ListTile(key:ValueKey('adaptive_slot_${row.id}'),
                contentPadding: EdgeInsets.symmetric(horizontal: ui.cardPadding, vertical: AppSpacing.xxs),
                titleTextStyle: AppTypography.headlineSmall.copyWith(color: colors.textPrimary),
                subtitleTextStyle: AppTypography.bodySmall.copyWith(color: colors.textSecondary),
                leading:done?Icon(Icons.check_circle_outline,color:colors.primary):
                  paused?Icon(Icons.pause_circle_outline,color:colors.textSecondary):
                  omitted?const Icon(Icons.skip_next):next?Icon(Icons.radio_button_checked,color:colors.primary):
                  Text('${index+1}',style:AppTypography.labelMedium),
                title:Text(recorded?.routineNameSnapshot??byId[row.routineId]?.name??'Rutina no disponible'),
                onTap:done&&recorded!=null&&!_busy?()=>RecentWorkoutDetails.show(context,recorded,ref.read(settingsProvider).weightUnit):null,
                subtitle:Text([if (done && recorded!=null) DateFormat('EEE d/M','es').format(recorded.finishedAt),
                  if (done && recorded!=null && row.retrospective && date!=null && !DateUtils.isSameDay(date,recorded.finishedAt)) 'Acreditada: ${DateFormat('d/M').format(date)}',
                  if ((!done || recorded==null) && !flexible && date!=null) DateFormat('EEE d/M','es').format(date),
                  if (!done && row.notBefore!=null && (flexible||date==null))
                    row.notBefore!.isAfter(today)?'Disponible desde ${DateFormat('d/M').format(row.notBefore!)}':
                      row.notBefore==today?'Disponible desde hoy (sin asignar)':'Aplazamiento vencido',
                  if(missed&&row.date!=null) 'Fecha anterior: ${DateFormat('d/M').format(row.date!)}',
                  label].join(' · ')),
                trailing:done?(row.retrospective?IconButton(tooltip:'Corregir vinculación',onPressed:_busy||!canAdapt?null:()=>_unlink(prepared,row),icon:const Icon(Icons.link_off)):recorded!=null?const Icon(Icons.chevron_right):null):reserved?null:IconButton(tooltip:'Adaptar sesión ${index+1}',
                  onPressed:_busy||!canAdapt?null:()=>_slotActions(prepared,row,pending,byId,now),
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
            shape:const Border(),collapsedShape:const Border(),
            title:const Text('Próxima semana'),subtitle:const Text('Estimación de orden, no reserva de fechas'),
            children:[
              SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Si no entreno más esta semana'),
                subtitle:const Text('Desactiva para estimar las sesiones disponibles'),value:_forecastNoMore,
                onChanged:(v)=>setState(()=>_forecastNoMore=v)),
              if (forecastIds.isEmpty) const ListTile(title:Text('Sin sesiones previstas')),
              for (final (i,id) in forecastIds.indexed)
              ListTile(dense:true,contentPadding:EdgeInsets.zero,leading:Text('${i+1}'),
                title:Text(byId[id]?.name??'Rutina no disponible'))]),
          ]),
          SizedBox(height:ui.itemGap),
          ActionNavigationGroup(children:[
            ExpansionTile(key:const ValueKey('adaptive_routine_distribution'),shape:const Border(),collapsedShape:const Border(),title:const Text('Distribución prevista por rutina'),
              subtitle:Text(_forecastNoMore ? 'Solo próxima semana' : 'Resto de esta semana y próxima'),
              children:[
                if (forecast.routineCounts.isEmpty) const ListTile(title:Text('Sin sesiones previstas')),
                for(final entry in forecast.routineCounts.entries)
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

/// Shared setup for new program activation and an untouched onboarding plan.
class ProgramStartCreditsSheet {
  static Future<List<ProgramStartCredit>?> show(BuildContext context,WidgetRef ref,
      List<String> ids,Map<String,String> names,{DateTime? activationDate}) async {
    final now=activationDate??DateTime.now();
    final today=ProgramAdaptationPolicy.day(now);
    final monday=TrainingProgram.localWeekStart(today);
    if(today==monday)return const [];
    final history=ref.read(workoutHistoryProvider);
    final claimed={for(final p in ref.read(trainingProgramListProvider))
      for(final c in p.completions)c.workoutSessionId};
    final chosen=<DateTime,ProgramStartCredit>{};
    return BottomActionSheet.open<List<ProgramStartCredit>>(context:context,builder:(ctx)=>
      StatefulBuilder(builder:(ctx,change)=>AppSheetFrame(
        title:'Comenzar esta semana',onClose:()=>Navigator.pop(ctx),
        content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          const Text('Puedes comenzar desde hoy o incorporar sesiones realizadas antes de activar el programa. Las declaraciones no generan series ni estadísticas. Selecciona solo registros reales.'),
          for(var date=monday;date.isBefore(today);date=TrainingProgram.shiftCalendarDays(date,1))
            Builder(builder:(context){
              final day=date;
              final options=<ProgramStartCredit>[];
              for(final id in ids){
                final matches=history.where((s)=>s.routineId==id&&
                  ProgramAdaptationPolicy.day(s.finishedAt)==day&&!s.finishedAt.isAfter(now)&&
                  TodaysWorkoutStatus.isComplete(s)).toList();
                if(matches.isEmpty)options.add((date:day,routineId:id,workoutId:null));
                else for(final session in matches.where((s)=>!claimed.contains(s.id))){
                  options.add((date:day,routineId:id,workoutId:session.id));
                }
              }
              return Padding(padding:const EdgeInsets.only(top:12),
                child:InputDecorator(decoration:InputDecoration(labelText:AppDateText.medium(day)),
                  child:DropdownButtonHideUnderline(child:AppSelectMenu<ProgramStartCredit>(
                    isExpanded:true,value:chosen[day],hint:const Text('Sin incorporar'),
                    items:[const DropdownMenuItem<ProgramStartCredit>(value:null,child:Text('Sin incorporar')),
                      for(final item in options)DropdownMenuItem(value:item,
                        child:Text('${names[item.routineId]??item.routineId} · ${item.workoutId==null?'Declarar':'Registro existente'}',
                          overflow:TextOverflow.ellipsis))],
                    onChanged:(value)=>change((){
                      if(value==null)chosen.remove(day);else chosen[day]=value;
                    }),
                  ))));
            }),
        ]),
        footer:AdaptiveActionRow(children:[
          OutlinedButton(onPressed:()=>Navigator.pop(ctx,const <ProgramStartCredit>[]),child:const Text('Desde hoy')),
          FilledButton(onPressed:chosen.isEmpty?null:()=>Navigator.pop(ctx,chosen.values.toList()),child:const Text('Incorporar')),
        ]),
      )));
  }

}

