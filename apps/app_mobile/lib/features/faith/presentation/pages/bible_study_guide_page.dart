import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/features/faith/data/bible_study_guide_catalog.dart';
import 'package:core/features/faith/application/bible_init_provider.dart';
import 'package:core/features/faith/application/study_passage_provider.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/app_search_field.dart';
import 'package:gym_tracker/core/theme/components/app_section_selector.dart';
import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/section_heading.dart';

class BibleStudyGuidePage extends ConsumerStatefulWidget{
  const BibleStudyGuidePage({super.key});
  @override ConsumerState<BibleStudyGuidePage> createState()=>_BibleStudyGuidePageState();
}
class _BibleStudyGuidePageState extends ConsumerState<BibleStudyGuidePage>{
  int _tab=0;
  final _search=TextEditingController();
  @override void dispose(){_search.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    if(!ref.watch(faithModuleEnabledProvider))return Scaffold(appBar:AppBar(title:const Text('Guía bíblica')),body:const Center(child:Text('Contenido de fe desactivado.')));
    final groups=switch(_tab){0=>BibleStudyGuideCatalog.books,1=>{'Cronología narrativa':BibleStudyGuideCatalog.timeline},2=>{'Personajes':BibleStudyGuideCatalog.people},_=>{'Diccionario':BibleStudyGuideCatalog.dictionary}};
    final query=_search.text.trim().toLowerCase();
    final entries={for(final g in groups.entries)g.key:g.value.where((e)=>'${e.title} ${e.summary}'.toLowerCase().contains(query)).toList()};
    return Scaffold(appBar:AppBar(title:const Text('Guía bíblica')),body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
      AppSectionSelector(labels:const ['Libros','Historia','Personas','Términos'],selected:_tab,onChanged:(i)=>setState(()=>_tab=i)),
      SizedBox(height:ui.itemGap),AppSearchField(controller:_search,hint:'Buscar en la guía',onChanged:(_)=>setState((){})),
      SizedBox(height:ui.itemGap),Text('Canon de 66 libros · Borrador editorial. La cronología sigue el orden narrativo, no fechas históricas exactas.',style:AppTypography.bodySmall),
      if(entries.values.every((v)=>v.isEmpty))const AppEmptyState(icon:Icons.search,title:'Sin resultados',description:'Prueba otro término.'),
      for(final g in entries.entries.where((g)=>g.value.isNotEmpty))...[
        SizedBox(height:ui.sectionGap),SectionHeading(title:g.key),SizedBox(height:ui.itemGap),
        PremiumCard(padding:ui.compactCardInsets,child:Column(children:[
          for(final (index,item) in g.value.indexed)...[
            if(index>0)const Divider(height:1),
            ListTile(contentPadding:EdgeInsets.zero,title:Text(item.title),subtitle:Text(item.summary),trailing:const Icon(Icons.chevron_right),onTap:()=>Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>_GuidePassagePage(item:item)))),
          ],
        ])),
      ],
    ]));
  }
}
class _GuidePassagePage extends ConsumerWidget{
  final BibleGuideEntry item;
  const _GuidePassagePage({required this.item});
  @override Widget build(BuildContext context,WidgetRef ref){
    final ui=AppUiTokens.of(context);
    if(!ref.watch(faithModuleEnabledProvider))return Scaffold(appBar:AppBar(title:const Text('Guía bíblica')),body:const Center(child:Text('Contenido desactivado.')));
    final init=ref.watch(bibleInitProvider);
    final passage=ref.watch(studyPassageProvider(item.reference));
    return Scaffold(appBar:AppBar(title:Text(item.title)),body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
      PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(item.summary),SizedBox(height:ui.itemGap),Text('Lectura sugerida · ${item.reference}',style:AppTypography.headlineSmall)])),
      SizedBox(height:ui.itemGap),
      if(!init.isReady)TextButton(onPressed:init.status==BibleDbStatus.loading?null:()=>ref.read(bibleInitProvider.notifier).initialize(),child:Text(init.status==BibleDbStatus.loading?'Preparando Biblia…':'Preparar Biblia'))
      else passage.when(loading:()=>const LinearProgressIndicator(),error:(_,__)=>TextButton(onPressed:()=>ref.invalidate(studyPassageProvider(item.reference)),child:const Text('Reintentar pasaje')),data:(rows)=>PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Reina-Valera 1909'),for(final v in rows)Padding(padding:EdgeInsets.only(top:ui.itemGap),child:Text('${v.verse}  ${v.text}'))]))),
    ]));
  }
}
