import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
import 'package:core/core/utils/fitness_formatter.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:gym_tracker/core/theme/components/app_date_picker.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:core/features/recovery/application/recovery_history_range.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/layout/keyboard_field_navigation.dart';
import 'recovery_history_filter.dart';
import 'recovery_check_in_card.dart';
import 'package:core/features/recovery/application/adaptive_recovery.dart';
import 'package:flutter/material.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:intl/intl.dart';

enum _SleepEditorMode { quick, historyAdd, historyEdit, goal }

Future<void> showSleepDiarySheet(BuildContext context) async {
  final configure=await _showDurationSheet(context,DateTime.now(),mode:_SleepEditorMode.quick);
  if(configure==true&&context.mounted)await _showSleepSettings(context);
}
Future<void> showSleepHistoryPage(BuildContext context) =>
  Navigator.of(context).push<void>(MaterialPageRoute<void>(builder:(_)=>const SleepHistoryPage()));
Future<void> _showSleepSettings(BuildContext context) =>
  Navigator.of(context).push<void>(MaterialPageRoute<void>(builder:(_)=>const SleepSettingsPage()));

Future<bool?> _showDurationSheet(BuildContext context,DateTime date,{required _SleepEditorMode mode}) =>
  BottomActionSheet.open<bool>(context:context,builder:(_)=>_DurationEditor(date:date,mode:mode));

String _duration(int minutes) => FitnessFormatter.formatDurationMinutes(minutes);

class HomeSleepCard extends ConsumerWidget {
  const HomeSleepCard({super.key,required this.now});
  final DateTime now;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final diary=ref.watch(sleepDiaryProvider);
    final minutes=diary.minutesFor(now), goal=diary.goalMinutes;
    final colors=AppColors.of(context);
    final ui=AppUiTokens.of(context);
    return PremiumCard(
      key:const ValueKey('home_sleep_card'),
      padding:ui.compactCardInsets,
      onTap:()=>showSleepDiarySheet(context),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          Icon(Icons.bedtime_outlined,color:colors.primary,size:24),
          const SizedBox(width:AppSpacing.sm),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Sueño y descanso',style:AppTypography.bodyMedium.copyWith(fontWeight:FontWeight.w600)),
            Text(minutes==null?'Registra cuánto dormiste':'Registrado hoy',
              style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
            if(minutes!=null)Text(_duration(minutes),key:const ValueKey('home_sleep_duration'),style:AppTypography.headlineMedium),
          ])),
          Icon(minutes==null?Icons.add:Icons.chevron_right,color:minutes==null?colors.primary:colors.textSecondary),
        ]),
        if(minutes!=null && goal!=null)...[
          const SizedBox(height:AppSpacing.xs),
          ClipRRect(borderRadius:AppRadius.sm_,child:LinearProgressIndicator(
            value:(minutes/goal).clamp(0.0,1.0).toDouble(),minHeight:5,
            semanticsLabel:'Duración de sueño respecto a tu meta personal')),
          const SizedBox(height:AppSpacing.xs),
          Text('Meta personal: ${_duration(goal)}',style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
        ],
      ]),
    );
  }
}

