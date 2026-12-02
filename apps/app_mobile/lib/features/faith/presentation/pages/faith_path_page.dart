import 'package:core/features/habits/data/study_plan_repository.dart';
import 'package:core/features/faith/application/daily_verse_provider.dart';
import 'package:gym_tracker/features/habits/presentation/private_journal_page.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/domain/models/study_plan.dart';
import 'package:core/domain/models/habit_task.dart';
import 'package:core/features/faith/application/bible_init_provider.dart';
import 'package:core/features/faith/application/study_passage_provider.dart';
import 'package:core/features/habits/application/study_plan_catalog.dart';
import 'package:core/features/habits/application/study_plan_provider.dart';
import 'package:core/features/habits/application/habit_tasks_provider.dart';
import 'package:core/features/habits/application/habit_integrity_policy.dart';
import 'package:core/features/habits/application/habit_study_timer_provider.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/section_heading.dart';
import 'package:gym_tracker/core/theme/components/action_navigation_group.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/features/habits/data/private_journal_repository.dart';
import 'bible_reader_page.dart';
import 'reflection_history_page.dart';
import 'bible_study_guide_page.dart';

class FaithPathPage extends ConsumerStatefulWidget{
  const FaithPathPage({super.key});
  @override ConsumerState<FaithPathPage> createState()=>_FaithPathPageState();
}
class _FaithPathPageState extends ConsumerState<FaithPathPage>{
  bool _busy=false;
  @override void initState(){super.initState();WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)unawaited(ref.read(bibleInitProvider.notifier).initialize());});}
  Future<void> _open(StudyPlanDefinition plan,StudyPlanEnrollment? current)async{
    if(_busy)return;setState(()=>_busy=true);
    try{
      final notifier=ref.read(studyPlanEnrollmentsProvider.notifier);
      final enrollment=current??await notifier.enroll(plan.id);
      if(enrollment.paused)await notifier.setPaused(enrollment.id,false);
      final next=enrollment.nextStepIndex(plan.steps.length);
      if(next!=null&&mounted)await Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>FaithStudySessionPage(enrollmentId:enrollment.id,plan:plan,stepIndex:next)));
    }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo abrir el estudio.')));}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _customPlan()async{
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final repository=ref.read(bibleRepositoryProvider);
      final books=await repository.getBooks();if(!mounted||books.isEmpty)return;
      final book=await showDialog<String>(context:context,builder:(ctx)=>SimpleDialog(title:const Text('Elige un libro'),children:[for(final b in books)SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,b),child:Text(b))]));
      if(book==null||!mounted)return;
      final chapters=await repository.getChapters(book);if(!mounted||chapters.isEmpty)return;
      var first=chapters.first,last=chapters.last;
      final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:Text(book),content:Column(mainAxisSize:MainAxisSize.min,children:[
        AppFilterField<int>(label:'Desde capítulo',value:first,options:[for(final n in chapters)DropdownMenuItem(value:n,child:Text('$n'))],onChanged:(v){if(v!=null)change((){first=v;if(last<first)last=first;});}),
        AppFilterField<int>(label:'Hasta capítulo',value:last,options:[for(final n in chapters.where((n)=>n>=first))DropdownMenuItem(value:n,child:Text('$n'))],onChanged:(v){if(v!=null)change(()=>last=v);}),
      ]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Crear plan'))])));
      if(ok==true&&mounted&&ref.read(faithModuleEnabledProvider)){await ref.read(studyPlanEnrollmentsProvider.notifier).enroll(StudyPlanCatalog.customId(book,first,last));}
    }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo crear el recorrido.')));}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  @override Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final enabled=ref.watch(faithModuleEnabledProvider);
    if(!enabled)return Scaffold(appBar:AppBar(title:const Text('Contenido de fe')),body:const Center(child:Text('El contenido de fe está desactivado.')));
    final enrollments=ref.watch(studyPlanEnrollmentsProvider);
    final customIds=enrollments.map((e)=>e.planId).where((id)=>id.startsWith('custom:')).toSet();
    final plans=[...StudyPlanCatalog.plans,...customIds.map(StudyPlanCatalog.byId).whereType<StudyPlanDefinition>()];
    final bibleReady=ref.watch(bibleInitProvider).isReady;
    void go(Widget page)=>Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>page));
    return Scaffold(appBar:AppBar(title:const Text('Mi camino de fe')),body:ListView(
      padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
        ActionNavigationGroup(children:[
          ActionNavigationTile(icon:Icons.menu_book_outlined,title:'Leer la Biblia',compact:true,onTap:()=>go(const BibleReaderPage())),
          ActionNavigationTile(icon:Icons.explore_outlined,title:'Guía de la Biblia',compact:true,onTap:()=>go(const BibleStudyGuidePage())),
          ActionNavigationTile(icon:Icons.edit_note,title:'Peticiones y notas de fe',compact:true,onTap:()=>go(const PrivateJournalPage(faithOnly:true))),
          ActionNavigationTile(icon:Icons.bookmarks_outlined,title:'Mis reflexiones',compact:true,onTap:()=>go(const ReflectionHistoryPage())),
        ]),
        SizedBox(height:ui.sectionGap),
        const SectionHeading(title:'Estudios bíblicos'),
        SizedBox(height:ui.itemGap),
        OutlinedButton.icon(onPressed:_busy||!bibleReady?null:_customPlan,icon:const Icon(Icons.add),label:const Text('Crear recorrido de lectura')),
        SizedBox(height:ui.itemGap),
        for(final plan in plans)...[
          Builder(builder:(context){
            final current=enrollments.where((e)=>e.planId==plan.id&&!e.isComplete(plan.steps.length)).firstOrNull;
            final finished=enrollments.any((e)=>e.planId==plan.id&&e.isComplete(plan.steps.length));
            return PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              if(plan.id.endsWith('_v1'))Text(plan.id=='first_steps_with_god_v1'?'Empieza aquí · Borrador editorial':'Borrador editorial',style:AppTypography.labelMedium.copyWith(color:AppColors.of(context).primary)),
              Text(plan.title,style:AppTypography.headlineSmall),
              Text(plan.description,style:AppTypography.bodyMedium),
              SizedBox(height:ui.itemGap),
              Text('${current?.completedStepIndices.where((i)=>i<plan.steps.length).length??(finished?plan.steps.length:0)}/${plan.steps.length} sesiones',style:AppTypography.labelMedium),
              if(current!=null)LinearProgressIndicator(value:current.completedStepIndices.where((i)=>i<plan.steps.length).length/plan.steps.length),
              SizedBox(height:ui.itemGap),
              FilledButton(onPressed:_busy?null:()=>_open(plan,current),child:Text(current!=null?current.paused?'Reanudar':'Continuar':finished?'Volver a estudiar':'Comenzar estudio')),
              if(current!=null&&!current.paused)TextButton(onPressed:_busy?null:()=>ref.read(studyPlanEnrollmentsProvider.notifier).setPaused(current.id,true),child:const Text('Pausar plan')),
            ]));
          }),
          SizedBox(height:ui.itemGap),
        ],
      ],
    ));
  }
}

