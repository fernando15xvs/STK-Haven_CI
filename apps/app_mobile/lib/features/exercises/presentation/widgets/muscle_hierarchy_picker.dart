import 'package:flutter/material.dart';
import 'package:core/core/constants/muscle_taxonomy_v1.dart';
import 'package:core/features/exercises/application/muscle_hierarchy_browser.dart';
import 'package:core/features/exercises/application/exercise_library_filter.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
import 'package:gym_tracker/core/theme/components/app_search_field.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';

/// Canonical IDs, empty to clear, null to cancel. Quick broad categories
/// keep legacy-label matching and are only offered on the full page.
class MuscleHierarchyPicker extends StatefulWidget {
  const MuscleHierarchyPicker({super.key,this.fullPage=false,this.selectedAnatomyId,this.selectedMuscle});
  final bool fullPage;
  final String? selectedAnatomyId,selectedMuscle;
  static Future<String?> show(BuildContext context,{String? selectedAnatomyId,String? selectedMuscle})=>Navigator.of(context).push<String>(
    MaterialPageRoute(builder:(_)=>MuscleHierarchyPicker(fullPage:true,selectedAnatomyId:selectedAnatomyId,selectedMuscle:selectedMuscle)));
  @override
  State<MuscleHierarchyPicker> createState()=>_MuscleHierarchyPickerState();
}
class _MuscleHierarchyPickerState extends State<MuscleHierarchyPicker>{
  String? _parentId;
  final _search=TextEditingController();
  @override
  void dispose(){_search.dispose();super.dispose();}
  String normalize(String v)=>v.toLowerCase().replaceAll('á','a').replaceAll('é','e')
    .replaceAll('í','i').replaceAll('ó','o').replaceAll('ú','u').replaceAll('ü','u').replaceAll('ñ','n');
  void _back(){
    setState((){if(_search.text.isNotEmpty){_search.clear();}
      else{_parentId=MuscleTaxonomyV1.byId[_parentId]?.parentId;}});
  }
  @override
  Widget build(BuildContext context){
    final parent=MuscleTaxonomyV1.byId[_parentId];
    final query=normalize(_search.text.trim());
    final children=query.isEmpty?MuscleHierarchyBrowser.childrenOf(_parentId):
      MuscleTaxonomyV1.nodes.where((n)=>normalize([n.labelEs,n.anatomicalName,...n.aliases].join(' ')).contains(query)).toList();
    final trail=MuscleHierarchyBrowser.pathTo(_parentId);
    final ui=AppUiTokens.of(context);
    final canBack=_parentId!=null||query.isNotEmpty;
    final body=Padding(padding:ui.pageInsets(top:ui.itemGap,bottom:0),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        if(!widget.fullPage)Row(children:[
          if(_parentId!=null)IconButton(key:const Key('anatomy_back'),tooltip:'Volver al grupo anterior',onPressed:_back,icon:const Icon(Icons.arrow_back)),
          Expanded(child:Text(parent?.labelEs??'Explorar músculos',style:AppTypography.headlineMedium)),
          TextButton(key:const Key('anatomy_clear'),onPressed:()=>Navigator.pop(context,''),child:const Text('Todos')),
        ]),
        if(widget.fullPage)...[
          AppSearchField(controller:_search,hint:'Buscar músculo',onChanged:(_)=>setState((){})),
          SizedBox(height:ui.itemGap),
        ],
        if(trail.isNotEmpty&&query.isEmpty)Text(trail.map((n)=>n.labelEs).join(' › '),style:AppTypography.bodySmall),
        Text('Toca para seleccionar; usa la flecha para explorar. Las porciones son énfasis regionales.',
          style:AppTypography.bodySmall),
        SizedBox(height:ui.itemGap/2),
        Expanded(child:ListView.builder(
          padding:widget.fullPage?SecondaryScreenInsets.scrollPadding(context,EdgeInsets.zero):EdgeInsets.zero,
          itemCount:children.length+(widget.fullPage&&_parentId==null&&query.isEmpty?1:0),
          itemBuilder:(context,index){
            final quick=widget.fullPage&&_parentId==null&&query.isEmpty;
            if(quick&&index==0)return Padding(padding:EdgeInsets.only(bottom:ui.itemGap),child:Column(
              crossAxisAlignment:CrossAxisAlignment.start,children:[
                Text('Grupos rápidos',style:AppTypography.labelMedium),
                Wrap(spacing:ui.itemGap/2,children:[for(final group in ExerciseLibraryFilter.broadMuscles.skip(1))
                  AppFilterChoice(label:Text(group),selected:widget.selectedAnatomyId==null&&widget.selectedMuscle==group,onSelected:(_)=>Navigator.pop(context,'group:$group'))]),
                SizedBox(height:ui.itemGap),Text('Exploración anatómica',style:AppTypography.labelMedium),
              ]));
            final node=children[index-(quick?1:0)];
            final hasChildren=MuscleHierarchyBrowser.childrenOf(node.id).isNotEmpty;
            return ListTile(key:Key('anatomy_select_${node.id}'),contentPadding:EdgeInsets.zero,
              selected:widget.selectedAnatomyId==node.id,
              title:Text(node.labelEs),subtitle:Text(node.isCategory?'Categoría':node.isRegionalEmphasis?'Énfasis regional':'Músculo'),
              onTap:()=>Navigator.pop(context,node.id),
              trailing:hasChildren?IconButton(key:Key('anatomy_expand_${node.id}'),tooltip:'Explorar ${node.labelEs}',
                onPressed:()=>setState((){_search.clear();_parentId=node.id;}),icon:const Icon(Icons.chevron_right)):null);
          })),
        if(children.isEmpty)const Text('No hay músculos con esa búsqueda.'),
      ]));
    if(!widget.fullPage)return body;
    return PopScope<String>(canPop:!canBack,onPopInvokedWithResult:(didPop,_) {if(!didPop)_back();},
      child:Scaffold(appBar:AppBar(title:Text(parent?.labelEs??'Seleccionar músculo'),
        leading:IconButton(key:const Key('anatomy_back'),tooltip:canBack?'Volver al grupo anterior':'Volver',
          onPressed:canBack?_back:()=>Navigator.pop(context),icon:const Icon(Icons.arrow_back)),
        actions:[TextButton(key:const Key('anatomy_clear'),onPressed:()=>Navigator.pop(context,''),child:const Text('Todos'))]),
        body:SafeArea(top:false,bottom:false,child:body)));
  }
}
