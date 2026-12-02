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

Future<void> showSleepDiarySheet(BuildContext context,DateTime today) async {
  final manage=await _showDurationSheet(context,today,allowManage:true);
  if(manage==true&&context.mounted)await showSleepHistoryPage(context);
}
Future<void> showSleepHistoryPage(BuildContext context) =>
  Navigator.of(context).push<void>(MaterialPageRoute<void>(builder:(_)=>const SleepHistoryPage()));

Future<bool?> _showDurationSheet(BuildContext context,DateTime date,{bool allowManage=false,bool goal=false}) =>
  BottomActionSheet.open<bool>(context:context,
    builder:(_)=>_DurationEditor(date:date,allowManage:allowManage,goal:goal));

String _duration(int minutes) => '${minutes ~/ 60} h ${minutes % 60} min';

class HomeSleepCard extends ConsumerWidget {
  const HomeSleepCard({super.key,required this.now});
  final DateTime now;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final diary=ref.watch(sleepDiaryProvider);
    final minutes=diary.minutesFor(now), goal=diary.goalMinutes;
    final colors=AppColors.of(context);
    return PremiumCard(
      key:const ValueKey('home_sleep_card'),
      padding: AppUiTokens.of(context).compactCardInsets,
      onTap:()=>showSleepDiarySheet(context,now),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          Icon(Icons.bedtime_outlined,color:colors.primary,size:24),
          const SizedBox(width:AppSpacing.sm),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Descanso nocturno',style:AppTypography.bodyMedium.copyWith(fontWeight:FontWeight.w600)),
            Text(minutes==null?'Registrar horas de sueño':[
              _duration(minutes),if(goal!=null)'Meta: ${_duration(goal)}','Registro manual',
            ].join(' · '),style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
          ])),
          Icon(Icons.chevron_right,color:colors.textSecondary),
        ]),
        if(minutes!=null && goal!=null)...[
          const SizedBox(height:AppSpacing.xs),
          ClipRRect(borderRadius:AppRadius.sm_,child:LinearProgressIndicator(
            value:(minutes/goal).clamp(0.0,1.0).toDouble(),minHeight:5,
            semanticsLabel:'Duración de sueño respecto a tu meta personal')),
        ],
      ]),
    );
  }
}