class FaithStudySessionPage extends ConsumerStatefulWidget{
  final String enrollmentId;final StudyPlanDefinition plan;final int stepIndex;
  const FaithStudySessionPage({super.key,required this.enrollmentId,required this.plan,required this.stepIndex});
  @override ConsumerState<FaithStudySessionPage> createState()=>_FaithStudySessionPageState();
}
class _FaithStudySessionPageState extends ConsumerState<FaithStudySessionPage> with WidgetsBindingObserver{
  final _watch=Stopwatch();
  int _priorSeconds=0;
  Timer? _checkpoint;
  late final StudyPlanRepository _repository;
  int get _seconds=>(_priorSeconds+_watch.elapsed.inSeconds).clamp(0,86400).toInt();
  final _note=TextEditingController();
  late final ExternalStudySessionNotifier _lease;
  late final String _id;
  bool _owns=false,_read=false,_busy=false,_completed=false;
  String? _habit;
  @override void initState(){
    super.initState();WidgetsBinding.instance.addObserver(this);
    _id='faith-study:${widget.enrollmentId}:${widget.stepIndex}';
    _lease=ref.read(externalStudySessionProvider.notifier);
    _repository=ref.read(studyPlanRepositoryProvider);
    final draft=_repository.loadDraft(widget.enrollmentId,widget.stepIndex);
    _priorSeconds=draft.seconds;_read=draft.read;_habit=draft.habitId;
    _checkpoint=Timer.periodic(const Duration(seconds:5),(_){if(mounted&&_watch.isRunning&&!_busy){unawaited(_persistDraft());setState((){});}});
  }
  Future<void> _persistDraft()async{try{await _repository.saveDraft(widget.enrollmentId,widget.stepIndex,seconds:_seconds,read:_read,habitId:_habit);}catch(_){}}

