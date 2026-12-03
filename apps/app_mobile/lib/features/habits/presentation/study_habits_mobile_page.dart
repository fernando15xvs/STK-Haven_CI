import 'package:core/features/profile/application/gamification_provider.dart';
import 'package:core/features/faith/application/bible_init_provider.dart';
import 'package:gym_tracker/features/faith/presentation/pages/faith_path_page.dart';
import 'package:gym_tracker/core/theme/components/numeric_duration_dialog.dart';
import 'package:core/core/services/core_preferences.dart';
import 'package:gym_tracker/core/theme/components/section_heading.dart';
import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/app_date_picker.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/layout/keyboard_field_navigation.dart';
import 'package:core/core/utils/numeric_input.dart';
import 'package:gym_tracker/core/theme/components/app_search_field.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/app_menu_label.dart';
import 'package:gym_tracker/core/theme/components/app_section_selector.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:core/domain/models/habit_task.dart';
import 'package:core/features/habits/application/habit_integrity_policy.dart';
import 'package:core/features/habits/application/habit_schedule_service.dart';
import 'package:core/features/habits/application/habit_study_timer_provider.dart';
import 'package:core/features/habits/application/focus_timer_notification_service.dart';
import 'package:core/features/habits/application/habit_task_templates.dart';
import 'package:core/features/habits/application/habit_tasks_provider.dart';
import 'package:core/features/coach/application/coach_task_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/features/faith/presentation/pages/bible_reader_page.dart';
import 'package:gym_tracker/features/coach/presentation/pages/coach_hub_page.dart';
import '../data/personal_reading_library.dart';
import '../data/private_journal_repository.dart';
import 'pages/habit_study_timer_page.dart';
import 'personal_pdf_reader_page.dart';
import 'recovery_pause_page.dart';
import 'wind_down_page.dart';
import 'private_journal_page.dart';

class StudyHabitsMobilePage extends ConsumerStatefulWidget {
  const StudyHabitsMobilePage({super.key});
  @override
  ConsumerState<StudyHabitsMobilePage> createState()=>_StudyHabitsMobilePageState();
}
class _StudyHabitsMobilePageState extends ConsumerState<StudyHabitsMobilePage> with WidgetsBindingObserver {
  final _library=PersonalReadingLibraryRepository();
  List<PersonalReadingDocument> _documents=[];
  final _search=TextEditingController();
  final _covers=<String,Future<Uint8List?>>{};
  Timer? _clock;
  bool _foreground = true;
  DateTime _day = HabitIntegrityPolicy.day(DateTime.now());
  int _tab=0;
  int _filter=0;
  bool _gridBooks=false;
  String _collection='';
  int _focus=25;
  int _focusBreak=5,_focusCycles=1;
  bool _notifyFocus=false;
  bool _loading=true;
  bool _importing=false;
  String? _libraryError;
  final _busy=<String>{};

