import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/features/faith/application/bible_init_provider.dart';
import 'package:gym_tracker/core/theme/components/app_search_field.dart';
import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/theme/components/app_menu_label.dart';
import 'package:gym_tracker/core/theme/components/section_heading.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import '../data/private_journal_repository.dart';

class PrivateJournalPage extends ConsumerStatefulWidget{
  final bool faithOnly;
  const PrivateJournalPage({super.key,this.faithOnly=false});
  @override ConsumerState<PrivateJournalPage> createState()=>_PrivateJournalPageState();
}
class _PrivateJournalPageState extends ConsumerState<PrivateJournalPage> with WidgetsBindingObserver{
  final _repo=PrivateJournalRepository();
  final _search=TextEditingController(),_title=TextEditingController(),_text=TextEditingController(),_tags=TextEditingController();
  List<PrivateJournalEntry> _rows=[];
  bool _isFaith(PrivateJournalEntry e)=>e.kind.startsWith('Estudio bíblico')||e.kind=='Oración'||e.kind=='Lectura bíblica';
  List<PrivateJournalEntry> get _visible=>_rows.where((e)=>widget.faithOnly?_isFaith(e):!_isFaith(e)||ref.read(faithModuleEnabledProvider)).toList();
  bool _loading=true,_locked=true,_requiresAuth=false,_authenticating=false,_editing=false,_busy=false,_pinned=false;
  PrivateJournalEntry? _original;
  String? _error;
  int _accessGeneration=0;
  static const _lockKey='stk_private_journal_lock_v1';
  static const _authChannel=MethodChannel('stk_haven/private_journal');
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);_initialize();}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);_search.dispose();_title.dispose();_text.dispose();_tags.dispose();super.dispose();}
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if((state==AppLifecycleState.inactive||state==AppLifecycleState.paused||state==AppLifecycleState.hidden)&&_requiresAuth&&!_authenticating&&mounted){
      FocusManager.instance.primaryFocus?.unfocus();
      setState((){_accessGeneration++;_locked=true;_rows=[];_search.clear();});
    }
  }
  void _message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  Future<void> _initialize()async{
    try{final prefs=await SharedPreferences.getInstance();if(!mounted)return;
      setState((){_requiresAuth=prefs.getBool(_lockKey)??false;_locked=_requiresAuth;_loading=false;_error=null;});
      if(!_locked)await _reload();
    }catch(_){if(mounted)setState((){_loading=false;_locked=true;_error='No se pudo comprobar la protección del diario.';});}
  }
  Future<bool> _authenticate()async{
    if(_authenticating)return false;
    _authenticating=true;
    try{return await _authChannel.invokeMethod<bool>('authenticate')==true;}
    catch(_){return false;}finally{_authenticating=false;}
  }
  Future<void> _unlock()async{
    if(!await _authenticate()||!mounted){_message('No se pudo autenticar. Comprueba el bloqueo del dispositivo.');return;}
    setState(()=>_locked=false);await _reload();
  }
  Future<void> _toggleLock()async{
    if(_busy||!await _authenticate()){_message('No se pudo autenticar.');return;}
    final prefs=await SharedPreferences.getInstance();
    final next=!_requiresAuth;
    if(!await prefs.setBool(_lockKey,next)||!mounted)return;
    setState(()=>_requiresAuth=next);
  }
  Future<void> _reload()async{
    final generation=_accessGeneration;
    try{final rows=await _repo.load();if(mounted&&!_locked&&generation==_accessGeneration)setState((){_rows=rows;_loading=false;_error=null;});}
    catch(_){if(mounted&&generation==_accessGeneration)setState((){_loading=false;_error='No se pudo abrir el diario. Desbloquea tu dispositivo y reintenta.';});}
  }
  void _edit([PrivateJournalEntry? entry]){
    if(_locked||_busy)return;
    setState((){_original=entry;_title.text=entry?.title??'';_text.text=entry?.text??'';_tags.text=entry?.tags.join(', ')??'';_pinned=entry?.pinned??false;_editing=true;});
  }
  bool get _dirty=>_title.text!=(_original?.title??'')||_text.text!=(_original?.text??'')||_tags.text!=(_original?.tags.join(', ')??'')||_pinned!=(_original?.pinned??false);
  void _closeEditor(){
    FocusManager.instance.primaryFocus?.unfocus();
    setState((){_editing=false;_original=null;_title.clear();_text.clear();_tags.clear();_pinned=false;});
  }
  Future<void> _cancel()async{
    if(_busy||_locked)return;
    if(_dirty){
      final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('¿Descartar cambios?'),content:const Text('La nota guardada no cambiará.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Seguir editando')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Descartar'))]));
      if(ok!=true||!mounted||_locked)return;
    }
    _closeEditor();
  }
  Future<void> _save()async{
    if(_busy||_locked||_text.text.trim().isEmpty)return;
    setState(()=>_busy=true);
    try{
      await _repo.put(_text.text,id:_original?.id,kind:_original?.kind??(widget.faithOnly?'Oración':'Nota'),createdAt:_original?.createdAt,title:_title.text,tags:_tags.text.split(','),pinned:_pinned);
      if(!mounted)return;_closeEditor();await _reload();
    }catch(_){_message('No se pudo guardar la nota.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _delete(PrivateJournalEntry entry)async{
    if(_locked||_busy)return;
    final generation=_accessGeneration;
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Eliminar nota'),content:const Text('Esta acción elimina la nota del diario local.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Eliminar'))]));
    if(ok!=true||!mounted||_locked||generation!=_accessGeneration)return;
    try{await _repo.delete(entry.id);await _reload();}catch(_){_message('No se pudo eliminar.');}
  }
  Future<void> _export([PrivateJournalEntry? entry])async{
    if(_locked||_busy)return;
    final generation=_accessGeneration;
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(entry==null?'Exportar diario':'Exportar nota'),content:const Text('El destino elegido puede guardar una copia fuera de STK Haven. Comparte solo si lo deseas.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Compartir copia'))]));
    if(ok!=true||!mounted||_locked||generation!=_accessGeneration)return;
    final box=context.findRenderObject() as RenderBox?;
    try{await SharePlus.instance.share(ShareParams(text:(entry==null?_visible:[entry]).map((e)=>'${e.createdAt.toLocal()} · ${e.kind}\n${e.title}\n${e.text}').join('\n\n'),sharePositionOrigin:box==null?null:box.localToGlobal(Offset.zero)&box.size));}
    catch(_){_message('No se pudo exportar.');}
  }
  String _date(DateTime d){final x=d.toLocal();return '${x.day}/${x.month}/${x.year}';}
  @override Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final faithEnabled=ref.watch(faithModuleEnabledProvider);
    if(widget.faithOnly&&!faithEnabled)return Scaffold(appBar:AppBar(title:const Text('Contenido de fe')),body:const Center(child:Text('Contenido desactivado.')));
    if(_locked)return Scaffold(appBar:AppBar(title:const Text('Diario privado')),body:Center(child:_loading?const CircularProgressIndicator():
      _error!=null?TextButton(onPressed:_initialize,child:const Text('Reintentar comprobación')):FilledButton.icon(onPressed:_unlock,icon:const Icon(Icons.lock_open),label:const Text('Desbloquear diario'))));
    if(_editing)return PopScope(canPop:false,onPopInvokedWithResult:(didPop,_) {if(!didPop)_cancel();},child:Scaffold(
      appBar:AppBar(automaticallyImplyLeading:false,leading:IconButton(onPressed:_busy?null:_cancel,icon:const Icon(Icons.close),tooltip:'Cerrar editor'),title:Text(_original==null?'Nueva nota':'Editar nota')),
      body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
        TextField(controller:_title,enabled:!_busy,maxLength:100,textInputAction:TextInputAction.next,decoration:const InputDecoration(labelText:'Título (opcional)')),
        SizedBox(height:ui.itemGap),TextField(controller:_text,enabled:!_busy,minLines:8,maxLines:20,keyboardType:TextInputType.multiline,textInputAction:TextInputAction.newline,decoration:const InputDecoration(labelText:'Nota')),
        SizedBox(height:ui.itemGap),TextField(controller:_tags,enabled:!_busy,decoration:const InputDecoration(labelText:'Etiquetas (separadas por comas)')),
        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Fijar nota'),value:_pinned,onChanged:_busy?null:(v)=>setState(()=>_pinned=v)),
        SizedBox(height:ui.itemGap),FilledButton(onPressed:_busy?null:_save,child:Text(_busy?'Guardando…':'Guardar nota')),
      ])));
    final query=_search.text.trim().toLowerCase();
    final filtered=_visible.where((e)=>'${e.title} ${e.kind} ${e.text} ${e.tags.join(' ')}'.toLowerCase().contains(query)).toList();
    final groups=<String,List<PrivateJournalEntry>>{};
    for(final entry in filtered){groups.putIfAbsent(entry.pinned?'Fijadas':_date(entry.createdAt),()=>[]).add(entry);}
    return Scaffold(appBar:AppBar(title:const Text('Diario privado'),actions:[
      IconButton(tooltip:_requiresAuth?'Desactivar bloqueo':'Activar bloqueo',onPressed:_toggleLock,icon:Icon(_requiresAuth?Icons.lock:Icons.lock_open)),
      IconButton(tooltip:'Exportar copia',onPressed:_visible.isEmpty?null:()=>_export(),icon:const Icon(Icons.ios_share)),
    ]),body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
      Text('Solo en este dispositivo. No se incluye en las copias generales.',style:AppTypography.bodySmall),
      SizedBox(height:ui.itemGap),
      FilledButton.icon(onPressed:_loading||_error!=null?null:()=>_edit(),icon:const Icon(Icons.add),label:Text(widget.faithOnly?'Nueva petición':'Nueva nota')),
      SizedBox(height:ui.itemGap),AppSearchField(controller:_search,hint:'Buscar notas o etiquetas',onChanged:(_)=>setState((){})),
      if(_loading)const LinearProgressIndicator(),
      if(_error!=null)ListTile(title:Text(_error!),trailing:IconButton(onPressed:_reload,icon:const Icon(Icons.refresh))),
      if(!_loading&&_error==null&&filtered.isEmpty)AppEmptyState(icon:Icons.edit_note,title:_rows.isEmpty?'Tu espacio privado':'Sin resultados',description:_rows.isEmpty?'Escribe tus ideas, reflexiones o notas personales.':'Prueba con otra búsqueda.'),
      for(final group in groups.entries)...[
        SizedBox(height:ui.sectionGap),SectionHeading(title:group.key),SizedBox(height:ui.itemGap),
        for(final entry in group.value)...[
          PremiumCard(padding:ui.compactCardInsets,child:ListTile(contentPadding:EdgeInsets.zero,title:Text(entry.title.isEmpty?entry.kind:entry.title),subtitle:Text('${entry.text}\n${_date(entry.createdAt)}${entry.tags.isEmpty?'':' · ${entry.tags.join(', ')}'}',maxLines:5,overflow:TextOverflow.ellipsis),onTap:()=>_edit(entry),trailing:AppContextMenu<String>(onSelected:(v)async{if(v=='delete')await _delete(entry);if(v=='export')await _export(entry);if(v=='edit')_edit(entry);},itemBuilder:(_)=>const [PopupMenuItem(value:'edit',child:AppMenuLabel(icon:Icons.edit_outlined,label:'Editar')),PopupMenuItem(value:'export',child:AppMenuLabel(icon:Icons.ios_share,label:'Exportar nota')),PopupMenuItem(value:'delete',child:AppMenuLabel(icon:Icons.delete_outline,label:'Eliminar',destructive:true))]))),
          SizedBox(height:ui.itemGap),
        ],
      ],
    ]));
  }
}