  @override void didChangeAppLifecycleState(AppLifecycleState state){if(state!=AppLifecycleState.resumed&&_watch.isRunning){_watch.stop();unawaited(_persistDraft());if(mounted)setState((){});}}
  @override void dispose(){
    WidgetsBinding.instance.removeObserver(this);_checkpoint?.cancel();_watch.stop();_note.dispose();
    if(!_completed)unawaited(_persistDraft());
    if(_owns)Future.microtask(()=>_lease.release(_id));
    super.dispose();
  }
  void _message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  void _toggle(){
    if(_busy)return;
    if(_watch.isRunning){_watch.stop();unawaited(_persistDraft());setState((){});return;}
    if(!_lease.acquire(_id)){_message('Finaliza la sesión activa antes de empezar.');return;}
    _owns=true;_watch.start();setState((){});
  }
  Future<void> _finish()async{
    if(_busy||!_read||!ref.read(faithModuleEnabledProvider))return;
    setState(()=>_busy=true);_watch.stop();
    try{
      final step=widget.plan.steps[widget.stepIndex];
      if(_note.text.trim().isNotEmpty)await PrivateJournalRepository().put(_note.text,kind:'Estudio bíblico · ${step.reference}',id:_id);
      if(!mounted||!ref.read(faithModuleEnabledProvider))return;
      final now=DateTime.now();
      final minutes=_seconds~/60;
      if(_habit!=null&&minutes>0){
        final state=ref.read(habitTasksProvider);
        final target=state.tasks.where((t)=>t.id==_habit&&t.faithSpecific&&t.source!=HabitTaskSource.coach).firstOrNull;
        if(target!=null&&HabitIntegrityPolicy.pending(target,state.completions,now))await ref.read(habitTasksProvider.notifier).completeTask(taskId:target.id,minutesSpent:minutes,completionId:_id);
      }
      if(!mounted||!ref.read(faithModuleEnabledProvider))return;
      await ref.read(studyPlanEnrollmentsProvider.notifier).completeStep(widget.enrollmentId,widget.stepIndex);
      _completed=true;
      if(_owns){_lease.release(_id);_owns=false;}
      if(mounted)Navigator.pop(context);
    }catch(_){_message('No se pudo guardar el estudio. Puedes reintentar.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  @override Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final enabled=ref.watch(faithModuleEnabledProvider);
    ref.listen(faithModuleEnabledProvider,(previous,next){if(!next){_watch.stop();unawaited(_persistDraft());if(_owns){_lease.release(_id);_owns=false;}}});
    if(!enabled)return Scaffold(appBar:AppBar(title:const Text('Contenido de fe')),body:const Center(child:Text('Contenido desactivado.')));
    final step=widget.plan.steps[widget.stepIndex];
    final init=ref.watch(bibleInitProvider);
    final passage=ref.watch(studyPassageProvider(step.reference));
    final state=ref.watch(habitTasksProvider);
    final now=DateTime.now();
    final candidates=state.tasks.where((t)=>t.faithSpecific&&t.source!=HabitTaskSource.coach&&t.targetMinutes>0&&HabitIntegrityPolicy.pending(t,state.completions,now)).toList();
    final ready=init.isReady&&passage.hasValue&&!passage.isLoading&&!passage.hasError&&passage.value?.isNotEmpty==true;
    return Scaffold(appBar:AppBar(title:Text(widget.plan.title)),body:ListView(
      padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
        Text('Sesión ${widget.stepIndex+1} de ${widget.plan.steps.length}',style:AppTypography.labelMedium),
        Text(step.title,style:AppTypography.headlineMedium),
        SizedBox(height:ui.itemGap),
        PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(step.reference,style:AppTypography.headlineSmall),
          const Text('Reina-Valera 1909',style:TextStyle(fontStyle:FontStyle.italic)),
          if(!init.isReady)TextButton(onPressed:init.status==BibleDbStatus.loading?null:()=>ref.read(bibleInitProvider.notifier).initialize(),child:Text(init.status==BibleDbStatus.loading?'Preparando Biblia…':'Preparar Biblia'))
          else passage.when(loading:()=>const LinearProgressIndicator(),error:(_,__)=>TextButton(onPressed:()=>ref.invalidate(studyPassageProvider(step.reference)),child:const Text('Reintentar pasaje')),data:(rows)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[for(final verse in rows)Padding(padding:EdgeInsets.only(top:ui.itemGap),child:Text('${verse.verse}  ${verse.text}'))])),
          CheckboxListTile(contentPadding:EdgeInsets.zero,value:_read,onChanged:ready&&!_busy?(v){setState(()=>_read=v??false);unawaited(_persistDraft());}:null,title:const Text('He leído el pasaje')),
        ])),
        SizedBox(height:ui.sectionGap),
        PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const SectionHeading(title:'Comprende y reflexiona'),
          if(step.context.isNotEmpty)...[Text('Explicación de STK Haven · Borrador editorial',style:AppTypography.labelMedium),Text(step.context)],
          SizedBox(height:ui.itemGap),Text(step.question.isEmpty?'¿Qué has comprendido de esta lectura?':step.question),
          SizedBox(height:ui.itemGap),TextField(controller:_note,enabled:!_busy,minLines:3,maxLines:7,decoration:const InputDecoration(labelText:'Nota privada (opcional)')),
          if(step.application.isNotEmpty)...[SizedBox(height:ui.itemGap),Text(step.application)],
        ])),
        SizedBox(height:ui.sectionGap),
        PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          TextButton.icon(onPressed:ready&&!_busy?_toggle:null,icon:Icon(_watch.isRunning?Icons.pause:Icons.play_arrow),label:Text(_watch.isRunning?'Pausar registro de tiempo':_seconds>0?'Continuar registro de tiempo':'Registrar tiempo de estudio')),
          if(candidates.isNotEmpty)AppFilterField<String>(label:'Vincular tiempo a hábito',value:candidates.any((t)=>t.id==_habit)?_habit:'',options:[const DropdownMenuItem(value:'',child:Text('Sin vincular')),for(final t in candidates)DropdownMenuItem(value:t.id,child:Text(t.title))],onChanged:_busy?null:(v){setState(()=>_habit=v==''?null:v);unawaited(_persistDraft());}),
          if(_seconds>0)Text('${_seconds~/60} min ${_seconds%60} s registrados'),
          const Text('Solo se registran minutos reales. La oración y las notas son opcionales.'),
        ])),
        SizedBox(height:ui.itemGap),
        FilledButton(onPressed:ready&&_read&&!_busy?_finish:null,child:Text(_busy?'Guardando…':'Finalizar estudio')),
      ],
    ));
  }
}
