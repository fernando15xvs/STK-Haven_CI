import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../app_colors.dart';
import '../app_date_text.dart';
import 'app_search_field.dart';
import 'bottom_action_sheet.dart';

/// Read-only dated selection with stable IDs and lazily built calendar groups.
class AppHistoryPicker<T> extends StatefulWidget {
  const AppHistoryPicker({super.key,required this.title,required this.items,
    required this.selectedId,required this.idOf,required this.dateOf,
    required this.titleOf,required this.subtitleOf,required this.searchOf,
    this.contextLabel});
  final String title,selectedId;
  final String? contextLabel;
  final List<T> items;
  final String Function(T) idOf,titleOf,subtitleOf,searchOf;
  final DateTime Function(T) dateOf;
  static Future<String?> show<E>(BuildContext context,{required AppHistoryPicker<E> picker}) =>
    BottomActionSheet.open<String>(context:context,builder:(_)=>picker);
  @override
  State<AppHistoryPicker<T>> createState()=>_AppHistoryPickerState<T>();
}
class _AppHistoryPickerState<T> extends State<AppHistoryPicker<T>> {
  final _controller=TextEditingController();
  final _scroll=ScrollController();
  @override
  void dispose(){_controller.dispose();_scroll.dispose();super.dispose();}
  String _normalize(String value)=>value.toLowerCase().trim().replaceAll('á','a')
    .replaceAll('é','e').replaceAll('í','i').replaceAll('ó','o').replaceAll('ú','u').replaceAll('ü','u');
  String _dateSearch(DateTime value){
    final d=value.toLocal();
    return '${AppDateText.full(d)} ${d.day.toString().padLeft(2,'0')}/${d.month.toString().padLeft(2,'0')}/${d.year}';
  }
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final query=_normalize(_controller.text);
    final rows=widget.items.where((item)=>_normalize('${widget.searchOf(item)} ${_dateSearch(widget.dateOf(item))}').contains(query)).toList();
    final media=MediaQuery.of(context);
    final available=math.max(100.0,media.size.height-media.viewInsets.bottom-media.padding.top-media.padding.bottom);
    final height=math.min(math.max(96.0,available*.42),math.max(96.0,rows.length*110.0));
    return AppSheetFrame(title:widget.title,onClose:()=>Navigator.pop(context),maxHeightFraction:.78,
      content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(widget.contextLabel!=null)Text(widget.contextLabel!,style:AppTypography.bodySmall),
        SizedBox(height:ui.itemGap),
        AppSearchField(controller:_controller,hint:'Buscar fecha o rutina',onChanged:(_){
          if(_scroll.hasClients)_scroll.jumpTo(0);
          setState((){});
        }),
        SizedBox(height:ui.itemGap),
        if(rows.isEmpty)const Padding(padding:EdgeInsets.symmetric(vertical:16),child:Text('Sin coincidencias. Prueba otra fecha o rutina.'))
        else SizedBox(height:height,child:ListView.builder(
          key:const ValueKey('app_history_picker_list'),controller:_scroll,primary:false,
          keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
          itemCount:rows.length,itemBuilder:(context,index){
            final item=rows[index],date=widget.dateOf(item).toLocal();
            final month=AppDateText.monthYear(date);
            final group=index==0||AppDateText.monthYear(widget.dateOf(rows[index-1]))!=month;
            final id=widget.idOf(item),selected=id==widget.selectedId;
            return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              if(group)Padding(padding:EdgeInsets.symmetric(vertical:ui.itemGap/2),
                child:Text(month,style:AppTypography.labelMedium)),
              ListTile(key:ValueKey('history_pick_$id'),contentPadding:EdgeInsets.zero,
                selected:selected,title:Text(widget.titleOf(item)),
                subtitle:Text('${AppDateText.short(date)} · ${AppDateText.clock(date.hour*60+date.minute)}\n${widget.subtitleOf(item)}${selected?' · Seleccionada':''}'),
                trailing:Icon(selected?Icons.check_circle_outline:Icons.radio_button_unchecked),
                onTap:()=>Navigator.pop(context,id)),
              const Divider(height:1),
            ]);
          })),
      ]));
  }
}
