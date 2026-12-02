import 'package:flutter/material.dart';

/// One compact selector using global InputDecoration and dropdown theme.
/// Controlled by the parent, including resets while a sheet is open.
class AppFilterField<T> extends StatelessWidget {
  const AppFilterField({super.key,required this.label,required this.value,
    required this.options,required this.onChanged});
  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> options;
  final ValueChanged<T?>? onChanged;
  @override
  Widget build(BuildContext context)=>InputDecorator(
    decoration:InputDecoration(labelText:label),
    child:DropdownButtonHideUnderline(child:DropdownButton<T>(
      isExpanded:true,isDense:true,value:value,items:options,
      hint:options.where((o)=>o.value==null).firstOrNull?.child,
      onChanged:onChanged,
    )),
  );
}