class _DurationEditor extends ConsumerStatefulWidget {
  const _DurationEditor({required this.date,required this.allowManage,required this.goal});
  final DateTime date;
  final bool allowManage,goal;
  @override
  ConsumerState<_DurationEditor> createState()=>_DurationEditorState();
}
class _DurationEditorState extends ConsumerState<_DurationEditor>{
  late DateTime date;
  late final Object? storage;
  final hours=TextEditingController(),minutes=TextEditingController();
  final nodes=[FocusNode(),FocusNode()];
  bool busy=false,dirty=false,closing=false;
  String? error;
  @override
  void initState(){
    super.initState();date=widget.date;
    storage=ref.read(sleepDiaryProvider.notifier).storageIdentity;
    _load();
  }
  void _load(){
    final diary=ref.read(sleepDiaryProvider);
    final initial=widget.goal?diary.goalMinutes:diary.minutesFor(date);
    hours.text=initial==null?'':'${initial~/60}';
    minutes.text=initial==null?'':'${initial%60}';
  }
  @override
  void dispose(){hours.dispose();minutes.dispose();for(final n in nodes){n.dispose();}super.dispose();}
  int? get total{
    if(hours.text.isEmpty && minutes.text.isEmpty)return null;
    final h=hours.text.isEmpty?0:int.tryParse(hours.text);
    final m=minutes.text.isEmpty?0:int.tryParse(minutes.text);
    if(h==null||m==null||h<0||h>24||m<0||m>59||h*60+m>1440)return null;
    if(widget.goal&&h*60+m==0)return null;
    return h*60+m;
  }
  void step(int delta){
    if(busy)return;
    final h = hours.text.isEmpty ? 0 : int.tryParse(hours.text);
    final m = minutes.text.isEmpty ? 0 : int.tryParse(minutes.text);
    if (h == null || m == null || h < 0 || h > 24 || m < 0 || m > 59 || h * 60 + m > 1440) {
      setState(() => error = 'Corrige la duración antes de ajustarla.');
      return;
    }
    final old = h * 60 + m;
    final value=(old+delta).clamp(0,1440).toInt();
    setState((){hours.text='${value~/60}';minutes.text='${value%60}';dirty=true;error=null;});
  }
  Future<bool> discard()async{
    if(!dirty)return true;
    return await showDialog<bool>(context:context,builder:(dialog)=>AlertDialog(title:const Text('¿Descartar cambios?'),
      content:const Text('El registro anterior se conservará.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('Seguir editando')),
        FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const Text('Descartar'))]))==true;
  }
  Future<void> close({bool manage=false})async{
    if(busy||closing)return;
    closing=true;
    final allowed=await discard();
    closing=false;
    if(mounted&&allowed)Navigator.pop(context,manage);
  }
  Future<void> selectDate()async{
    if(busy||closing)return;
    closing=true;
    final allowed=await discard();
    if(!mounted)return;
    if(!allowed){closing=false;return;}
    final now=DateTime.now();
    final chosen=await AppDatePicker.show(context:context,initialDate:date,
      firstDate:date.isBefore(DateTime(2000))?date:DateTime(2000),lastDate:DateTime(now.year,now.month,now.day));
    closing=false;
    if(mounted&&chosen!=null)setState((){date=chosen;dirty=false;error=null;_load();});
  }
  Future<void> save()async{
    final value=total;
    if(value==null||busy||closing)return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState((){busy=true;error=null;});
    try{
      final notifier=ref.read(sleepDiaryProvider.notifier);
      if(widget.goal){await notifier.setGoal(value,expectedStorage:storage);}
      else{await notifier.saveNight(date,value,expectedStorage:storage);}
      if(mounted)Navigator.pop(context,false);
    }catch(_){if(mounted)setState((){busy=false;error='No se pudo guardar. Comprueba tu sesión e inténtalo otra vez.';});}
  }
  Widget field(String label,TextEditingController controller,int index,int delta){
    return Column(children:[
      Text(label,style:AppTypography.bodySmall),
      Row(children:[
        IconButton(tooltip:'Restar $label',onPressed:busy?null:()=>step(-delta),icon:const Icon(Icons.remove_circle_outline)),
        Expanded(child:Semantics(label:label,child:TextField(controller:controller,focusNode:nodes[index],enabled:!busy,
          keyboardType:TextInputType.number,inputFormatters:const [NumericDraftFormatter(integer:true)],
          textInputAction:index==0?TextInputAction.next:TextInputAction.done,textAlign:TextAlign.center,
          decoration:const InputDecoration(isDense:true,hintText:'—',contentPadding:EdgeInsets.symmetric(horizontal:4,vertical:12)),
          onChanged:(_)=>setState((){dirty=true;error=null;}),
          onSubmitted:(_)=>KeyboardFieldNavigation.next(nodes[index],nodes)))),
        IconButton(tooltip:'Añadir $label',onPressed:busy?null:()=>step(delta),icon:const Icon(Icons.add_circle_outline)),
      ]),
    ]);
  }
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final diary=ref.watch(sleepDiaryProvider);
    final value=total,goal=diary.goalMinutes;
    return PopScope(canPop:!dirty&&!busy,onPopInvokedWithResult:(popped,_){if(!popped)close();},
      child:AppSheetFrame(
        title: widget.goal ? 'Meta personal' : 'Sueño y descanso',
        onClose: busy ? null : close,
        content: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!widget.goal)
            ListTile(contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.calendar_today_outlined,color:AppColors.of(context).primary),
              title: Text(AppDateText.full(date)),
              subtitle: const Text('Fecha de despertar'),
              trailing: const Icon(Icons.chevron_right), onTap: busy ? null : selectDate)
          else
            Text('Duración de referencia por noche',style:AppTypography.bodySmall),
          SizedBox(height: ui.itemGap),
          PremiumCard(backgroundColor: AppColors.of(context).primaryFaded,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,children:[
              Text('Duración del sueño',textAlign:TextAlign.center,style:AppTypography.bodySmall),
              Text(value==null?'Sin duración':_duration(value),textAlign:TextAlign.center,
                style:AppTypography.headlineLarge.copyWith(color:AppColors.of(context).primary)),
              SizedBox(height:ui.itemGap),
              KeyboardFieldGroup(fields:nodes,child:LayoutBuilder(builder:(context,constraints){
                final h=field('Horas',hours,0,60),m=field('Minutos',minutes,1,5);
                return constraints.maxWidth>=304&&MediaQuery.textScalerOf(context).scale(14)<=16.8
                  ? Row(children:[Expanded(child:h),SizedBox(width:ui.itemGap),Expanded(child:m)])
                  : Column(children:[h,SizedBox(height:ui.itemGap),m]);
              })),
              if(!widget.goal&&goal!=null)...[
                SizedBox(height:ui.itemGap),
                Text('Meta personal · ${_duration(goal)}',style:AppTypography.bodySmall),
                SizedBox(height:ui.itemGap),
                LinearProgressIndicator(value:value==null?0:(value/goal).clamp(0.0,1.0).toDouble(),
                  semanticsLabel:value==null?'Sin registro de duración':'Duración frente a la meta'),
              ],
            ])),
          if(!widget.goal&&widget.allowManage)...[
            SizedBox(height:ui.itemGap),
            ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.history,color:AppColors.of(context).primary),
              title:const Text('Gestionar sueño'),subtitle:const Text('Historial y ajustes'),
              trailing:const Icon(Icons.chevron_right),onTap:busy?null:()=>close(manage:true)),
          ],
          if(error!=null)Text(error!,style:TextStyle(color:AppColors.of(context).error)),
        ]),
        footer: Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          KeyboardFieldNavigation(fields:nodes,androidFallback:true),
          FilledButton(onPressed:busy||value==null?null:save,
            child:Text(busy?'Guardando…':widget.goal?'Guardar meta':'Guardar registro')),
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
      IconButton(tooltip:'Ajustes de sueño',onPressed:()=>Navigator.of(context).push<void>(MaterialPageRoute<void>(builder:(_)=>const SleepSettingsPage())),icon:const Icon(Icons.settings_outlined)),
    ]),body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
      PremiumCard(onTap:()=>Navigator.of(context).push<void>(MaterialPageRoute<void>(builder:(_)=>const SleepSettingsPage())),
        child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Meta personal',style:AppTypography.bodySmall),
          Text(goal==null?'Sin meta configurada':_duration(goal),style:AppTypography.headlineMedium),
        ])),const Icon(Icons.chevron_right)])),
      SizedBox(height:ui.sectionGap),
      Text('Evolución del sueño',style:AppTypography.headlineMedium),
      SizedBox(height:ui.itemGap),filter,
      SizedBox(height:ui.itemGap),
      PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Duración promedio',style:AppTypography.bodySmall),
        Text(history.averageMinutes==null?'Sin datos':_duration(history.averageMinutes!.round()),style:AppTypography.headlineLarge),
        Text('${history.durationCount} noches con duración registrada'),
        SizedBox(height:ui.itemGap),
        Wrap(spacing:ui.itemGap,children:[ChoiceChip(label:const Text('Duración'),selected:!showQuality,onSelected:(_)=>setState(()=>showQuality=false)),
          ChoiceChip(label:const Text('Calidad'),selected:showQuality,onSelected:(_)=>setState(()=>showQuality=true))]),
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
      SizedBox(height:ui.itemGap),
      PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Calidad percibida',style:AppTypography.bodySmall),
        Text(history.averageQuality==null?'Sin valoraciones':'${history.averageQuality!.toStringAsFixed(1)} / 5',style:AppTypography.headlineMedium),
        Text('${history.qualityCount} valoraciones · check-ins y registros anteriores',style:AppTypography.bodySmall),
      ])),
      SizedBox(height:ui.sectionGap),
      Row(children:[Expanded(child:Text('Historial de sueño',style:AppTypography.headlineMedium)),
        IconButton(tooltip:'Registrar otra noche',onPressed:()=>_showDurationSheet(context,now,allowManage:false),icon:const Icon(Icons.add))]),
      if(history.nights.isEmpty)const Text('No hay registros en este período.'),
      for(final night in history.nights.take(visible))Padding(padding:EdgeInsets.only(bottom:ui.itemGap),
        child:PremiumCard(child:ExpansionTile(tilePadding:EdgeInsets.zero,
          title:Text(DateFormat('dd/MM/yyyy').format(DateTime.parse(night.day))),
          subtitle:Text([night.minutes==null?'Duración sin registrar':_duration(night.minutes!),
            night.quality==null?'Calidad sin valorar':'Calidad ${night.quality}/5'].join(' · ')),
          children:[
            ListTile(title:const Text('Editar duración'),onTap:()=>_showDurationSheet(context,DateTime.parse(night.day))),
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
        Text(v==null?'—':quality?'$v/5':(v/60).toStringAsFixed(1),style:AppTypography.labelSmall),
        SizedBox(height:132,child:Stack(alignment:Alignment.bottomCenter,children:[
          Container(width:28,height:v==null?3:(v/(quality?5:1440)*132).clamp(3,132).toDouble(),
            decoration:BoxDecoration(color:v==null?colors.surfaceBorder:reference!=null&&v<reference?colors.warning:colors.primary,borderRadius:AppRadius.sm_)),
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
          trailing:const Icon(Icons.chevron_right),onTap:()=>_showDurationSheet(context,DateTime.now(),goal:true))),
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