  @override
  void initState(){
    super.initState();WidgetsBinding.instance.addObserver(this);
    _clock=Timer.periodic(const Duration(seconds:30),(_){
      if(!mounted || !_foreground || ModalRoute.of(context)?.isCurrent == false)return;
      final today=HabitIntegrityPolicy.day(DateTime.now());
      if(today!=_day)setState(()=>_day=today);
    });
    unawaited(_reload());unawaited(_loadFocus());
    WidgetsBinding.instance.addPostFrameCallback((_)async{
      if(!mounted)return;
      try{await PrivateJournalRepository().migrateLegacy(ref.read(habitTaskRepositoryProvider));if(mounted)ref.read(habitTasksProvider.notifier).refresh();}
      catch(_){_message('No se pudieron mover las notas anteriores al diario privado. Siguen en tu dispositivo.');}
      if(mounted)await ref.read(habitTasksProvider.notifier).reconcileAllReminders();
    });
  }
  @override
  void dispose(){
    WidgetsBinding.instance.removeObserver(this);_clock?.cancel();_search.dispose();super.dispose();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    _foreground=state==AppLifecycleState.resumed;
    if(_foreground&&mounted){setState(()=>_day=HabitIntegrityPolicy.day(DateTime.now()));unawaited(_reload());unawaited(ref.read(habitTasksProvider.notifier).reconcileAllReminders());}
  }
  void _message(String message){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));}
  Future<void> _loadFocus()async{
    try{final prefs=await CorePreferences.getInstance();
      if(mounted)setState((){_focus=(prefs.getInt('stk_focus_minutes')??25).clamp(0,180).toInt();_notifyFocus=prefs.getBool('stk_focus_notify')??false;_focusBreak=(prefs.getInt('stk_focus_break')??5).clamp(1,60).toInt();_focusCycles=(prefs.getInt('stk_focus_cycles')??1).clamp(1,12).toInt();});
    }catch(_){}
  }
  Future<void> _saveFocus()async{
    try{final prefs=await CorePreferences.getInstance();await prefs.setInt('stk_focus_minutes',_focus);await prefs.setBool('stk_focus_notify',_notifyFocus);await prefs.setInt('stk_focus_break',_focusBreak);await prefs.setInt('stk_focus_cycles',_focusCycles);}
    catch(_){_message('No se guardaron tus preferencias de enfoque.');}
  }
  Future<void> _reload()async{
    try{
      final docs=await _library.load();
      if(mounted)setState((){_documents=docs;_loading=false;_libraryError=null;});
      if(mounted){try{await ref.read(gamificationProvider.notifier).reconcileGrowth(books:docs);}catch(_){}}
    }catch(_){if(mounted)setState((){_loading=false;_libraryError='No se pudo cargar la biblioteca. Tus archivos no se han eliminado.';});}
  }
  Future<void> _route(Widget page)async{
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>page));
    if(mounted){await _reload();if(mounted)setState(()=>_day=HabitIntegrityPolicy.day(DateTime.now()));}
  }
  Future<void> _import()async{
    if(_importing)return;
    setState(()=>_importing=true);
    try{final doc=await _library.importPdf();if(doc!=null&&mounted)await _openBook(doc);}
    catch(_){_message('No se pudo importar este PDF. Comprueba el archivo y el espacio disponible.');}
    finally{if(mounted){setState(()=>_importing=false);await _reload();}}
  }
  Future<void> _openBook(PersonalReadingDocument doc)=>_route(PersonalPdfReaderPage(document:doc,repository:_library));
  Future<void> _editBook([PersonalReadingDocument? doc])async{
    final title=TextEditingController(text:doc?.title??'');
    final author=TextEditingController(text:doc?.author??'');
    final pages=TextEditingController(text:doc==null?'':'${doc.totalPages}');
    final goal=TextEditingController(text:'${doc?.goalKind==ReadingGoalKind.deadline?doc!.goalDays:doc?.goalAmount??20}');
    final collection=TextEditingController(text:doc?.collection??'');
    var goalKind=doc?.goalKind??ReadingGoalKind.none;
    String? linked=doc?.linkedHabitId;
    final readingHabits=ref.read(visibleHabitTasksProvider).where((t)=>!t.faithSpecific&&t.source!=HabitTaskSource.coach&&(t.type==HabitTaskType.readingTimer||t.type==HabitTaskType.studySession)&&t.targetMinutes>0).toList();
    String? error;
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(
      title:Text(doc==null?'Añadir libro físico':'Editar libro'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:title,textInputAction:TextInputAction.next,decoration:const InputDecoration(labelText:'Título')),
        TextField(controller:author,textInputAction:TextInputAction.next,decoration:const InputDecoration(labelText:'Autor (opcional)')),
        if(doc==null)TextField(controller:pages,keyboardType:TextInputType.number,inputFormatters:const [NumericDraftFormatter(integer:true)],decoration:const InputDecoration(labelText:'Páginas totales')),
        SizedBox(height:AppUiTokens.of(ctx).itemGap),
        TextField(controller:collection,decoration:const InputDecoration(labelText:'Colección (opcional)')),
        SizedBox(height:AppUiTokens.of(ctx).itemGap),
        AppFilterField<ReadingGoalKind>(label:'Objetivo',value:goalKind,options:const [DropdownMenuItem(value:ReadingGoalKind.none,child:Text('Sin objetivo')),DropdownMenuItem(value:ReadingGoalKind.minutes,child:Text('Minutos al día')),DropdownMenuItem(value:ReadingGoalKind.pages,child:Text('Páginas al día')),DropdownMenuItem(value:ReadingGoalKind.deadline,child:Text('Plazo para terminar'))],onChanged:(v)=>change(()=>goalKind=v??goalKind)),
        if(goalKind!=ReadingGoalKind.none)TextField(controller:goal,keyboardType:TextInputType.number,inputFormatters:const [NumericDraftFormatter(integer:true)],decoration:InputDecoration(labelText:goalKind==ReadingGoalKind.deadline?'Días para terminar':goalKind==ReadingGoalKind.minutes?'Minutos al día':'Páginas al día')),
        SizedBox(height:AppUiTokens.of(ctx).itemGap),
        AppFilterField<String>(label:'Hábito de lectura vinculado',value:readingHabits.any((t)=>t.id==linked)?linked:'',options:[const DropdownMenuItem(value:'',child:Text('Sin vínculo')),for(final t in readingHabits)DropdownMenuItem(value:t.id,child:Text(t.title))],onChanged:(v)=>change(()=>linked=v==''?null:v)),
        if(error!=null)Text(error!,style:TextStyle(color:Theme.of(ctx).colorScheme.error)),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:(){final count=NumericInput.parseInteger(pages.text),days=NumericInput.parseInteger(goal.text);if(title.text.trim().isEmpty||(goalKind!=ReadingGoalKind.none&&(days==null||days<1||days>(goalKind==ReadingGoalKind.deadline?365:1440)))||(doc==null&&(count==null||count<1))){change(()=>error='Revisa el título, las páginas y el plazo (1–365 días).');return;}Navigator.pop(ctx,true);},child:const Text('Guardar'))])));
    final name=title.text.trim(),writer=author.text.trim(),count=NumericInput.parseInteger(pages.text)??0,days=NumericInput.parseInteger(goal.text)??0;
    final group=collection.text.trim();
    title.dispose();author.dispose();pages.dispose();goal.dispose();collection.dispose();
    if(ok!=true||!mounted)return;
    try{
      final book=doc??await _library.addPhysical(name,count,author:writer);
      await _library.update(book.id,(d)=>d.editMetadata(title:name,author:writer,goalDays:goalKind==ReadingGoalKind.deadline?days:d.goalDays,now:DateTime.now()).copyWith(collection:group,goalKind:goalKind,goalAmount:goalKind==ReadingGoalKind.minutes||goalKind==ReadingGoalKind.pages?days:d.goalAmount,linkedHabitId:linked,clearLinkedHabit:linked==null));
      await _reload();
    }catch(_){_message('No se pudo guardar el libro.');}
  }
  Future<void> _bookMenu(PersonalReadingDocument doc,String action)async{
    try{
      if(action=='edit'){await _editBook(doc);return;}
      if(action=='favorite')await _library.update(doc.id,(d)=>d.copyWith(favorite:!d.favorite));
      if(action=='archive')await _library.update(doc.id,(d)=>d.copyWith(archived:!d.archived));
      if(action=='finish')await _library.update(doc.id,(d)=>d.copyWith(finished:!d.finished));
      if(action=='delete'){
        final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
          title:const Text('Eliminar libro'),content:Text('Se quitará "${doc.title}" y sus notas y progreso locales. El archivo original importado no cambia.'),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Eliminar'))]));
        if(ok==true)await _library.remove(doc);
      }
      await _reload();
    }catch(_){_message('No se pudo actualizar el libro.');}
  }
  Future<void> _editHabit([HabitTask? task])async{
    final name=TextEditingController(text:task?.title??'');
    final category=TextEditingController(text:task?.category??'General');
    final minutes=TextEditingController(text:'${task?.targetMinutes??20}');
    var kind=task?.targetQuantity!=null?'quantity':task?.type==HabitTaskType.readingTimer||task?.type==HabitTaskType.studySession||((task?.targetMinutes??0)>0&&task?.type!=HabitTaskType.reflection)?'time':'check';
    final amount=TextEditingController(text:'${task?.targetQuantity??1}');
    final unit=TextEditingController(text:task?.quantityUnit??'');
    var onceDate=task?.scheduledAt?.toLocal()??DateTime.now();
    var mode=task?.weeklyGoal!=null?'flex':task?.recurrence==HabitRecurrenceType.weekly?'weekly':
      task?.recurrence==HabitRecurrenceType.once?'once':'daily';
    var target=task?.weeklyGoal??3;
    var group=task?.group??'';
    var pinned=task?.pinned??false;
    final weekdays=<int>{...?task?.weekdays};
    if(weekdays.isEmpty)weekdays.add(DateTime.now().weekday);
    String? error;
    final result=await Navigator.of(context).push<bool>(MaterialPageRoute(builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>Scaffold(
      appBar:AppBar(title:Text(task==null?'Nuevo hábito':'Editar hábito')),
      body:ListView(padding:SecondaryScreenInsets.scrollPadding(ctx,AppUiTokens.of(ctx).pageInsets()),children:[
        PremiumCard(child:Column(mainAxisSize:MainAxisSize.min,
        crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          TextField(controller:name,textInputAction:TextInputAction.next,decoration:const InputDecoration(labelText:'Nombre')),
          SizedBox(height:AppUiTokens.of(ctx).itemGap),
          TextField(controller:category,decoration:const InputDecoration(labelText:'Categoría')),
          SizedBox(height:AppUiTokens.of(ctx).itemGap),
          AppFilterField<String>(label:'Cómo medirlo',value:kind,options:const [DropdownMenuItem(value:'check',child:Text('Marcar como realizado')),
            DropdownMenuItem(value:'time',child:Text('Medir tiempo')),DropdownMenuItem(value:'quantity',child:Text('Registrar cantidad'))],onChanged:(v)=>change(()=>kind=v??kind)),
          if(kind=='time')TextField(controller:minutes,keyboardType:TextInputType.number,inputFormatters:const [NumericDraftFormatter(integer:true)],decoration:const InputDecoration(labelText:'Minutos objetivo')),
          if(kind=='quantity')...[
            TextField(controller:amount,keyboardType:const TextInputType.numberWithOptions(decimal:true),inputFormatters:const [NumericDraftFormatter()],decoration:const InputDecoration(labelText:'Cantidad objetivo')),
            TextField(controller:unit,decoration:const InputDecoration(labelText:'Unidad (p. ej. páginas, palabras)')),
          ],
          SizedBox(height:AppUiTokens.of(ctx).itemGap),
          AppFilterField<String>(label:'Frecuencia',value:mode,options:const [
            DropdownMenuItem(value:'daily',child:Text('Todos los días')),DropdownMenuItem(value:'weekly',child:Text('Días específicos')),
            DropdownMenuItem(value:'flex',child:Text('Objetivo semanal flexible')),DropdownMenuItem(value:'once',child:Text('Una sola vez')),
          ],onChanged:(v)=>change(()=>mode=v??mode)),
          if(mode=='once')TextButton.icon(icon:const Icon(Icons.calendar_today),label:Text('${onceDate.day}/${onceDate.month}/${onceDate.year}'),onPressed:()async{
            final now=DateTime.now();final selected=await AppDatePicker.show(context:ctx,initialDate:onceDate.isBefore(now)?now:onceDate,firstDate:DateTime(now.year,now.month,now.day),lastDate:DateTime(now.year+2));
            if(selected!=null)change(()=>onceDate=selected);
          }),
          if(mode=='weekly')Wrap(spacing:6,children:[for(final (i,label) in ['L','M','X','J','V','S','D'].indexed)
            FilterChip(label:Text(label),selected:weekdays.contains(i+1),onSelected:(v)=>change((){if(v){weekdays.add(i+1);}else{weekdays.remove(i+1);}}))]),
          if(mode=='flex')...[
            Text('$target días por semana'),Slider(value:target.toDouble(),min:1,max:7,divisions:6,onChanged:(v)=>change(()=>target=v.round())),
          ],
          SizedBox(height:AppUiTokens.of(ctx).itemGap),
          AppFilterField<String>(label:'Grupo',value:group,options:[for(final entry in <String>{'','Mañana','Tarde','Noche',group})DropdownMenuItem(value:entry,child:Text(entry.isEmpty?'Sin grupo':entry))],onChanged:(v)=>change(()=>group=v??'')),
          SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Destacar hábito'),value:pinned,onChanged:(v)=>change(()=>pinned=v)),
          if(error!=null)Text(error!,style:TextStyle(color:Theme.of(ctx).colorScheme.error)),
        ])),SizedBox(height:AppUiTokens.of(ctx).sectionGap),
          FilledButton(onPressed:(){final mins=NumericInput.parseInteger(minutes.text),quantity=NumericInput.parseDecimal(amount.text);if(name.text.trim().isEmpty||(kind=='time'&&(mins==null||mins<1||mins>1440))||(kind=='quantity'&&(quantity==null||quantity<=0||unit.text.trim().isEmpty))||(mode=='weekly'&&weekdays.isEmpty)){change(()=>error='Revisa los datos del hábito.');return;}Navigator.pop(ctx,true);},child:const Text('Guardar hábito'))])))));
    final title=name.text.trim(),cat=category.text.trim(),mins=NumericInput.parseInteger(minutes.text)??0;
    final quantity=NumericInput.parseDecimal(amount.text),quantityUnit=unit.text.trim();
    name.dispose();category.dispose();minutes.dispose();amount.dispose();unit.dispose();
    final timed=kind=='time';
    final type=timed?(task?.type==HabitTaskType.readingTimer?HabitTaskType.readingTimer:HabitTaskType.studySession):kind=='quantity'?HabitTaskType.custom:HabitTaskType.checklist;
    if(result!=true||!mounted)return;
    final recurrence=mode=='daily'?HabitRecurrenceType.daily:mode=='once'?HabitRecurrenceType.once:HabitRecurrenceType.weekly;
    final notifier=ref.read(habitTasksProvider.notifier);
    try{
      if(task==null){
        await notifier.createTask(title:title,category:cat,type:type,targetQuantity:kind=='quantity'?quantity:null,quantityUnit:quantityUnit,
          targetMinutes:timed?mins:0,group:group,pinned:pinned,recurrence:recurrence,scheduledAt:mode=='once'?onceDate:null,weekdays:mode=='weekly'?weekdays:{},weeklyGoal:mode=='flex'?target:null);
      }else{
        await notifier.updateTask(task.copyWith(title:title,category:cat.isEmpty?'General':cat,
          type:task.sourceReference.startsWith('template:')?task.type:type,
          targetQuantity:kind=='quantity'?quantity:null,clearTargetQuantity:kind!='quantity',quantityUnit:quantityUnit,
          targetMinutes:timed?mins:0,group:group,pinned:pinned,recurrence:recurrence,scheduledAt:mode=='once'?onceDate:null,clearScheduledAt:mode!='once'&&!task.reminderEnabled,weekdays:mode=='weekly'?weekdays:{},weeklyGoal:mode=='flex'?target:null,clearWeeklyGoal:mode!='flex'));
      }
    }catch(_){_message('No se pudo guardar el hábito.');}
  }
  Future<void> _reminder(HabitTask task)async{
    final notifier=ref.read(habitTasksProvider.notifier);
    if(task.reminderEnabled){
      final mode=await showDialog<String>(context:context,builder:(ctx)=>SimpleDialog(title:const Text('Recordatorio'),children:[
        SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'edit'),child:const Text('Cambiar hora')),
        SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'off'),child:const Text('Desactivar')),
      ]));
      if(mode==null||!mounted)return;
      if(mode=='off'){await notifier.setReminder(taskId:task.id,enabled:false);return;}
    }
    final time=await AppTimePicker.show(context:context,initialTime:TimeOfDay(hour:task.reminderMinuteOfDay~/60,minute:task.reminderMinuteOfDay%60));
    if(time==null||!mounted)return;
    final now=DateTime.now();
    final start=task.scheduledAt?.toLocal()??now;
    final ok=await notifier.setReminder(taskId:task.id,enabled:true,scheduledAt:DateTime(start.year,start.month,start.day,time.hour,time.minute));
    _message(ok?'Recordatorio guardado.':'No se pudo activar. Revisa los permisos y la fecha.');
  }
  Future<void> _taskMenu(HabitTask task,String action)async{
    final notifier=ref.read(habitTasksProvider.notifier);
    try{
      if(action=='edit'){await _editHabit(task);}
      if(action=='pin')await notifier.updateTask(task.copyWith(pinned:!task.pinned));
      if(action=='reminder'){await _reminder(task);}
      if(action=='skip'){await notifier.completeTask(taskId:task.id,status:HabitTaskCompletionStatus.skipped);}
      if(action=='resume'){await notifier.updateTask(HabitIntegrityPolicy.resume(task,DateTime.now()));}
      if(action=='pause'){
        final now=DateTime.now();
        final until=await AppDatePicker.show(context:context,initialDate:DateTime(now.year,now.month,now.day+1),
          firstDate:DateTime(now.year,now.month,now.day+1),lastDate:DateTime(now.year+1,now.month,now.day),
          helpText:'Fecha para reanudar');
        if(until!=null&&mounted)await notifier.updateTask(HabitIntegrityPolicy.pause(task,now,until));
      }
      if(action=='archive'){
        final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Archivar hábito'),
          content:const Text('Se conserva el historial y se desactivan los recordatorios.'),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Archivar'))]));
        if(ok==true)await notifier.archiveTask(task.id);
      }
    }catch(_){_message('No se pudo actualizar el hábito.');}
  }
  Future<void> _run(HabitTask task)async{
    if(!_busy.add(task.id))return;
    try{
      if(task.source==HabitTaskSource.coach){await _route(const CoachHubPage());return;}
      if(task.faithSpecific){
        if(!ref.read(faithModuleEnabledProvider))return;
        if(task.targetMinutes>0){await _route(HabitStudyTimerPage(task:task));return;}
        await _route(const BibleReaderPage());
        if(!mounted)return;
        final done=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('¿Completaste este hábito?'),
          content:const Text('Se registrará sin inventar minutos de lectura.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Todavía no')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Registrar'))]));
        if(done==true&&mounted)await ref.read(habitTasksProvider.notifier).completeTask(taskId:task.id);
        return;
      }
      if(task.sourceReference=='template:wind_down'||task.title==HabitTaskTemplates.windDown10Minutes.title){await _route(const WindDownPage());return;}
      if(task.sourceReference=='template:personal_pause'||task.title==HabitTaskTemplates.recoveryPause.title){await _route(const RecoveryPausePage());return;}
      if(task.targetQuantity!=null){
        final controller=TextEditingController();
        String? error;
        final value=await showDialog<double>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:Text('Registrar ${task.quantityUnit}'),
          content:TextField(controller:controller,keyboardType:const TextInputType.numberWithOptions(decimal:true),inputFormatters:const [NumericDraftFormatter()],decoration:InputDecoration(labelText:'Cantidad realizada',errorText:error)),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),FilledButton(onPressed:(){final value=NumericInput.parseDecimal(controller.text);if(value==null||value<=0){change(()=>error='Introduce una cantidad mayor que cero.');return;}Navigator.pop(ctx,value);},child:const Text('Registrar'))])));
        controller.dispose();if(value!=null&&value.isFinite&&value>0&&mounted)await ref.read(habitTasksProvider.notifier).completeTask(taskId:task.id,quantity:value);
        return;
      }
      if(task.type==HabitTaskType.readingTimer||task.type==HabitTaskType.studySession||task.targetMinutes>0){
        await _route(HabitStudyTimerPage(task:task));return;
      }
      await ref.read(habitTasksProvider.notifier).completeTask(taskId:task.id);
    }catch(_){_message('No se pudo registrar el hábito.');}
    finally{_busy.remove(task.id);}
  }
  Future<void> _history(List<HabitTask> tasks,List<HabitTaskCompletion> rows)async{
    final byId={for(final t in tasks)t.id:t};
    await BottomActionSheet.open<void>(context: context, showClose: true, builder:(ctx)=>
      SizedBox(height:MediaQuery.sizeOf(ctx).height*.8,child:ListView(padding:const EdgeInsets.all(20),children:[
        Text('Historial de hábitos',style:Theme.of(ctx).textTheme.titleLarge),
        if(!rows.any((r)=>byId.containsKey(r.taskId)))const ListTile(title:Text('Todavía no hay registros')),
        for(final row in rows.where((r)=>byId.containsKey(r.taskId)))ListTile(
          title:Text(byId[row.taskId]!.title),
          subtitle:Text('${row.completedAt.toLocal().day}/${row.completedAt.toLocal().month}/${row.completedAt.toLocal().year} · ${row.status==HabitTaskCompletionStatus.skipped?'Omitido':'Actividad registrada'}${row.minutesSpent>0?' · ${row.minutesSpent} min':''}'),
          trailing:byId[row.taskId]!.source==HabitTaskSource.coach?null:IconButton(tooltip:'Deshacer registro',icon:const Icon(Icons.undo),onPressed:()async{
            await ref.read(habitTasksProvider.notifier).undoCompletion(row.id);
            if(ctx.mounted)Navigator.pop(ctx);
          }),
        ),
      ])));
  }
  Widget _heading(String title,{Widget? action})=>Padding(
    padding: EdgeInsets.only(bottom: AppUiTokens.of(context).itemGap),
    child: Row(children:[
      Expanded(child:SectionHeading(title:title)),
      if(action!=null)action,
    ]),
  );
  Widget _gap()=>SizedBox(height:AppUiTokens.of(context).sectionGap);
  Widget _habitRow(HabitTask task,List<HabitTaskCompletion> rows,DateTime now){
    final done=HabitScheduleService.isCompletedOn(task,rows,now);
    final resolved=HabitScheduleService.isResolvedOn(task,rows,now);
    final paused=task.pausedUntil!=null&&HabitIntegrityPolicy.day(now).isBefore(HabitIntegrityPolicy.day(task.pausedUntil!));
    final pending=HabitIntegrityPolicy.pending(task,rows,now);
    final goal=task.weeklyGoal;
    final subtitle=<String>[
      if(paused)'En pausa' else if(done)'Completado hoy' else if(resolved)'Omitido' else if(pending)'Pendiente' else 'No previsto hoy',
      if(goal!=null)'${HabitIntegrityPolicy.completedDays(task,rows,now)}/$goal días esta semana',
      if(task.targetMinutes>0)'${HabitScheduleService.minutesOn(task,rows,now)}/${HabitScheduleService.targetMinutesOn(task,rows,now)} min',
      if(task.targetQuantity!=null)'${HabitScheduleService.quantityOn(task,rows,now).toStringAsFixed(1)}/${task.targetQuantity} ${task.quantityUnit}',
      if(task.source==HabitTaskSource.coach)'Coach',
    ].join(' · ');
    return ListTile(contentPadding:EdgeInsets.zero,
      leading:Icon(done?Icons.check_circle_outline:resolved?Icons.remove_circle_outline:task.targetMinutes>0?Icons.play_circle_outline:Icons.circle_outlined,
        color:done?Theme.of(context).colorScheme.primary:null),
      title:Text(task.title),subtitle:Text([if(task.group.isNotEmpty)task.group,subtitle].join(' · ')),
      onTap:pending?()=>_run(task):null,
      trailing:task.source==HabitTaskSource.coach?IconButton(tooltip:'Abrir Coach',icon:const Icon(Icons.chevron_right),onPressed:()=>_route(const CoachHubPage())):
        AppContextMenu<String>(onSelected:(v)=>_taskMenu(task,v),itemBuilder:(_)=>[
          const PopupMenuItem(value:'edit',child:AppMenuLabel(icon:Icons.edit_outlined,label:'Editar')),
          PopupMenuItem(value:'pin',child:AppMenuLabel(icon:Icons.push_pin_outlined,label:task.pinned?'Quitar destacado':'Destacar')),
          const PopupMenuItem(value:'reminder',child:AppMenuLabel(icon:Icons.notifications_none,label:'Recordatorio')),
          if(pending)const PopupMenuItem(value:'skip',child:AppMenuLabel(icon:Icons.remove_circle_outline,label:'Omitir hoy')),
          PopupMenuItem(value:paused?'resume':'pause',child:AppMenuLabel(icon:paused?Icons.play_arrow:Icons.pause,label:paused?'Reanudar':'Pausar hasta…')),
          const PopupMenuItem(value:'archive',child:AppMenuLabel(icon:Icons.archive_outlined,label:'Archivar')),
        ]),
    );
  }
  List<Widget> _habits(List<HabitTask> tasks,List<HabitTaskCompletion> rows,DateTime now){
    final pending=tasks.where((t)=>HabitIntegrityPolicy.pending(t,rows,now)).toList();
    final summary=HabitIntegrityPolicy.dailySummary(tasks,rows,now);
    final done=summary.completed;
    final total=summary.total;
    final active=ref.watch(habitStudyTimerProvider);
    final activeTask=ref.watch(visibleHabitTasksProvider).where((t)=>t.id==active?.taskId).firstOrNull;
    final counts=HabitIntegrityPolicy.weeklySummaries(tasks,rows,now);
    final ordered=[...tasks]..sort((a,b){if(a.pinned!=b.pinned)return a.pinned?-1:1;final ap=pending.contains(a),bp=pending.contains(b);if(ap!=bp)return ap?-1:1;return a.group.compareTo(b.group);});
    return [
      if(ref.watch(faithModuleEnabledProvider))...[
        PremiumCard(padding:AppUiTokens.of(context).compactCardInsets,child:ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.menu_book_outlined),title:const Text('Mi camino de fe'),subtitle:const Text('Lectura y estudios bíblicos'),trailing:const Icon(Icons.chevron_right),onTap:()=>_route(const FaithPathPage()))),_gap(),
      ],
      _heading('Mi día',action:TextButton.icon(onPressed:()=>_editHabit(),icon:const Icon(Icons.add),label:const Text('Nuevo'))),
      if(total>0)PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('$done/$total',style:Theme.of(context).textTheme.headlineMedium),
        Text(total==0?'Sin hábitos previstos hoy':[summary.pending==1?'1 pendiente':'${summary.pending} pendientes',
          if(summary.skipped>0)summary.skipped==1?'1 omitido':'${summary.skipped} omitidos'].join(' · '),
          style:AppTypography.bodySmall),
        SizedBox(height:AppUiTokens.of(context).itemGap),LinearProgressIndicator(
          borderRadius:AppRadius.sm_, value:total==0?0:(done/total).clamp(0.0,1.0).toDouble()),
      ])),_gap(),
      if(activeTask!=null)...[PremiumCard(child:ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.timer_outlined),
        title:Text('Sesión activa · ${activeTask.title}'),trailing:const Icon(Icons.chevron_right),onTap:()=>_resumeTask(activeTask))),_gap()],
      _heading('Mis hábitos',action:TextButton(onPressed:_templates,child:const Text('Plantillas'))),
      if(tasks.isEmpty)const AppEmptyState(icon:Icons.calendar_today_outlined,title:'Construye tu rutina',description:'Crea tu primer hábito y avanza a tu ritmo.')
      else PremiumCard(padding:AppUiTokens.of(context).compactCardInsets,child:Column(children:[
        for(final (i,task) in ordered.indexed)...[
          if(i>0)const Divider(height:1),
          _habitRow(task,rows,now),
        ],
      ])),_gap(),
      if(tasks.isNotEmpty)...[
      _heading('Constancia semanal'),
      PremiumCard(child:Row(children:[for(var i=0;i<7;i++)Expanded(child:Builder(builder:(ctx){
        final count=counts[i];
        return Column(children:[Text(['L','M','X','J','V','S','D'][i],style:AppTypography.labelSmall),const SizedBox(height:6),
          Semantics(label:count==null?'Día futuro':'${count.completed} de ${count.total} completados',
            child:CircleAvatar(radius:15,backgroundColor:(count?.completed??0)>0?Theme.of(ctx).colorScheme.primaryContainer:AppColors.of(ctx).surfaceHigh,
              child:FittedBox(fit:BoxFit.scaleDown,child:Text(count==null||count.total==0?'—':'${count.completed}/${count.total}',style:Theme.of(ctx).textTheme.labelSmall))))]);
      }))])),_gap(),
      TextButton.icon(onPressed:_calendar,icon:const Icon(Icons.calendar_month_outlined),label:const Text('Calendario de hábitos')),
      TextButton.icon(onPressed:()=>_history(ref.read(habitTaskRepositoryProvider).getTasks(includeArchived:true).where((t)=>HabitIntegrityPolicy.isPersonalDashboardTask(t)&&(!t.faithSpecific||ref.read(faithModuleEnabledProvider))).toList(),rows),icon:const Icon(Icons.history),label:const Text('Historial de hábitos')),
      ],
      TextButton.icon(onPressed:()=>_archived(),icon:const Icon(Icons.archive_outlined),label:const Text('Hábitos archivados')),
    ];
  }
  Future<void> _calendar()async{
    final today=HabitIntegrityPolicy.day(DateTime.now());
    final date=await AppDatePicker.show(context:context,initialDate:today,firstDate:DateTime(today.year-5),lastDate:today,helpText:'Consultar día');
    if(date==null||!mounted)return;
    await _route(_HabitCalendarDayPage(date:date));
  }
  Future<void> _templates()async{
    final templates=[HabitTaskTemplates.personalReading20Minutes,HabitTaskTemplates.mobility10Minutes,HabitTaskTemplates.windDown10Minutes,if(ref.read(faithModuleEnabledProvider))HabitTaskTemplates.bibleReading10Minutes];
    final choice=await BottomActionSheet.open<HabitTaskTemplate>(context:context,showClose:true,builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:[
      const ListTile(title:Text('Plantillas de hábitos')),
      for(final t in templates)ListTile(title:Text(t.title),subtitle:Text(t.notes.isEmpty?'${t.targetMinutes} min':t.notes),onTap:()=>Navigator.pop(ctx,t)),
    ])));
    if(choice!=null&&mounted){
      try{final task=await ref.read(habitTasksProvider.notifier).ensureTemplate(choice);if(mounted)await _editHabit(task);}
      catch(_){_message('No se pudo crear la plantilla.');}
    }
  }
  Future<void> _archived()async{
    final faith=ref.read(faithModuleEnabledProvider);
    final rows=ref.read(habitTaskRepositoryProvider).getTasks(includeArchived:true).where((t)=>t.archived&&t.source!=HabitTaskSource.coach&&(!t.faithSpecific||faith)).toList();
    final id=await BottomActionSheet.open<String>(context:context,showClose:true,builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:[
      const ListTile(title:Text('Hábitos archivados')),
      if(rows.isEmpty)const ListTile(title:Text('No hay hábitos archivados')),
      for(final t in rows)ListTile(title:Text(t.title),subtitle:const Text('Conserva su historial'),trailing:const Icon(Icons.restore),onTap:()=>Navigator.pop(ctx,t.id)),
    ])));
    if(id!=null&&mounted)await ref.read(habitTasksProvider.notifier).restoreArchivedTask(id);
  }
  Future<Uint8List?> _cover(PersonalReadingDocument doc)=>_covers.putIfAbsent(doc.id,()async{
    if(doc.physical)return null;
    try{
      final value=await const MethodChannel('stk_haven/pdf_reader').invokeMapMethod<String,dynamic>('renderPage',{'path':doc.localPath,'page':1,'thumbnail':true});
      return value?['bytes'] as Uint8List?;
    }catch(_){return null;}
  });
  Future<void> _importLibrary()async{
    if(_importing)return;setState(()=>_importing=true);
    try{
      final result=await _library.importLibrary();
      if(result!=null)_message('${result.imported} libros importados · ${result.duplicates} ya existentes');
    }catch(_){_message('No se pudo restaurar la biblioteca. Selecciona el JSON y todos sus PDF originales. Tus libros existentes no cambiaron.');}
    finally{if(mounted){setState(()=>_importing=false);await _reload();}}
  }
  Future<void> _exportLibrary()async{
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Exportar biblioteca'),
      content:const Text('Se compartirán los PDF disponibles, el progreso y las notas de página. El destino elegido puede conservar una copia.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Compartir'))]));
    if(ok!=true||!mounted)return;
    try{
      final dir=await Directory.systemTemp.createTemp('stk_reading_export_');
      final manifest=File('${dir.path}/biblioteca.json');
      await manifest.writeAsString(jsonEncode(_documents.map((d)=>d.toJson()..remove('localPath')).toList()));
      final files=<XFile>[XFile(manifest.path)];
      for(final d in _documents){if(!d.physical&&await File(d.localPath).exists())files.add(XFile(d.localPath,name:d.originalFileName));}
      if(!mounted)return;
      final box=context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(ShareParams(files:files,sharePositionOrigin:box==null?null:box.localToGlobal(Offset.zero)&box.size));
      await dir.delete(recursive:true);
    }catch(_){_message('No se pudo exportar la biblioteca.');}
  }
  Widget _book(PersonalReadingDocument doc)=>PremiumCard(padding:AppUiTokens.of(context).compactCardInsets,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    ListTile(contentPadding:EdgeInsets.zero,leading:SizedBox(width:48,height:64,child:FutureBuilder<Uint8List?>(future:_cover(doc),builder:(ctx,snapshot)=>snapshot.data==null?
      Icon(doc.physical?Icons.menu_book_outlined:Icons.picture_as_pdf_outlined,size:32,color:Theme.of(ctx).colorScheme.primary):Image.memory(snapshot.data!,fit:BoxFit.contain))),
      title:Text(doc.title,maxLines:2,overflow:TextOverflow.ellipsis,semanticsLabel:doc.title,style:AppTypography.bodyLarge),subtitle:Text([if(doc.author.isNotEmpty)doc.author,doc.finished?'Terminado':doc.totalPages==0?'Sin abrir':'Página ${doc.currentPage} de ${doc.totalPages}'].join(' · ')),
      onTap:()=>_openBook(doc),trailing:AppContextMenu<String>(onSelected:(v)=>_bookMenu(doc,v),itemBuilder:(_)=>[
        const PopupMenuItem(value:'edit',child:AppMenuLabel(icon:Icons.edit_outlined,label:'Editar y objetivo')),
        PopupMenuItem(value:'favorite',child:AppMenuLabel(icon:Icons.favorite_border,label:doc.favorite?'Quitar favorito':'Añadir a favoritos')),
        PopupMenuItem(value:'finish',child:AppMenuLabel(icon:Icons.check_circle_outline,label:doc.finished?'Volver a lectura':'Marcar terminado')),
        PopupMenuItem(value:'archive',child:AppMenuLabel(icon:Icons.archive_outlined,label:doc.archived?'Restaurar libro':'Archivar libro')),
        const PopupMenuDivider(height:1),
        const PopupMenuItem(value:'delete',child:AppMenuLabel(icon:Icons.delete_outline,label:'Eliminar',destructive:true)),
      ])),
    if(doc.totalPages>0)LinearProgressIndicator(value:doc.progress,borderRadius:AppRadius.sm_),
    if(!doc.finished&&(doc.goalKind==ReadingGoalKind.minutes||doc.goalKind==ReadingGoalKind.pages))Padding(padding:EdgeInsets.only(top:AppUiTokens.of(context).itemGap),child:Text('${doc.progressToday(DateTime.now())}/${doc.goalAmount} ${doc.goalKind==ReadingGoalKind.minutes?'min':'páginas'} hoy',style:AppTypography.bodySmall)),
    if(!doc.finished&&doc.suggestedPagesPerDay>0)Padding(padding:const EdgeInsets.only(top:8),child:Text('${doc.suggestedPagesPerDay} páginas/día · objetivo de ${doc.goalDays} días',style:Theme.of(context).textTheme.bodySmall)),
  ]));
  List<Widget> _reading(DateTime now){
    final recent=_documents.where((d)=>!d.archived&&!d.finished&&d.lastReadAt!=null).firstOrNull;
    final collections=_documents.map((d)=>d.collection).where((s)=>s.isNotEmpty).toSet().toList()..sort();
    final query=_search.text.toLowerCase().trim();
    final selectedCollection=collections.contains(_collection)?_collection:'';
    _collection=selectedCollection;
    final filtered=_documents.where((d)=>(query.isEmpty||'${d.title} ${d.author}'.toLowerCase().contains(query))&&(selectedCollection.isEmpty||d.collection==selectedCollection)&&(_filter==5?d.archived:!d.archived)&&
      (_filter==0||_filter==1&&!d.finished&&d.lastReadAt!=null||_filter==2&&d.lastReadAt==null&&!d.finished||_filter==3&&d.finished||_filter==4&&d.favorite||_filter==5)).toList();
    final habits=ref.watch(habitTasksProvider);
    final seconds=ReadingStatistics.secondsLastSevenDays(_documents,now,tasks:habits.tasks,completions:habits.completions);
    return [
      if(recent!=null&&_filter==0&&query.isEmpty&&selectedCollection.isEmpty)...[_heading('Continuar leyendo'),_book(recent),_gap()],
      if(_documents.isNotEmpty)PremiumCard(padding:AppUiTokens.of(context).compactCardInsets,child:Row(children:[
        Expanded(child:Column(children:[Text('${seconds~/60} min',style:Theme.of(context).textTheme.titleLarge),const Text('Lectura · 7 días')])),
        Expanded(child:Column(children:[Text('${_documents.where((d)=>d.finished).length}',style:Theme.of(context).textTheme.titleLarge),const Text('Terminados')])),
      ])),_gap(),
      _heading('Mi biblioteca',action:AppContextMenu<String>(tooltip:'Añadir libro',icon:const Icon(Icons.add_circle_outline),
        onSelected:(v){if(v=='pdf'){unawaited(_import());}else{unawaited(_editBook());}},
        itemBuilder:(_)=>const [PopupMenuItem(value:'pdf',child:AppMenuLabel(icon:Icons.picture_as_pdf_outlined,label:'Importar PDF')),PopupMenuItem(value:'physical',child:AppMenuLabel(icon:Icons.menu_book_outlined,label:'Libro físico'))])),
      AppSearchField(controller:_search,hint:'Buscar título o autor',onChanged:(_)=>setState((){})),
      SizedBox(height:AppUiTokens.of(context).itemGap),
      Row(children:[Expanded(child:AppFilterField<int>(compact:true,label:'Estado',value:_filter,options:[for(final (i,label) in ['Todos','Leyendo','Por leer','Terminados','Favoritos','Archivados'].indexed)DropdownMenuItem(value:i,child:Text(label))],onChanged:(v)=>setState(()=>_filter=v??0))),IconButton(tooltip:_gridBooks?'Vista de lista':'Vista de cuadrícula',icon:Icon(_gridBooks?Icons.view_list_outlined:Icons.grid_view),onPressed:()=>setState(()=>_gridBooks=!_gridBooks))]),
      if(collections.isNotEmpty)AppFilterField<String>(compact:true,label:'Colección',value:selectedCollection,options:[const DropdownMenuItem(value:'',child:Text('Todas')),for(final name in collections)DropdownMenuItem(value:name,child:Text(name))],onChanged:(v)=>setState(()=>_collection=v??'')),_gap(),
      if(_loading||_importing)const Center(child:CircularProgressIndicator()),
      if(_libraryError!=null)PremiumCard(child:ListTile(title:Text(_libraryError!),trailing:IconButton(tooltip:'Reintentar',icon:const Icon(Icons.refresh),onPressed:_reload))),
      if(!_loading&&_libraryError==null&&filtered.isEmpty)AppEmptyState(icon:Icons.library_books_outlined,title:_documents.isEmpty?'Tu biblioteca personal':'No hay libros en esta vista',description:_documents.isEmpty?'Importa un PDF o añade un libro físico.':'Prueba otros filtros o cambia la búsqueda.',actionLabel:_documents.isEmpty?'Importar PDF':'Restablecer filtros',onAction:_documents.isEmpty?_import:()=>setState((){_filter=0;_collection='';})),
      if(_gridBooks)LayoutBuilder(builder:(ctx,limits){final ui=AppUiTokens.of(ctx);final columns=limits.maxWidth>=540?3:2;final width=(limits.maxWidth-(columns-1)*ui.itemGap)/columns;return Wrap(spacing:ui.itemGap,runSpacing:ui.itemGap,children:[for(final d in filtered.where((d)=>d.id!=recent?.id||_filter!=0||query.isNotEmpty||selectedCollection.isNotEmpty))SizedBox(width:width,child:PremiumCard(onTap:()=>_openBook(d),child:Column(children:[SizedBox(height:100,child:FutureBuilder<Uint8List?>(future:_cover(d),builder:(_,snap)=>snap.data==null?const Icon(Icons.menu_book_outlined,size:48):Image.memory(snap.data!,fit:BoxFit.contain))),Text(d.title,maxLines:2,overflow:TextOverflow.ellipsis),LinearProgressIndicator(value:d.progress),Text('${(d.progress*100).round()} %')])))]);})
      else for(final doc in filtered.where((d)=>d.id!=recent?.id||_filter!=0||query.isNotEmpty||selectedCollection.isNotEmpty))...[_book(doc),SizedBox(height:AppUiTokens.of(context).itemGap)],
      if(_documents.isNotEmpty)TextButton.icon(onPressed:()=>_activityHistory(reading:true),icon:const Icon(Icons.history),label:const Text('Historial de lectura')),
      if(_documents.isNotEmpty)TextButton.icon(onPressed:_readingNotebook,icon:const Icon(Icons.edit_note),label:const Text('Cuaderno de lectura')),
      TextButton.icon(onPressed:_importing?null:_importLibrary,icon:const Icon(Icons.file_download_outlined),label:const Text('Restaurar biblioteca exportada')),
      if(_documents.isNotEmpty)TextButton.icon(onPressed:_exportLibrary,icon:const Icon(Icons.ios_share),label:const Text('Exportar biblioteca y notas')),
      OutlinedButton.icon(onPressed:()async{
        final task=await ref.read(habitTasksProvider.notifier).ensureTemplate(HabitTaskTemplates.personalReading20Minutes);
        if(mounted)await _reminder(task);
      },icon:const Icon(Icons.notifications_none),label:const Text('Recordatorio de lectura')),
    ];
  }
  Future<void> _activityHistory({required bool reading})async{
    final tasks=ref.read(habitTaskRepositoryProvider).getTasks(includeArchived:true);
    final ids={for(final t in tasks.where((t)=>!t.faithSpecific&&t.source!=HabitTaskSource.coach&&(reading?t.type==HabitTaskType.readingTimer:!t.sourceReference.startsWith('template:focus:break:'))))t.id:t};
    final seen=<String>{};
    final entries=<({DateTime at,String title,int minutes})>[];
    if(reading){for(final book in _documents){for(final session in book.sessions){if(session.seconds>0&&seen.add(session.id))entries.add((at:session.startedAt,title:book.title,minutes:session.seconds~/60));}}}
    for(final row in ref.read(habitTasksProvider).completions){if(ids.containsKey(row.taskId)&&(reading||row.activityKind=='focus'||ids[row.taskId]!.sourceReference.startsWith('template:focus:'))&&row.activityKind!='focus_break'&&row.status==HabitTaskCompletionStatus.completed&&row.minutesSpent>0&&(!reading||!row.id.startsWith('reading:')||!seen.contains(row.id.substring(8))))entries.add((at:row.completedAt,title:ids[row.taskId]!.title,minutes:row.minutesSpent));}
    entries.removeWhere((e)=>e.at.isAfter(DateTime.now()));
    entries.sort((a,b)=>b.at.compareTo(a.at));
    await Navigator.of(context).push<void>(MaterialPageRoute(builder:(ctx)=>Scaffold(appBar:AppBar(title:Text(reading?'Historial de lectura':'Historial de enfoque')),body:ListView(padding:SecondaryScreenInsets.scrollPadding(ctx,AppUiTokens.of(ctx).pageInsets()),children:[
      if(entries.isEmpty)const AppEmptyState(icon:Icons.history,title:'Todavía sin sesiones',description:'Tus registros aparecerán cuando realices una actividad.'),
      for(final e in entries)...[PremiumCard(padding:AppUiTokens.of(ctx).compactCardInsets,child:ListTile(contentPadding:EdgeInsets.zero,title:Text(e.title),subtitle:Text('${e.at.toLocal().day}/${e.at.toLocal().month}/${e.at.toLocal().year}'),trailing:Text('${e.minutes} min'))),SizedBox(height:AppUiTokens.of(ctx).itemGap)],
    ]))));
  }
  Future<void> _readingNotebook()async{
    final docs=_documents.where((d)=>d.pageNotes.isNotEmpty||d.bookmarks.isNotEmpty||d.highlights.isNotEmpty).toList();
    await Navigator.of(context).push<void>(MaterialPageRoute(builder:(ctx)=>Scaffold(appBar:AppBar(title:const Text('Cuaderno de lectura')),body:ListView(padding:SecondaryScreenInsets.scrollPadding(ctx,AppUiTokens.of(ctx).pageInsets()),children:[
      if(docs.isEmpty)const AppEmptyState(icon:Icons.edit_note,title:'Tus anotaciones',description:'Las notas, marcadores y resaltados de tus libros aparecerán aquí.'),
      for(final d in docs)...[
        SectionHeading(title:d.title),SizedBox(height:AppUiTokens.of(ctx).itemGap),
        PremiumCard(child:Column(children:[for(final p in (<int>{...d.pageNotes.keys,...d.bookmarks,...d.highlights.keys}.toList()..sort()))ListTile(contentPadding:EdgeInsets.zero,leading:Icon(d.bookmarks.contains(p)?Icons.bookmark_outline:Icons.edit_note),title:Text('Página $p'),subtitle:Text([if(d.pageNotes[p]!=null)d.pageNotes[p]!,...(d.highlights[p]??const <String>[])].join('\n')),onTap:()async{await Navigator.of(ctx).push<void>(MaterialPageRoute(builder:(_)=>PersonalPdfReaderPage(document:d.copyWith(currentPage:p),repository:_library)));})])),
        SizedBox(height:AppUiTokens.of(ctx).sectionGap),
      ],
    ]))));
    if(mounted)await _reload();
  }
  Future<void> _resumeTask(HabitTask task) async {
    if(task.sourceReference=='template:breathing'){await _route(const WindDownPage(breathingOnly:true));return;}
    if(task.sourceReference=='template:wind_down'||task.title==HabitTaskTemplates.windDown10Minutes.title){await _route(const WindDownPage());return;}
    if(task.sourceReference=='template:personal_pause'||task.title==HabitTaskTemplates.recoveryPause.title){await _route(const RecoveryPausePage());return;}
    await _route(HabitStudyTimerPage(task:task));
  }
  Future<void> _startFocus()async{
    if(!_busy.add('focus:start'))return;
    try{
    final active=ref.read(habitStudyTimerProvider);
    final tasks=ref.read(habitTasksProvider).tasks;
    final existing=tasks.where((t)=>t.id==active?.taskId&&(!t.faithSpecific||ref.read(faithModuleEnabledProvider))).firstOrNull;
    if(existing!=null){await _resumeTask(existing);return;}
    if(active!=null){_message('Descarta la sesión no disponible antes de iniciar otra.');return;}
      final notifier=ref.read(habitTasksProvider.notifier);
      final pending=tasks.where((t)=>!t.faithSpecific&&t.source!=HabitTaskSource.coach&&
        (t.type==HabitTaskType.studySession||t.type==HabitTaskType.readingTimer)&&HabitIntegrityPolicy.isPersonalDashboardTask(t)&&
        HabitIntegrityPolicy.pending(t,ref.read(habitTasksProvider).completions,DateTime.now())).toList();
      String? linked;
      if(pending.isNotEmpty){
        linked=await showDialog<String>(context:context,builder:(ctx)=>SimpleDialog(title:const Text('Vincular concentración'),children:[
          SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'independent'),child:const Text('Sesión independiente')),
          for(final t in pending)SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,t.id),child:Text(t.title)),
        ]));
        if(linked==null||!mounted)return;
        if(linked!='independent'){
          final selected=pending.firstWhere((t)=>t.id==linked);
          await _route(HabitStudyTimerPage(task:selected,focusMinutes:_focus,notifyOnEnd:_notifyFocus,breakMinutes:_focusBreak,totalCycles:_focus==0?1:_focusCycles));return;
        }
      }
      final task=tasks.where((t)=>t.sourceReference=='template:focus:$_focus').firstOrNull??
        await notifier.createTask(title:'Sesión de enfoque',category:'Enfoque',type:HabitTaskType.studySession,
          targetMinutes:_focus,recurrence:HabitRecurrenceType.once,sourceReference:'template:focus:$_focus');
      if(mounted)await _route(HabitStudyTimerPage(task:task,focusMinutes:_focus,notifyOnEnd:_notifyFocus,breakMinutes:_focusBreak,totalCycles:_focus==0?1:_focusCycles));
    }catch(_){_message('No se pudo iniciar la sesión.');}
    finally{_busy.remove('focus:start');}
  }
  Future<void> _discardActive()async{
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Descartar sesión activa'),
      content:const Text('No se registrarán sus minutos. Los registros ya guardados no cambian.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Descartar'))]));
    if(ok==true&&mounted)await ref.read(habitStudyTimerProvider.notifier).clear();
  }
  List<Widget> _focusPanel()=>[
    _heading('Sesión de enfoque'),
    if(ref.watch(habitStudyTimerProvider)!=null)...[
      PremiumCard(child:Column(children:[
        const ListTile(title:Text('Tienes una sesión activa'),subtitle:Text('Retómala antes de iniciar otra.')),
        Wrap(spacing:8,children:[TextButton(onPressed:_startFocus,child:const Text('Retomar')),TextButton(onPressed:_discardActive,child:const Text('Descartar'))]),
      ])),_gap(),
    ] else ...[
    PremiumCard(padding:AppUiTokens.of(context).compactCardInsets,child:Column(children:[
      Icon(Icons.timer_outlined,size:28,color:Theme.of(context).colorScheme.primary),
      const SizedBox(height:8),Text(_focus==0?'00:00':'$_focus:00',style:Theme.of(context).textTheme.displaySmall),
      Wrap(spacing:AppUiTokens.of(context).itemGap,children:[for(final m in [0,15,25,50])ChoiceChip(label:Text(m==0?'Libre':'$m min'),selected:_focus==m,onSelected:(_) {setState(()=>_focus=m);unawaited(_saveFocus());}),TextButton(onPressed:()async{final value=await NumericDurationDialog.show(context,title:'Tiempo personalizado',label:'Minutos',helper:'De 1 a 180 minutos',maxSeconds:180,unitLabel:'minutos',actionLabel:'Aplicar',initialSeconds:_focus>0?_focus:25);if(value!=null&&mounted){setState(()=>_focus=value);await _saveFocus();}},child:const Text('Otro'))]),
      if(_focus==0)const Text('Sin límite de tiempo') else ...[
        ListTile(contentPadding:EdgeInsets.zero,title:const Text('Descanso'),trailing:TextButton(onPressed:()async{final v=await NumericDurationDialog.show(context,title:'Descanso',label:'Minutos',helper:'De 1 a 60 minutos',maxSeconds:60,unitLabel:'minutos',actionLabel:'Aplicar',initialSeconds:_focusBreak);if(v!=null&&mounted){setState(()=>_focusBreak=v);await _saveFocus();}},child:Text('$_focusBreak min'))),
        AppFilterField<int>(label:'Ciclos de concentración',value:_focusCycles,options:[for(var i=1;i<=12;i++)DropdownMenuItem(value:i,child:Text('$i ${i==1?'ciclo':'ciclos'}'))],onChanged:(v){if(v!=null){setState(()=>_focusCycles=v);unawaited(_saveFocus());}}),
      ],
      SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Avisarme al terminar'),value:_notifyFocus,onChanged:(v)async{
        if(v&&!await FocusTimerNotificationService.requestPermission()){_message('No se pudo activar el aviso. Revisa los permisos.');return;}
        if(mounted){setState(()=>_notifyFocus=v);await _saveFocus();}
      }),
      const SizedBox(height:12),FilledButton.icon(onPressed:_startFocus,icon:const Icon(Icons.play_arrow),label:const Text('Iniciar concentración')),
    ])),_gap(),
    ],
    TextButton.icon(onPressed:()=>_activityHistory(reading:false),icon:const Icon(Icons.history),label:const Text('Historial de enfoque')),
    _heading('Bienestar personal'),
    PremiumCard(child:Column(children:[
      ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.bedtime_outlined),title:const Text('Rutina nocturna'),
        subtitle:const Text('Preparar el descanso'),trailing:const Icon(Icons.chevron_right),onTap:()=>_route(const WindDownPage())),
      const Divider(height:1),
      ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.air),title:const Text('Respiración guiada'),
        subtitle:const Text('Una pausa breve'),trailing:const Icon(Icons.chevron_right),onTap:()=>_route(const WindDownPage(breathingOnly:true))),
      const Divider(height:1),
      ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.shield_outlined),title:const Text('Pausa personal'),
        subtitle:const Text('Apoyo ante momentos difíciles'),trailing:const Icon(Icons.chevron_right),onTap:()=>_route(const RecoveryPausePage())),
      const Divider(height:1),
      ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.edit_note),title:const Text('Diario privado'),
        trailing:const Icon(Icons.chevron_right),onTap:()=>_route(const PrivateJournalPage())),
    ])),_gap(),
    TextButton.icon(onPressed:()async{
      final task=await ref.read(habitTasksProvider.notifier).ensureTemplate(HabitTaskTemplates.windDown10Minutes);
      if(mounted)await _reminder(task);
    },icon:const Icon(Icons.notifications_none),label:const Text('Recordatorio nocturno')),
  ];
  @override
  Widget build(BuildContext context){
    ref.watch(coachTaskLazySyncProvider);
    final tasks=ref.watch(visibleHabitTasksProvider).where(HabitIntegrityPolicy.isPersonalDashboardTask).toList();
    final now=DateTime.now();
    final rows=ref.watch(habitTasksProvider.select((s)=>s.completions))
      .where((c)=>!c.completedAt.isAfter(now)).toList();
    return Scaffold(appBar:AppBar(title:const Text('Hábitos & Lectura')),
      body:Column(children:[
        Padding(padding:AppUiTokens.of(context).pageInsets(top:8,bottom:8),
          child:AppSectionSelector(labels:const ['Hábitos','Lectura','Enfoque'],
            selected:_tab,onChanged:(i)=>setState(()=>_tab=i))),
        Expanded(child:ListView(key:PageStorageKey('habit_tab_$_tab'),padding:SecondaryScreenInsets.scrollPadding(context,AppUiTokens.of(context).pageInsets()),
          children:_tab==0?_habits(tasks,rows,now):_tab==1?_reading(now):_focusPanel())),
      ]),
    );
  }
}

