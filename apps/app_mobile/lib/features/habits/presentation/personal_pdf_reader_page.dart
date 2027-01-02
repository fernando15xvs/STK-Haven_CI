import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/features/habits/application/habit_study_timer_provider.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/numeric_duration_dialog.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/domain/models/habit_task.dart';
import 'package:core/features/habits/application/habit_tasks_provider.dart';
import 'package:core/features/habits/application/habit_integrity_policy.dart';
import 'package:uuid/uuid.dart';
import '../data/personal_reading_library.dart';

/// A common offline page reader. Native code renders one bounded page at a
/// time; no file leaves the device. The last visible page is checkpointed.
class PersonalPdfReaderPage extends ConsumerStatefulWidget {
  final PersonalReadingDocument document;
  final PersonalReadingLibraryRepository repository;
  const PersonalPdfReaderPage({super.key,required this.document,required this.repository});
  @override
  ConsumerState<PersonalPdfReaderPage> createState()=>_PersonalPdfReaderPageState();
}
class _PersonalPdfReaderPageState extends ConsumerState<PersonalPdfReaderPage> with WidgetsBindingObserver {
  static const _channel=MethodChannel('stk_haven/pdf_reader');
  late PersonalReadingDocument _doc;
  final _watch=Stopwatch();
  String _session=const Uuid().v4();
  DateTime _started=DateTime.now();
  late int _first;
  int _priorSeconds=0,_priorPages=0;
  bool _hasStarted=false;
  int get _seconds=>(_priorSeconds+_watch.elapsed.inSeconds).clamp(0,86400).toInt();
  Uint8List? _bytes;
  Timer? _ticker;
  bool _busy=false;
  bool _tracking=false;
  bool _linked=false;
  bool _immersive=false;
  bool _ownsLease=false;
  bool _linking=false;
  bool _closing=false;
  bool _allowPop=false;
  final _transform=TransformationController();
  double _drag=0;
  late final ExternalStudySessionNotifier _lease;
  String? _error;
  @override
  void initState(){
    super.initState();_doc=widget.document;_first=_doc.currentPage;
    final prior=_doc.sessions.where((s)=>s.open&&s.id.isNotEmpty&&s.seconds>0).lastOrNull;
    if(prior!=null){_session=prior.id;_started=prior.startedAt;_priorSeconds=prior.seconds;_priorPages=prior.pagesAdvanced;_hasStarted=true;}
    _lease=ref.read(externalStudySessionProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
    _ticker=Timer.periodic(const Duration(seconds:1),(_){if(_tracking&&mounted){setState((){});if(_seconds%15==0)unawaited(_save().then<void>((_){}));}});
    WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&!_doc.physical)unawaited(_load(_doc.currentPage));});
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state!=AppLifecycleState.resumed&&_tracking){
      _watch.stop();_tracking=false;
      unawaited(_save().then<void>((_){}));
      if(mounted)setState((){});
    }
  }
  @override
  void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();_transform.dispose();_watch.stop();if(_ownsLease){final id=_session;Future.microtask(()=>_lease.release(id));}if(!_allowPop)unawaited(_save().then<void>((_){}));super.dispose();
  }
  Future<bool> _save()async{
    try{
      if(_linked){await widget.repository.updateProgress(_doc,currentPage:_doc.currentPage,totalPages:_doc.totalPages);return true;}
      await widget.repository.checkpoint(_doc.id,page:_doc.currentPage,totalPages:_doc.totalPages,
        session:ReadingSession(id:_session,startedAt:_started,seconds:_seconds,
          pagesAdvanced:_hasStarted?_priorPages+(_doc.currentPage-_first).clamp(0,1000000).toInt():0,open:_hasStarted&&!_closing&&!_allowPop));
      return true;
    }catch(_){if(mounted)setState(()=>_error='No se pudo guardar el progreso.');return false;}
  }
  Future<void> _load(int page)async{
    if(_busy)return;
    setState((){_busy=true;_error=null;});
    try{
      if(_doc.physical){
        _doc=_doc.copyWith(currentPage:page.clamp(1,_doc.totalPages).toInt());
      }else{
        final result=await _channel.invokeMapMethod<String,dynamic>('renderPage',{'path':_doc.localPath,'page':page,'highlightTerms':_doc.highlights[page]??const <String>[]});
        if(result==null||result['bytes'] is! Uint8List)throw StateError('PDF no disponible');
        if(!mounted)return;
        _bytes=result['bytes'] as Uint8List;
        _transform.value=Matrix4.identity();
        _doc=_doc.copyWith(currentPage:(result['currentPage'] as num).toInt(),totalPages:(result['totalPages'] as num).toInt());
      }
      await _save();
    }catch(_){if(mounted)setState(()=>_error='No se pudo abrir esta página. Comprueba el archivo.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _linkHabit({bool automatic=false})async{
    if(_linking||_linked||_seconds<60)return;
    _linking=true;
    try{
    final notifier=ref.read(habitTasksProvider.notifier);
    final now=DateTime.now();
    final state=ref.read(habitTasksProvider);
    final candidates=state.tasks.where((t)=>!t.faithSpecific&&t.source!=HabitTaskSource.coach&&(t.type==HabitTaskType.readingTimer||t.type==HabitTaskType.studySession)&&HabitIntegrityPolicy.pending(t,state.completions,now)).toList();
    if(candidates.isEmpty){if(automatic)return;if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No tienes un hábito de lectura pendiente.')));return;}
    final linked=candidates.where((t)=>t.id==_doc.linkedHabitId).firstOrNull;
    if(automatic&&linked==null)return;
    final id=linked?.id??await showDialog<String>(context:context,builder:(ctx)=>SimpleDialog(title:const Text('Vincular a un hábito de lectura'),children:[
      for(final task in candidates)SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,task.id),child:Text(task.title)),
      SimpleDialogOption(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
    ]));
    if(id==null||!mounted)return;
    try{
      _watch.stop();_tracking=false;if(!await _save())return;
      await notifier.completeTask(taskId:id,minutesSpent:(_seconds~/60),completionId:'reading:$_session');
      _lease.release(_session);_ownsLease=false;
      _linked=true;
      await widget.repository.update(_doc.id,(d)=>d.copyWith(sessions:[for(final s in d.sessions)if(s.id==_session)ReadingSession(id:s.id,startedAt:s.startedAt,seconds:s.seconds,pagesAdvanced:s.pagesAdvanced)else s]));
      if(mounted)setState((){});
    }catch(_){if(mounted)setState(()=>_error='No se pudo vincular el hábito.');}
    }finally{_linking=false;if(mounted)setState((){});}
  }
  Future<void> _manualReading()async{
    final minutes=await NumericDurationDialog.show(context,title:'Registrar lectura anterior',label:'Minutos reales',helper:'Entre 1 y 1440 minutos',maxSeconds:1440,unitLabel:'minutos',actionLabel:'Registrar');
    if(minutes==null||!mounted)return;
    await widget.repository.update(_doc.id,(d)=>d.copyWith(lastReadAt:DateTime.now(),sessions:[...d.sessions,
      ReadingSession(id:const Uuid().v4(),startedAt:DateTime.now(),seconds:minutes*60,pagesAdvanced:0)]));
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Lectura registrada.')));
  }
  Future<void> _searchText()async{
    final controller=TextEditingController();
    final query=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Buscar en PDF'),
      content:TextField(controller:controller,textInputAction:TextInputAction.search,onSubmitted:(value)=>Navigator.pop(ctx,value.trim()),decoration:const InputDecoration(hintText:'Palabra o frase')),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,controller.text.trim()),child:const Text('Buscar'))]));
    controller.dispose();if(query==null||query.isEmpty||!mounted)return;
    setState(()=>_busy=true);
    try{
      final pages=await _channel.invokeListMethod<int>('searchText',{'path':_doc.localPath,'query':query});
      if(!mounted)return;
      setState(()=>_busy=false);
      final page=await BottomActionSheet.open<int>(context: context, showClose: true, builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:[
        const ListTile(title:Text('Resultados de búsqueda')),
        if(pages==null||pages.isEmpty)const ListTile(title:Text('Sin coincidencias en texto extraíble')),
        for(final page in pages??const <int>[])ListTile(title:Text('Página $page'),onTap:()=>Navigator.pop(ctx,page)),
      ])));
      if(page!=null&&mounted){
        await _load(page);
        if(!mounted||_error!=null)return;
        final mark=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Resaltar coincidencias'),
          content:Text('¿Resaltar "$query" en esta página?'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('No')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Resaltar'))]));
        if(mark==true&&mounted){
          final next=await widget.repository.update(_doc.id,(d)=>d.copyWith(highlights:{...d.highlights,page:[...{...?d.highlights[page],query}]}));
          if(next!=null&&mounted){_doc=next;await _load(page);}
        }
      }
    }on PlatformException catch(e){if(mounted)setState(()=>_error=e.code=='pdf_search_unavailable'?'La búsqueda de texto no está disponible en esta versión de Android o en este PDF.':'No se pudo buscar en el archivo.');}
    catch(_){if(mounted)setState(()=>_error='No se pudo buscar en el archivo.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _jump()async{
    final page=await NumericDurationDialog.show(context,title:'Ir a página',label:'Número de página',helper:'Entre 1 y ${_doc.totalPages}',maxSeconds:_doc.totalPages,unitLabel:'páginas',initialSeconds:_doc.currentPage,actionLabel:'Ir');
    if(page!=null&&mounted)await _load(page);
  }
  Future<void> _bookmark()async{
    final page=_doc.currentPage;
    final next=await widget.repository.update(_doc.id,(d){
      final marks={...d.bookmarks};
      if(!marks.add(page))marks.remove(page);
      return d.copyWith(bookmarks:marks);
    });
    if(next!=null&&mounted)setState(()=>_doc=next);
  }
  Future<void> _note()async{
    final page=_doc.currentPage;
    final controller=TextEditingController(text:_doc.pageNotes[page]??'');
    final text=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
      scrollable:true,title:Text('Nota · página $page'),content:TextField(controller:controller,minLines:3,maxLines:7,keyboardType:TextInputType.multiline,textInputAction:TextInputAction.newline),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,controller.text.trim()),child:const Text('Guardar'))]));
    controller.dispose();
    if(text==null||!mounted)return;
    final next=await widget.repository.update(_doc.id,(d){
      final notes={...d.pageNotes};
      if(text.isEmpty){notes.remove(page);}else{notes[page]=text;}
      return d.copyWith(pageNotes:notes);
    });
    if(next!=null&&mounted)setState(()=>_doc=next);
  }
  Future<void> _marks()async{
    final pages=_doc.bookmarks.toList()..sort();
    final page=await BottomActionSheet.open<int>(context: context, showClose: true, builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:[
      const ListTile(title:Text('Marcadores')),
      if(pages.isEmpty)const ListTile(title:Text('Todavía no hay marcadores')),
      for(final p in pages)ListTile(title:Text('Página $p'),onTap:()=>Navigator.pop(ctx,p)),
    ])));
    if(page!=null&&mounted)await _load(page);
  }
  Future<void> _close()async{
    if(_closing||_linking||_busy)return;
    setState(()=>_closing=true);
    _watch.stop();_tracking=false;
    try{
      if(!await _save())return;
      if(_doc.linkedHabitId!=null&&!_linked)await _linkHabit(automatic:true);
      if(!mounted)return;
      setState(()=>_allowPop=true);
      WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)Navigator.pop(context);});
    }finally{if(mounted)setState(()=>_closing=false);}
  }
  Future<void> _continuous()async{
    if(_busy||_closing||_doc.totalPages<1)return;
    var page=_doc.currentPage;
    await Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>_ContinuousPdfPage(document:_doc,onPageChanged:(next){
      page=next;
      _doc=_doc.copyWith(currentPage:next);
      unawaited(_save());
    })));
    if(mounted)await _load(page);
  }
  Future<void> _thumbnails()async{
    final page=await BottomActionSheet.open<int>(context:context,showClose:true,builder:(ctx)=>SizedBox(height:MediaQuery.sizeOf(ctx).height*.55,child:Column(children:[
      Padding(padding:AppUiTokens.of(ctx).compactCardInsets,child:Text('Páginas',style:AppTypography.headlineSmall)),
      Expanded(child:GridView.builder(padding:AppUiTokens.of(ctx).pageInsets(),gridDelegate:const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent:126,mainAxisSpacing:8,crossAxisSpacing:8,childAspectRatio:.66),itemCount:_doc.totalPages,itemBuilder:(ctx,i)=>_PdfThumbnail(path:_doc.localPath,page:i+1,current:i+1==_doc.currentPage,onTap:()=>Navigator.pop(ctx,i+1))))
    ])));
    if(page!=null&&mounted)await _load(page);
  }
  Future<void> _linkHistory(ReadingSession session)async{
    if(_linking||session.seconds<60)return;
    _linking=true;
    try{
      final state=ref.read(habitTasksProvider);
      final key='reading:${session.id}';
      if(state.completions.any((r)=>r.id==key))return;
      final when=session.startedAt.isAfter(DateTime.now())?DateTime.now():session.startedAt;
      final candidates=state.tasks.where((t)=>!t.faithSpecific&&t.source!=HabitTaskSource.coach&&t.targetMinutes>0&&(t.type==HabitTaskType.readingTimer||t.type==HabitTaskType.studySession)&&HabitIntegrityPolicy.pending(t,state.completions,when)).toList();
      if(candidates.isEmpty){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No hay un hábito elegible para esa fecha.')));return;}
      final id=await showDialog<String>(context:context,builder:(ctx)=>SimpleDialog(title:const Text('Vincular lectura registrada'),children:[for(final task in candidates)SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,task.id),child:Text(task.title)),SimpleDialogOption(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar'))]));
      if(id==null||!mounted)return;
      await ref.read(habitTasksProvider.notifier).completeTask(taskId:id,completedAt:when,minutesSpent:session.seconds~/60,completionId:key);
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Lectura vinculada.')));
    }catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo vincular la lectura.')));}
    finally{_linking=false;}
  }
  Future<void> _history()async{
    if(!await _save()||!mounted)return;
    final docs=await widget.repository.load();if(!mounted)return;
    final sessions=(docs.where((d)=>d.id==_doc.id).firstOrNull?.sessions??const <ReadingSession>[]).toList()..sort((a,b)=>b.startedAt.compareTo(a.startedAt));
    await Navigator.of(context).push<void>(MaterialPageRoute(builder:(ctx)=>Scaffold(appBar:AppBar(title:const Text('Historial de lectura')),body:ListView(padding:SecondaryScreenInsets.scrollPadding(ctx,AppUiTokens.of(ctx).pageInsets()),children:[
      if(sessions.isEmpty)const ListTile(title:Text('Aún no tienes sesiones registradas')),
      for(final session in sessions)PremiumCard(child:ListTile(contentPadding:EdgeInsets.zero,title:Text('${session.seconds~/60} min · ${session.pagesAdvanced} páginas avanzadas'),subtitle:Text('${session.startedAt.toLocal().day}/${session.startedAt.toLocal().month}/${session.startedAt.toLocal().year}'),trailing:Consumer(builder:(ctx,ref,_)=>ref.watch(habitTasksProvider).completions.any((r)=>r.id=='reading:${session.id}')?const Icon(Icons.check_circle_outline):IconButton(tooltip:'Vincular a hábito',icon:const Icon(Icons.link),onPressed:session.seconds<60||session.id==_session?null:()=>_linkHistory(session)))))
    ]))));
  }
  void _toggle(){
    if(_linking||_closing)return;
    if(_linked){_session=const Uuid().v4();_started=DateTime.now();_first=_doc.currentPage;_watch.reset();_priorSeconds=0;_priorPages=0;_hasStarted=false;_linked=false;}
    if(!_hasStarted){_started=DateTime.now();_first=_doc.currentPage;}
    if(!_tracking&&!_lease.acquire(_session)){setState(()=>_error='Finaliza primero la sesión activa.');return;}
    if(!_tracking)_ownsLease=true;
    setState((){
      _tracking=!_tracking;
      if(_tracking){_hasStarted=true;_watch.start();}else{_watch.stop();}
    });
    if(!_tracking)unawaited(_save().then<void>((ok)async{if(ok&&mounted&&_doc.linkedHabitId!=null)await _linkHabit(automatic:true);}));
  }
  @override
  Widget build(BuildContext context)=>PopScope(canPop:_allowPop,onPopInvokedWithResult:(didPop,_) {if(!didPop)unawaited(_close());},child:Scaffold(
    appBar:_immersive?null:AppBar(title:Text(_doc.title,overflow:TextOverflow.ellipsis),actions:[
      if(!_doc.physical)IconButton(tooltip:'Buscar texto',onPressed:_busy?null:_searchText,icon:const Icon(Icons.search)),
      if(!_doc.physical)IconButton(tooltip:'Lectura continua',onPressed:_busy||_doc.totalPages<1?null:_continuous,icon:const Icon(Icons.view_stream_outlined)),
      if(!_doc.physical)IconButton(tooltip:'Miniaturas',onPressed:_busy||_doc.totalPages<1?null:_thumbnails,icon:const Icon(Icons.grid_view)),
      IconButton(tooltip:'Historial de lectura',onPressed:_busy||_tracking?null:_history,icon:const Icon(Icons.history)),
      IconButton(tooltip:'Marcadores',onPressed:_busy?null:_marks,icon:const Icon(Icons.bookmarks_outlined)),
      if((_doc.highlights[_doc.currentPage]??const <String>[]).isNotEmpty)IconButton(tooltip:'Quitar resaltados de página',icon:const Icon(Icons.format_color_reset),onPressed:_busy?null:()async{
        final page=_doc.currentPage;final next=await widget.repository.update(_doc.id,(d)=>d.copyWith(highlights:{...d.highlights}..remove(page)));
        if(next!=null&&mounted){_doc=next;await _load(page);}
      }),
      IconButton(tooltip:'Marcar página',onPressed:_busy?null:_bookmark,
        icon:Icon(_doc.bookmarks.contains(_doc.currentPage)?Icons.bookmark:Icons.bookmark_border)),
    ]),
    body:Column(children:[
      if(_error!=null)Padding(padding:const EdgeInsets.all(12),child:Text(_error!,style:TextStyle(color:Theme.of(context).colorScheme.error))),
      Expanded(child:Center(child:_busy?const CircularProgressIndicator():_doc.physical?
        Column(mainAxisSize:MainAxisSize.min,children:[
          const Icon(Icons.menu_book_outlined,size:72),const SizedBox(height:16),
          Text('Libro físico',style:Theme.of(context).textTheme.titleLarge),
          Text('Página ${_doc.currentPage} de ${_doc.totalPages}'),
          TextButton(onPressed:_jump,child:const Text('Actualizar página')),
          TextButton(onPressed:_tracking?null:_manualReading,child:const Text('Registrar minutos manualmente')),
        ]):_bytes==null?TextButton(onPressed:()=>_load(_doc.currentPage),child:const Text('Reintentar')):
        GestureDetector(onDoubleTap:()=>setState(()=>_immersive=!_immersive),child:InteractiveViewer(transformationController:_transform,key:ValueKey(_doc.currentPage),minScale:1,maxScale:5,onInteractionStart:(_)=>_drag=0,onInteractionUpdate:(details){if(_transform.value.getMaxScaleOnAxis()<=1.01&&details.pointerCount==1)_drag+=details.focalPointDelta.dx;},onInteractionEnd:(_){if(_transform.value.getMaxScaleOnAxis()<=1.01&&_drag.abs()>70){final next=_doc.currentPage+(_drag<0?1:-1);if(next>=1&&next<=_doc.totalPages)unawaited(_load(next));}},child:Image.memory(_bytes!,fit:BoxFit.contain))))),
      SafeArea(top:false,child:Padding(padding:AppUiTokens.of(context).compactCardInsets,child:Column(mainAxisSize:MainAxisSize.min,children:[
        Row(children:[
          IconButton(tooltip:'Página anterior',onPressed:_busy||_doc.currentPage<=1?null:()=>_load(_doc.currentPage-1),icon:const Icon(Icons.chevron_left)),
          Expanded(child:TextButton(onPressed:_busy||_doc.totalPages==0?null:_jump,child:Text('${_doc.currentPage} / ${_doc.totalPages}'))),
          IconButton(tooltip:'Página siguiente',onPressed:_busy||_doc.currentPage>=_doc.totalPages?null:()=>_load(_doc.currentPage+1),icon:const Icon(Icons.chevron_right)),
          if(!_immersive)IconButton(tooltip:'Nota de página',onPressed:_note,icon:const Icon(Icons.edit_note)),
          IconButton(tooltip:_immersive?'Mostrar controles':'Pantalla completa',onPressed:()=>setState(()=>_immersive=!_immersive),icon:Icon(_immersive?Icons.fullscreen_exit:Icons.fullscreen)),
        ]),
        if(!_immersive||_tracking)TextButton.icon(onPressed:_busy||_linking||_closing||(!_doc.physical&&_bytes==null)?null:_toggle,icon:Icon(_tracking?Icons.pause_circle_outline:Icons.play_circle_outline),
          label:Text(_linked?'Nueva sesión de lectura':_tracking?'${(_seconds~/60).toString().padLeft(2,'0')}:${(_seconds%60).toString().padLeft(2,'0')} · Pausar':_seconds>0?'Continuar lectura registrada':'Registrar tiempo de lectura')),
        if(!_immersive&&!_tracking&&_seconds>=60&&!_linked)TextButton(onPressed:_linkHabit,child:const Text('Vincular tiempo a un hábito de lectura')),
        if(!_immersive&&_doc.totalPages>0&&_doc.currentPage==_doc.totalPages)
          TextButton(onPressed:()async{
            if(!await _save()||!mounted)return;
            await widget.repository.update(_doc.id,(d)=>d.copyWith(finished:true));
            if(mounted)await _close();
          },child:const Text('Marcar libro terminado')),
      ]))),
    ]),
  ));
}

class _PdfThumbnail extends StatefulWidget{
  final String path;final int page;final bool current;final VoidCallback onTap;
  const _PdfThumbnail({required this.path,required this.page,required this.current,required this.onTap});
  @override State<_PdfThumbnail> createState()=>_PdfThumbnailState();
}
class _PdfThumbnailState extends State<_PdfThumbnail>{
  late final Future<Uint8List?> _image=_load();
  Future<Uint8List?> _load()async{try{final result=await const MethodChannel('stk_haven/pdf_reader').invokeMapMethod<String,dynamic>('renderPage',{'path':widget.path,'page':widget.page,'thumbnail':true});return result?['bytes'] as Uint8List?;}catch(_){return null;}}
  @override Widget build(BuildContext context)=>PremiumCard(padding:const EdgeInsets.all(4),backgroundColor:widget.current?AppColors.of(context).primaryFaded:null,borderColor:widget.current?Theme.of(context).colorScheme.primary:null,onTap:widget.onTap,child:Column(children:[Expanded(child:FutureBuilder<Uint8List?>(future:_image,builder:(_,snap)=>snap.data==null?const Icon(Icons.picture_as_pdf_outlined):Image.memory(snap.data!,fit:BoxFit.contain))),Text('${widget.page}')]));
}

class _ContinuousPdfPage extends StatefulWidget{
  final PersonalReadingDocument document;
  final ValueChanged<int> onPageChanged;
  const _ContinuousPdfPage({required this.document,required this.onPageChanged});
  @override State<_ContinuousPdfPage> createState()=>_ContinuousPdfPageState();
}
class _ContinuousPdfPageState extends State<_ContinuousPdfPage>{
  ScrollController? _scroll;
  late int _page=widget.document.currentPage;
  double _extent=0;
  void _onScroll(){
    final scroll=_scroll;
    if(scroll==null||!scroll.hasClients||_extent<=0)return;
    final page=(scroll.offset/_extent).round().clamp(0,widget.document.totalPages-1).toInt()+1;
    if(page!=_page&&mounted){setState(()=>_page=page);widget.onPageChanged(page);}
  }
  @override void dispose(){_scroll?.removeListener(_onScroll);_scroll?.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text('$_page / ${widget.document.totalPages}')),body:LayoutBuilder(builder:(ctx,bounds){
    final extent=(bounds.maxHeight*.88).clamp(220.0,1000.0).toDouble();
    if(_scroll==null){_extent=extent;_scroll=ScrollController(initialScrollOffset:(_page-1)*extent)..addListener(_onScroll);}
    return ListView.builder(controller:_scroll,itemExtent:_extent,cacheExtent:0,itemCount:widget.document.totalPages,itemBuilder:(ctx,i)=>_ContinuousPdfImage(key:ValueKey(i),document:widget.document,page:i+1));
  }));
}
class _ContinuousPdfImage extends StatefulWidget{
  final PersonalReadingDocument document;final int page;
  const _ContinuousPdfImage({super.key,required this.document,required this.page});
  @override State<_ContinuousPdfImage> createState()=>_ContinuousPdfImageState();
}
class _ContinuousPdfImageState extends State<_ContinuousPdfImage>{
  late Future<Uint8List?> _image=_load();
  Future<Uint8List?> _load()async{try{final data=await const MethodChannel('stk_haven/pdf_reader').invokeMapMethod<String,dynamic>('renderPage',{'path':widget.document.localPath,'page':widget.page,'highlightTerms':widget.document.highlights[widget.page]??const <String>[]});return data?['bytes'] as Uint8List?;}catch(_){return null;}}
  @override Widget build(BuildContext context)=>Padding(padding:EdgeInsets.only(bottom:AppUiTokens.of(context).itemGap),child:Column(children:[
    Expanded(child:FutureBuilder<Uint8List?>(future:_image,builder:(ctx,snapshot)=>snapshot.connectionState!=ConnectionState.done?const Center(child:CircularProgressIndicator()):snapshot.data==null?Center(child:TextButton(onPressed:()=>setState(()=>_image=_load()),child:const Text('Reintentar página'))):Image.memory(snapshot.data!,fit:BoxFit.contain))),
    Text('Página ${widget.page}',style:AppTypography.labelSmall),
  ]));
}
