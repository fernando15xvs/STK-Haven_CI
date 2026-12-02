import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/section_heading.dart';
import 'package:core/domain/models/gamification_state.dart';
import 'package:core/features/profile/application/gamification_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Recognition collection, not another progress dashboard.
class AchievementsPage extends ConsumerStatefulWidget {
  const AchievementsPage({super.key});
  @override
  ConsumerState<AchievementsPage> createState()=>_AchievementsPageState();
}
class _AchievementsPageState extends ConsumerState<AchievementsPage>{
  bool _all=false;
  bool _history=false;
  bool _saving=false;
  Future<void> _detail(Achievement a)async{
    final data=ref.read(gamificationProvider);
    final selected=data.favoriteAchievement?.id==a.id;
    final change=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(a.title),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(a.description),const SizedBox(height:12),
        Text(a.isUnlocked?'Desbloqueada · ${_date(a.unlockedAt!)}':'${(a.progress.clamp(0.0,1.0)*100).round()} % completado'),
        if(a.tier!=null)Text(a.tier!),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cerrar')),
        if(a.isUnlocked)FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(selected?'Quitar favorita':'Mostrar en Perfil'))]));
    if(change!=true||!mounted||_saving)return;
    setState(()=>_saving=true);
    try{await ref.read(gamificationProvider.notifier).setFavoriteAchievement(selected?null:a.id);}
    catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo guardar la insignia.')));}
    finally{if(mounted)setState(()=>_saving=false);}
  }
  String _date(DateTime d)=>'${d.toLocal().day.toString().padLeft(2,'0')}/${d.toLocal().month.toString().padLeft(2,'0')}/${d.toLocal().year}';
  @override
  Widget build(BuildContext context){
    final data=ref.watch(gamificationProvider);
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    final unlocked=data.unlockedNewestFirst;
    final collection=_all?data.achievements:data.achievements.take(6).toList();
    Widget heading(String title)=>Padding(padding:EdgeInsets.only(top:ui.sectionGap,bottom:ui.itemGap),child:SectionHeading(title:title));
    return Scaffold(appBar:AppBar(title:const Text('Nivel y logros')),body:ListView(
      padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
      PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Wrap(spacing:ui.itemGap,runSpacing:ui.itemGap,crossAxisAlignment:WrapCrossAlignment.center,children:[
          SizedBox(width:76,height:76,child:Stack(alignment:Alignment.center,children:[
            SizedBox.expand(child:CircularProgressIndicator(value:data.levelProgress,strokeWidth:5,backgroundColor:colors.primaryFaded)),
            Text('${data.level}',style:AppTypography.headlineMedium.copyWith(color:colors.primary)),
          ])),
          Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('Nivel ${data.level}',style:AppTypography.labelMedium),
            Text(data.rank,style:AppTypography.headlineSmall),
            Text('${data.xp} XP acumulados',style:AppTypography.bodySmall),
          ]),
        ]),
        SizedBox(height:ui.itemGap),
        Text('${data.xpRemaining} XP para el nivel ${data.level+1}',style:AppTypography.bodyMedium),
        if(data.nextRank case final next?)...[
          const Divider(),Text('Siguiente rango: ${next.$2} · nivel ${next.$1}',style:AppTypography.bodySmall),
        ],
      ])),
      heading('Colección de medallas'),
      PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('${unlocked.length} de ${data.achievements.length} desbloqueadas',style:AppTypography.bodySmall),
        SizedBox(height:ui.itemGap),
        if(collection.isEmpty)const Text('Tus reconocimientos aparecerán al entrenar.')
        else LayoutBuilder(builder:(context,c){
          final scale=MediaQuery.textScalerOf(context).scale(14)/14;
          final count=(c.maxWidth/(100*scale)).floor().clamp(1,3).toInt();
          final width=(c.maxWidth-(count-1)*ui.itemGap)/count;
          return Wrap(spacing:ui.itemGap,runSpacing:ui.itemGap,children:[
            for(final a in collection)SizedBox(width:width,child:Semantics(button:true,label:a.isUnlocked?'Medalla desbloqueada':'Medalla bloqueada',
              child:InkWell(borderRadius:BorderRadius.circular(ui.buttonRadius),onTap:_saving?null:()=>_detail(a),child:Padding(padding:EdgeInsets.symmetric(vertical:ui.compactPadding),child:Column(children:[
                _RecognitionBadge(award:a),
                SizedBox(height:ui.itemGap/2),Text(a.title,textAlign:TextAlign.center,style:AppTypography.bodySmall),
                if(a.tier!=null)Text(a.tier!,textAlign:TextAlign.center,style:AppTypography.labelSmall),
                if(data.favoriteAchievement?.id==a.id)Icon(Icons.star,color:colors.primary,size:16),
              ]))))),
          ]);
        }),
        if(data.achievements.length>6)TextButton(onPressed:()=>setState(()=>_all=!_all),child:Text(_all?'Ver menos':'Ver colección completa')),
      ])),
      if(data.upcoming.isNotEmpty)...[
        heading('Próximos logros'),
        for(final a in data.upcoming.take(2))...[
          PremiumCard(onTap:()=>_detail(a),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(a.title,style:AppTypography.headlineSmall),Text(a.description,style:AppTypography.bodySmall),
            SizedBox(height:ui.itemGap),LinearProgressIndicator(value:a.progress.clamp(0.0,1.0).toDouble()),
            SizedBox(height:ui.itemGap/2),Text('${(a.progress.clamp(0.0,1.0)*100).round()} % completado',style:AppTypography.labelMedium),
          ])),SizedBox(height:ui.itemGap),
        ],
      ],
      heading('Historial de reconocimientos'),
      PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        if(unlocked.isEmpty)const Text('Tu primer reconocimiento llegará con tu actividad.')
        else ...[
          for(final a in (_history?unlocked:unlocked.take(1)))ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.emoji_events_outlined,color:colors.gold),title:Text(a.title),subtitle:Text(_date(a.unlockedAt!)),onTap:()=>_detail(a)),
          if(unlocked.length>1)TextButton(onPressed:()=>setState(()=>_history=!_history),child:Text(_history?'Ver último':'Ver historial completo')),
        ],
      ])),
    ]));
  }
}
class _RecognitionBadge extends StatelessWidget{
  const _RecognitionBadge({required this.award});
  final Achievement award;
  @override
  Widget build(BuildContext context){
    final colors=AppColors.of(context);
    final tone=award.isUnlocked?colors.gold:colors.textSecondary;
    final icon=award.isUnlocked?switch(award.category){'Entrenamiento'=>Icons.fitness_center,'Constancia'=>Icons.calendar_today,'Superación'=>Icons.emoji_events,_=>Icons.workspace_premium}:Icons.lock_outline;
    return Container(width:52,height:52,decoration:BoxDecoration(color:tone.withValues(alpha:.12),shape:BoxShape.circle,border:Border.all(color:tone)),child:Icon(icon,color:tone,size:27));
  }
}