class _HabitCalendarDayPage extends ConsumerStatefulWidget{
  final DateTime date;
  const _HabitCalendarDayPage({required this.date});
  @override ConsumerState<_HabitCalendarDayPage> createState()=>_HabitCalendarDayPageState();
}
class _HabitCalendarDayPageState extends ConsumerState<_HabitCalendarDayPage>{
  final _busy=<String>{};
  DateTime get _cutoff{
    final date=widget.date,now=DateTime.now();
    final end=DateTime(date.year,date.month,date.day+1).subtract(const Duration(seconds:1));
    return end.isAfter(now)?now:end;
  }
  Future<void> _record(HabitTask task)async{
    if(!_busy.add(task.id))return;
    setState((){});
    try{
      final effective=task.atDate(widget.date);
      final notifier=ref.read(habitTasksProvider.notifier);
      final rows=ref.read(habitTasksProvider).completions;
      final target=HabitScheduleService.targetMinutesOn(task,rows,_cutoff);
      final quantity=HabitScheduleService.targetQuantityOn(task,rows,_cutoff);
      var minutes=0;double? amount;
      if(quantity!=null&&quantity>0){
        final controller=TextEditingController();
        final result=await showDialog<double>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(
          title:Text('Registrar ${effective.quantityUnit}'),content:TextField(controller:controller,keyboardType:const TextInputType.numberWithOptions(decimal:true),inputFormatters:const [NumericDraftFormatter()],onChanged:(_)=>change((){}),decoration:const InputDecoration(labelText:'Cantidad realizada')),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),FilledButton(onPressed:(NumericInput.parseDecimal(controller.text)??0)>0?()=>Navigator.pop(ctx,NumericInput.parseDecimal(controller.text)):null,child:const Text('Registrar'))])));
        controller.dispose();if(result==null||!mounted)return;amount=result;
      }else if(target>0){
        final value=await NumericDurationDialog.show(context,title:'Registrar actividad',label:'Minutos reales',helper:'Tiempo que realizaste ese día',maxSeconds:1440,unitLabel:'minutos',actionLabel:'Registrar');
        if(value==null||!mounted)return;minutes=value;
      }
      if(!mounted)return;
      if(task.faithSpecific&&!ref.read(faithModuleEnabledProvider))return;
      if(!HabitIntegrityPolicy.pending(task,ref.read(habitTasksProvider).completions,_cutoff))return;
      await notifier.completeTask(taskId:task.id,completedAt:_cutoff,minutesSpent:minutes,quantity:amount);
    }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo registrar la actividad.')));}
    finally{if(mounted)setState(()=>_busy.remove(task.id));}
  }
  @override Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final state=ref.watch(habitTasksProvider);
    final faith=ref.watch(faithModuleEnabledProvider);
    final tasks=ref.read(habitTaskRepositoryProvider).getTasks(includeArchived:true).where((t)=>HabitIntegrityPolicy.isPersonalDashboardTask(t)&&(!t.faithSpecific||faith)).toList();
    final rows=state.completions.where((r)=>!r.completedAt.isAfter(_cutoff)).toList();
    final daily=HabitIntegrityPolicy.dailyTasks(tasks,rows,_cutoff);
    final summary=HabitIntegrityPolicy.dailySummary(tasks,rows,_cutoff);
    final date=widget.date;
    return Scaffold(appBar:AppBar(title:Text('${date.day}/${date.month}/${date.year}')),body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
      if(daily.isEmpty)const AppEmptyState(icon:Icons.calendar_today_outlined,title:'Sin hábitos previstos',description:'No hay objetivos para este día.'),
      if(daily.isNotEmpty)...[
        PremiumCard(child:Text('${summary.completed}/${summary.total} completados · ${summary.skipped} omitidos',style:AppTypography.headlineSmall)),
        SizedBox(height:ui.itemGap),
        PremiumCard(child:Column(children:[
          for(final t in daily)ListTile(contentPadding:EdgeInsets.zero,title:Text(t.title),subtitle:Text(HabitScheduleService.isCompletedOn(t,rows,_cutoff)?'Completado':HabitScheduleService.isResolvedOn(t,rows,_cutoff)?'Omitido':t.atDate(date).targetMinutes>0?'${HabitScheduleService.minutesOn(t,rows,_cutoff)}/${HabitScheduleService.targetMinutesOn(t,rows,_cutoff)} min':'Pendiente'),
          trailing:!t.archived&&t.source!=HabitTaskSource.coach&&HabitIntegrityPolicy.pending(t,rows,_cutoff)?IconButton(tooltip:'Registrar actividad',onPressed:_busy.contains(t.id)?null:()=>_record(t),icon:const Icon(Icons.add_circle_outline)):null),
        ])),
      ],
    ]));
  }
}