class _DurationEditor extends ConsumerStatefulWidget {
  const _DurationEditor({required this.date,required this.mode});
  final DateTime date;
  final _SleepEditorMode mode;
  @override
  ConsumerState<_DurationEditor> createState()=>_DurationEditorState();
}
class _DurationEditorState extends ConsumerState<_DurationEditor> {
  late DateTime date;
  late final Object? storage;
  final hours=TextEditingController(),minutes=TextEditingController();
  final nodes=[FocusNode(),FocusNode()];
  bool busy=false,closing=false,editing=true;
  int? initial;
  String? error;
  bool get quick=>widget.mode==_SleepEditorMode.quick;
  bool get goal=>widget.mode==_SleepEditorMode.goal;
  bool get selectableDate=>widget.mode==_SleepEditorMode.historyAdd;
  int? get total=>SleepDurationDraft.parse(hours.text,minutes.text,goal:goal);
  bool get dirty=>total!=initial||(total==null&&!SleepDurationDraft.isEmpty(hours.text,minutes.text));
  bool get valid=>total!=null&&!busy&&!closing&&dirty;
  @override
  void initState(){
    super.initState();date=widget.date.toLocal();
    storage=ref.read(sleepDiaryProvider.notifier).storageIdentity;
    _load();editing=!quick||initial==null;
  }
  void _load(){
    final diary=ref.read(sleepDiaryProvider);
    initial=goal?diary.goalMinutes:diary.minutesFor(date);
    hours.text=initial==null?'':'${initial!~/60}';
    minutes.text=initial==null?'':'${initial!%60}';
  }
  @override
  void dispose(){hours.dispose();minutes.dispose();for(final n in nodes){n.dispose();}super.dispose();}
  void step(int delta){
    if(busy||closing)return;
    final value=SleepDurationDraft.step(hours.text,minutes.text,delta,goal:goal);
    if(value==null)return;
    setState((){hours.text='${value~/60}';minutes.text='${value%60}';error=null;});
  }
  Future<bool> discard()async{
    if(!editing||!dirty)return true;
    return await showDialog<bool>(context:context,builder:(dialog)=>AlertDialog(
      title:const Text('¿Descartar cambios?'),content:const Text('El registro anterior se conservará.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('Seguir editando')),
        FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const Text('Descartar'))]))==true;
  }
  Future<void> close({bool configure=false})async{
    if(busy||closing)return;
    closing=true;final allowed=await discard();closing=false;
    if(mounted&&allowed)Navigator.pop(context,configure);
  }
  Future<void> selectDate()async{
    if(busy||closing||!selectableDate)return;
    closing=true;
    final now=DateTime.now();
    final chosen=await AppDatePicker.show(context:context,initialDate:date,
      firstDate:date.isBefore(DateTime(2000))?date:DateTime(2000),lastDate:DateTime(now.year,now.month,now.day));
    if(!mounted)return;
    if(chosen==null||SleepDiary.dayKey(chosen)==SleepDiary.dayKey(date)){closing=false;return;}
    final allowed=await discard();closing=false;
    if(mounted&&allowed)setState((){date=chosen;error=null;_load();});
  }
  Future<void> dismissSuggestion()async{
    if(busy||closing)return;
    setState((){busy=true;error=null;});
    try{await ref.read(sleepDiaryProvider.notifier).dismissSetup(expectedStorage:storage);}
    catch(_){if(mounted)setState(()=>error='No se pudo guardar tu preferencia. Inténtalo otra vez.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> save()async{
    final value=total;
    if(value==null||!valid)return;
    if(quick&&SleepDiary.dayKey(date)!=SleepDiary.dayKey(DateTime.now())){
      setState(()=>error='Cambió el día. Cierra el registro y vuelve a abrirlo para registrar hoy.');return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState((){busy=true;error=null;});
    try{
      final notifier=ref.read(sleepDiaryProvider.notifier);
      if(goal){await notifier.setGoal(value,expectedStorage:storage);}
      else{await notifier.saveNight(date,value,expectedStorage:storage);}
      if(!mounted)return;
      if(quick){setState((){_load();editing=false;busy=false;});}
      else{Navigator.pop(context,false);}
    }catch(_){if(mounted)setState((){busy=false;error='No se pudo guardar. Comprueba tu sesión e inténtalo otra vez.';});}
  }
  Future<void> cancelEdit()async{
    if(busy||closing)return;
    closing=true;final allowed=await discard();closing=false;
    if(!mounted||!allowed)return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState((){_load();editing=false;error=null;});
  }
  Widget field(String label,TextEditingController controller,int index,int delta){
    final minus=SleepDurationDraft.step(hours.text,minutes.text,-delta,goal:goal);
    final plus=SleepDurationDraft.step(hours.text,minutes.text,delta,goal:goal);
    final current=total;
    return Column(mainAxisSize:MainAxisSize.min,children:[
      Text(label,style:AppTypography.bodySmall),
      Row(children:[
        IconButton(tooltip:'Restar $label',onPressed:busy||minus==null||minus==current?null:()=>step(-delta),icon:const Icon(Icons.remove_circle_outline)),
        Expanded(child:Semantics(label:label,child:TextField(controller:controller,focusNode:nodes[index],enabled:!busy,
          keyboardType:TextInputType.number,inputFormatters:const [NumericDraftFormatter(integer:true)],
          textInputAction:index==0?TextInputAction.next:TextInputAction.done,textAlign:TextAlign.center,
          decoration:const InputDecoration(isDense:true,hintText:'—',contentPadding:EdgeInsets.symmetric(horizontal:4,vertical:12)),
          onChanged:(_)=>setState(()=>error=null),
          onSubmitted:(_)=>KeyboardFieldNavigation.next(nodes[index],nodes)))),
        IconButton(tooltip:'Añadir $label',onPressed:busy||plus==null||plus==current?null:()=>step(delta),icon:const Icon(Icons.add_circle_outline)),
      ]),
    ]);
  }
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    final diary=ref.watch(sleepDiaryProvider);
    final value=total, recorded=diary.minutesFor(date);
    final suggestion=quick&&diary.shouldSuggestSetup;
    final invalid=value==null&&!SleepDurationDraft.isEmpty(hours.text,minutes.text);
    final actionLabel=busy?'Guardando…':goal?'Guardar meta':initial==null?'Guardar':'Actualizar';
    return PopScope(canPop:(!editing||!dirty)&&!busy,onPopInvokedWithResult:(popped,_){if(!popped)close();},
      child:AppSheetFrame(
        title:goal?'Meta personal':'Sueño y descanso',
        onClose:busy?null:close,closeTooltip:'Cerrar sueño',
        maxHeightFraction:quick ? .72 : null,
        content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          if(selectableDate)
            ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.calendar_today_outlined,color:colors.primary),
              title:Text(AppDateText.full(date)),subtitle:const Text('Fecha de despertar'),
              trailing:const Icon(Icons.chevron_right),onTap:busy?null:selectDate)
          else if(!goal)
            Text(quick&&SleepDiary.dayKey(date)==SleepDiary.dayKey(DateTime.now())?'Hoy · ${AppDateText.medium(date)}':AppDateText.full(date),
              key:const ValueKey('sleep_fixed_date'),style:AppTypography.bodySmall.copyWith(color:colors.textSecondary))
          else Text('Duración de referencia por noche',style:AppTypography.bodySmall),
          SizedBox(height:ui.itemGap),
          if(!editing&&recorded!=null)...[
            Icon(Icons.bedtime_outlined,color:colors.primary,size:32),
            SizedBox(height:ui.itemGap),
            Text('Duración registrada',textAlign:TextAlign.center,style:AppTypography.bodySmall),
            Text(_duration(recorded),key:const ValueKey('sleep_saved_duration'),textAlign:TextAlign.center,style:AppTypography.headlineLarge),
            SizedBox(height:ui.itemGap/2),
            Row(mainAxisAlignment:MainAxisAlignment.center,children:[
              Icon(Icons.check_circle_outline,color:colors.primary,size:18),const SizedBox(width:AppSpacing.xs),
              Flexible(child:Text('Registro guardado',style:AppTypography.bodySmall.copyWith(color:colors.primary))),
            ]),
            if(diary.goalMinutes!=null)...[
              SizedBox(height:ui.itemGap),
              PremiumCard(padding:ui.compactCardInsets,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text('Meta personal: ${_duration(diary.goalMinutes!)}',style:AppTypography.bodySmall),
                SizedBox(height:ui.itemGap/2),
                LinearProgressIndicator(value:(recorded/diary.goalMinutes!).clamp(0.0,1.0).toDouble(),
                  minHeight:6,borderRadius:BorderRadius.circular(AppRadius.full),color:colors.primary,backgroundColor:colors.surfaceBorder),
              ])),
            ],
          ]else if(editing)...[
            Icon(Icons.bedtime_outlined,color:colors.primary,size:28),
            SizedBox(height:ui.itemGap/2),
            Text(goal?'Tu meta personal':'¿Cuánto dormiste?',textAlign:TextAlign.center,style:AppTypography.bodyMedium),
            SizedBox(height:ui.itemGap),
            KeyboardFieldGroup(fields:nodes,child:LayoutBuilder(builder:(context,constraints){
              final h=field('Horas',hours,0,60),m=field('Minutos',minutes,1,5);
              return constraints.maxWidth>=304&&MediaQuery.textScalerOf(context).scale(14)<=16.8
                ? Row(children:[Expanded(child:h),SizedBox(width:ui.itemGap),Expanded(child:m)])
                : Column(children:[h,SizedBox(height:ui.itemGap),m]);
            })),
            if(invalid)Text(goal?'Introduce una meta mayor que cero, hasta 24 h.':'Introduce entre 0 y 24 h; minutos de 0 a 59.',
              style:AppTypography.bodySmall.copyWith(color:colors.error),textAlign:TextAlign.center),
          ]else
            TextButton(onPressed:busy?null:()=>setState((){_load();editing=true;}),child:const Text('Registrar duración')),
          if(suggestion)...[
            Divider(color:colors.surfaceBorder),
            Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Icon(Icons.tune,color:colors.primary),SizedBox(width:ui.itemGap),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text('Personaliza tu descanso',style:AppTypography.bodyMedium.copyWith(fontWeight:FontWeight.w600)),
                Text('Configura una meta personal para consultar tu evolución.',style:AppTypography.bodySmall),
                Wrap(spacing:ui.itemGap,children:[
                  TextButton(onPressed:busy?null:()=>close(configure:true),child:const Text('Configurar sueño')),
                  TextButton(onPressed:busy?null:dismissSuggestion,child:const Text('Ahora no')),
                ]),
              ])),
            ]),
          ],
          if(error!=null)Text(error!,style:TextStyle(color:colors.error)),
        ]),
        footer:editing?Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          KeyboardFieldNavigation(fields:nodes,androidFallback:true),
          LayoutBuilder(builder:(context,limits){
            final cancel=OutlinedButton(onPressed:busy?null:quick&&initial!=null?cancelEdit:()=>close(),child:const Text('Cancelar'));
            final saveButton=FilledButton(key:const ValueKey('sleep_save'),onPressed:valid?save:null,child:Text(actionLabel));
            return limits.maxWidth<280||MediaQuery.textScalerOf(context).scale(14)>19
              ?Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[saveButton,cancel])
              :Row(children:[Expanded(child:cancel),SizedBox(width:ui.itemGap),Expanded(child:saveButton)]);
          }),
        ]):recorded==null?null:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          OutlinedButton.icon(onPressed:busy?null:()=>setState((){_load();editing=true;error=null;}),
            icon:const Icon(Icons.edit_outlined),label:const Text('Editar duración')),
          TextButton.icon(onPressed:busy?null:()=>showSleepHistoryPage(context),
            icon:const Icon(Icons.insights_outlined),label:const Text('Ver historial')),
        ]),
      ));
  }
}

