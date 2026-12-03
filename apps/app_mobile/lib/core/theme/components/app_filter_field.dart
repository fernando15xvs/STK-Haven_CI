import 'package:flutter/material.dart';
import '../app_colors.dart';

/// Controlled selector. The default keeps existing form geometry; compact
/// is opt-in for browsing filters, never for settings or record editors.
class AppFilterField<T> extends StatelessWidget {
  const AppFilterField({super.key,required this.label,required this.value,
    required this.options,required this.onChanged,this.compact=false,this.controlKey});
  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> options;
  final ValueChanged<T?>? onChanged;
  final bool compact;
  final Key? controlKey;
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final safeValue=options.any((o)=>o.value==value)?value:null;
    return InputDecorator(
      decoration:compact?InputDecoration(labelText:label,isDense:true,
        contentPadding:EdgeInsets.symmetric(horizontal:ui.compactPadding,vertical:ui.itemGap)):
        InputDecoration(labelText:label),
      child:DropdownButtonHideUnderline(child:DropdownButton<T>(
        key:controlKey,isExpanded:true,isDense:!compact||MediaQuery.textScalerOf(context).scale(14)<=19,
        itemHeight:compact?null:kMinInteractiveDimension,value:safeValue,items:options,
        hint:options.where((o)=>o.value==null).firstOrNull?.child,
        onChanged:onChanged,
      )),
    );
  }
}