class SleepHistoryPage extends ConsumerStatefulWidget {
  const SleepHistoryPage({super.key});
  @override
  ConsumerState<SleepHistoryPage> createState()=>_SleepHistoryPageState();
}
class _SleepHistoryPageState extends ConsumerState<SleepHistoryPage>{
  int? days=7;
  DateTimeRange? custom;
  int visible=30,chartPage=0;
  bool showQuality=false;
  @override
  Widget build(BuildContext context){
    final now=DateTime.now();
    final diary=ref.watch(sleepDiaryProvider);
    final checkIns=ref.watch(recoveryHistoryProvider);
    final ui=AppUiTokens.of(context);
    final keys=[...diary.entries.keys,...diary.qualities.keys,...checkIns.map((e)=>SleepDiary.dayKey(e.date))]..sort();
    final filter=RecoveryHistoryFilter(now:now,days:days,custom:custom,earliest:keys.isEmpty?null:DateTime.parse(keys.first),
      onDays:(v)=>setState((){days=v;custom=null;visible=30;chartPage=0;}),
      onCustom:(v)=>setState((){custom=v;visible=30;chartPage=0;}));
    final history=SleepHistorySnapshot.from(diary,checkIns,filter.range);
    final goal=diary.goalMinutes;
    final oldest=filter.range.startKey??(history.nights.isEmpty?filter.range.endKey:history.nights.last.day);
    final end=DateTime.parse(filter.range.endKey);
    final chartEnd=DateTime(end.year,end.month,end.day-chartPage*30);
    final chartKeys=[for(var i=29;i>=0;i--)SleepDiary.dayKey(DateTime(chartEnd.year,chartEnd.month,chartEnd.day-i))]
      .where((key)=>key.compareTo(oldest)>=0&&filter.range.containsKey(key)).toList();
    final byDay={for(final night in history.nights)night.day:night};
    return Scaffold(appBar:AppBar(title:const Text('Sueño'),actions:[
      IconButton(tooltip:'Ajustes de sueño',onPressed:()=>_showSleepSettings(context),icon:const Icon(Icons.settings_outlined)),
    ]),body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
      PremiumCard(onTap:()=>_showSleepSettings(context),
        child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Meta personal',style:AppTypography.bodySmall),
          Text(goal==null?'Sin meta configurada':_duration(goal),style:AppTypography.headlineMedium),
        ])),const Icon(Icons.chevron_right)])),
      SizedBox(height:ui.sectionGap),
      Text('Evolución del sueño',style:AppTypography.headlineMedium),
      SizedBox(height:ui.itemGap),filter,
      SizedBox(height:ui.itemGap),
      PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(showQuality?'Calidad percibida promedio':'Duración promedio',style:AppTypography.bodySmall),
        Text(showQuality?(history.averageQuality==null?'Sin valoraciones':'${history.averageQuality!.toStringAsFixed(1)} / 5'):
          (history.averageMinutes==null?'Sin datos':_duration(history.averageMinutes!.round())),style:AppTypography.headlineLarge),
        Text(showQuality?'${history.qualityCount} valoraciones · check-ins y registros anteriores':
          '${history.durationCount} noches con duración registrada',style:AppTypography.bodySmall),
        SizedBox(height:ui.itemGap),
        Wrap(spacing:ui.itemGap,children:[AppFilterChoice(label:const Text('Duración'),selected:!showQuality,onSelected:(_)=>setState(()=>showQuality=false)),
          AppFilterChoice(label:const Text('Calidad'),selected:showQuality,onSelected:(_)=>setState(()=>showQuality=true))]),
        if(chartKeys.isNotEmpty)SingleChildScrollView(scrollDirection:Axis.horizontal,reverse:true,child:Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
          for(final key in chartKeys)_SleepBar(day:key,value:showQuality?byDay[key]?.quality:byDay[key]?.minutes,goal:showQuality?null:goal,quality:showQuality),
        ])),
        if(chartKeys.isNotEmpty)Wrap(children:[
          TextButton(onPressed:chartPage>0?()=>setState(()=>chartPage--):null,child:const Text('Más recientes')),
          TextButton(onPressed:SleepDiary.dayKey(DateTime(chartEnd.year,chartEnd.month,chartEnd.day-30)).compareTo(oldest)>=0?()=>setState(()=>chartPage++):null,child:const Text('Más antiguas')),
        ]),
        if(!showQuality&&goal!=null)Text('Línea de referencia: ${_duration(goal)} · meta actual',style:AppTypography.bodySmall),
        const Text('Las noches sin datos no se cuentan como cero.'),
      ])),
      SizedBox(height:ui.sectionGap),
      Row(children:[Expanded(child:Text('Historial de sueño',style:AppTypography.headlineMedium)),
        IconButton(tooltip:'Registrar otra noche',onPressed:()=>_showDurationSheet(context,DateTime.now(),mode:_SleepEditorMode.historyAdd),icon:const Icon(Icons.add))]),
      if(history.nights.isEmpty)const Text('No hay registros en este período.'),
      for(final night in history.nights.take(visible))Padding(padding:EdgeInsets.only(bottom:ui.itemGap),
        child:PremiumCard(child:ExpansionTile(tilePadding:EdgeInsets.zero,
          title:Text(DateFormat('dd/MM/yyyy').format(DateTime.parse(night.day))),
          subtitle:Text([night.minutes==null?'Duración sin registrar':_duration(night.minutes!),
            night.quality==null?'Calidad sin valorar':'Calidad ${night.quality}/5'].join(' · ')),
          children:[
            ListTile(title:const Text('Editar duración'),onTap:()=>_showDurationSheet(context,DateTime.parse(night.day),mode:_SleepEditorMode.historyEdit)),
            ListTile(title:const Text('Abrir check-in'),subtitle:const Text('La calidad se valora únicamente allí.'),
              onTap:()=>showRecoveryCheckInSheet(context,DateTime.parse(night.day),current:checkIns.where((e)=>SleepDiary.dayKey(e.date)==night.day).firstOrNull)),
            if(night.minutes!=null)ListTile(title:const Text('Eliminar duración'),onTap:()=>_delete(night)),
          ]))),
      if(history.nights.length>visible)TextButton(onPressed:()=>setState(()=>visible+=30),child:const Text('Mostrar más registros')),
    ]));
  }
  Future<void> _delete(SleepHistoryNight night)async{
    final storage=ref.read(sleepDiaryProvider.notifier).storageIdentity;
    final confirmed=await showDialog<bool>(context:context,builder:(dialog)=>AlertDialog(title:const Text('Eliminar duración'),
      content:const Text('Se conservará cualquier valoración de calidad del sueño.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const Text('Eliminar'))]));
    if(!mounted||confirmed!=true)return;
    try{await ref.read(sleepDiaryProvider.notifier).deleteNight(DateTime.parse(night.day),expectedStorage:storage);}
    catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo eliminar el registro.')));}
  }
}
class _SleepBar extends StatelessWidget{
  const _SleepBar({required this.day,required this.value,required this.quality,this.goal});
  final String day;
  final int? value,goal;
  final bool quality;
  @override
  Widget build(BuildContext context){
    final colors=AppColors.of(context);
    final v=value;
    final description=v==null?'Sin registro':quality?'$v/5':_duration(v);
    final reference=goal;
    return Tooltip(message:'$day · $description',child:Semantics(
      label:'$day · $description',
      child:SizedBox(width:64,child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text(v==null?'—':quality?'$v/5':'${v~/60}h ${v%60}m',style:AppTypography.labelSmall,textAlign:TextAlign.center),
        SizedBox(height:132,child:Stack(alignment:Alignment.bottomCenter,children:[
          Container(width:28,height:v==null?3:(v/(quality?5:1440)*132).clamp(3,132).toDouble(),
            decoration:BoxDecoration(color:v==null?colors.surfaceBorder:colors.primary,borderRadius:AppRadius.sm_)),
          if(reference!=null)Positioned(bottom:(reference/1440*132).clamp(0,131).toDouble(),left:0,right:0,child:Container(height:1,color:colors.textSecondary)),
        ])),
        Text(DateFormat('dd/MM').format(DateTime.parse(day)),style:AppTypography.labelSmall),
      ]))));
  }
}
class SleepSettingsPage extends ConsumerWidget{
  const SleepSettingsPage({super.key});
  @override
  Widget build(BuildContext context,WidgetRef ref){
    final diary=ref.watch(sleepDiaryProvider);
    final age=AdaptiveRecovery.consentedAge(ref.watch(userExperienceProfileProvider).value,DateTime.now());
    final minimum=SleepDiary.suggestedMinimumMinutes(age);
    final ui=AppUiTokens.of(context);
    return Scaffold(appBar:AppBar(title:const Text('Ajustes de sueño')),body:ListView(
      padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
        PremiumCard(child:ListTile(contentPadding:EdgeInsets.zero,title:const Text('Meta personal'),
          subtitle:Text(diary.goalMinutes==null?'Sin meta configurada':_duration(diary.goalMinutes!)),
          trailing:const Icon(Icons.chevron_right),onTap:()=>_showDurationSheet(context,DateTime.now(),mode:_SleepEditorMode.goal))),
        SizedBox(height:ui.itemGap),
        if(minimum!=null)Text(age!=null&&age<18?'Orientación general para adolescentes: 8–10 h por noche.':
          'Orientación general para adultos: al menos 7 h por noche.',style:AppTypography.bodySmall),
        if(diary.goalMinutes!=null)TextButton(onPressed:()async{
          final storage=ref.read(sleepDiaryProvider.notifier).storageIdentity;
          final confirmed=await showDialog<bool>(context:context,builder:(dialog)=>AlertDialog(title:const Text('Quitar meta personal'),
            content:const Text('Tus registros de sueño permanecerán guardados.'),
            actions:[TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('Cancelar')),
              FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const Text('Quitar'))]));
          if(!context.mounted||confirmed!=true)return;
          try{await ref.read(sleepDiaryProvider.notifier).setGoal(null,expectedStorage:storage);}
          catch(_){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo cambiar la meta.')));}
        },child:const Text('Quitar meta personal')),
      ]));
  }
}
