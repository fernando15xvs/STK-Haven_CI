import 'package:flutter/material.dart';
import '../app_colors.dart';
import 'app_context_menu.dart';

/// Routes a non-null menu item rather than its index or nullable value. A
/// selected null (e.g. "Todos") is distinct from dismissing the popup, and
/// reordered/removed options cannot silently select a different item.
/// Contextual actions and selectors share the same menu surface.
class AppSelectMenu<T> extends StatefulWidget {
  const AppSelectMenu({super.key,required this.value,required this.items,
    required this.onChanged,this.hint,this.isExpanded=false,this.icon,this.style,this.minHeight=kMinInteractiveDimension,
    this.tooltip='Seleccionar'});
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final Widget? hint,icon;
  final bool isExpanded;
  final TextStyle? style;
  final double minHeight;
  final String tooltip;

  @override
  State<AppSelectMenu<T>> createState() => _AppSelectMenuState<T>();
}

class _AppSelectMenuState<T> extends State<AppSelectMenu<T>> {
  Widget _label(Widget child) {
    // In a popup, let long names wrap rather than silently truncating them.
    if(child is Text && child.data!=null)return Text(child.data!,style:child.style,
      textAlign:child.textAlign,semanticsLabel:child.semanticsLabel,softWrap:true);
    return child;
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final index=items.indexWhere((item)=>item.value==widget.value);
    final active=widget.onChanged!=null&&items.any((item)=>item.enabled);
    final selected=index<0?(widget.hint??const Text('Seleccionar')):items[index].child;
    final title=DefaultTextStyle.merge(style:widget.style??Theme.of(context).textTheme.bodyLarge??const TextStyle(),
      child:Align(alignment:Alignment.centerLeft,widthFactor:1,child:selected));
    return AppContextMenu<DropdownMenuItem<T>>(
      tooltip:widget.tooltip,enabled:active,initialValue:index<0?null:items[index],
      onSelected:(option){
        // Use current widget properties, not the items captured when the
        // menu opened. The parent may replace or disable options on refresh.
        if(mounted && widget.items.any((item)=>item.value==option.value&&item.enabled)){
          widget.onChanged?.call(option.value);
        }
      },
      itemBuilder:(ctx)=>[
        for(var i=0;i<items.length;i++)PopupMenuItem<DropdownMenuItem<T>>(
          enabled:items[i].enabled,value:items[i],
          child:Row(children:[
            Expanded(child:_label(items[i].child)),
            if(i==index)Icon(Icons.check_rounded,color:AppColors.of(ctx).primary),
          ])),
      ],
      child:ConstrainedBox(constraints:BoxConstraints(minHeight:widget.minHeight),
        child:Row(mainAxisSize:widget.isExpanded?MainAxisSize.max:MainAxisSize.min,children:[
          if(widget.isExpanded)Expanded(child:title)else Flexible(fit:FlexFit.loose,child:title),
          const SizedBox(width:4),
          widget.icon??Icon(Icons.expand_more,color:active?AppColors.of(context).textSecondary:Theme.of(context).disabledColor),
        ])),
    );
  }
}

/// Controlled selector; the field layout is shared with other input controls.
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
    return InputDecorator(
      decoration:compact?InputDecoration(labelText:label,isDense:true,
        enabled:onChanged!=null,contentPadding:EdgeInsets.symmetric(horizontal:ui.compactPadding,vertical:ui.itemGap/2)):
        InputDecoration(labelText:label,enabled:onChanged!=null),
      child:AppSelectMenu<T>(key:controlKey,tooltip:label,value:value,items:options,
        isExpanded:true,minHeight:24,onChanged:onChanged),
    );
  }
}

/// Form adapter for controlled editor options. FormField still owns validation,
/// saving and change notification, while the same menu handles selection.
class AppSelectFormField<T> extends StatelessWidget {
  const AppSelectFormField({super.key,this.value,this.initialValue,
    required this.items,required this.onChanged,this.decoration=const InputDecoration(),
    this.isExpanded=true,this.hint,this.validator,this.onSaved});
  final T? value,initialValue;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final bool isExpanded;
  final Widget? hint;
  final FormFieldValidator<T>? validator;
  final FormFieldSetter<T>? onSaved;

  @override
  Widget build(BuildContext context)=>_SynchronizedSelectField<T>(
    initialValue:value??initialValue,validator:validator,onSaved:onSaved,enabled:onChanged!=null,
    builder:(state){
      final selected=state.value;
      return InputDecorator(
        decoration:decoration.copyWith(enabled:onChanged!=null,errorText:state.errorText),
        child:AppSelectMenu<T>(value:selected,items:items,hint:hint,
          tooltip:decoration.labelText??'Seleccionar',isExpanded:isExpanded,minHeight:24,
          onChanged:onChanged==null?null:(next){state.didChange(next);onChanged!(next);}),
      );
    },
  );
}

/// Keep FormField validation and saving aligned with external controlled edits.
class _SynchronizedSelectField<T> extends FormField<T> {
  _SynchronizedSelectField({required super.initialValue,required super.builder,
    super.validator,super.onSaved,super.enabled});

  @override
  FormFieldState<T> createState()=>_SynchronizedSelectFieldState<T>();
}

class _SynchronizedSelectFieldState<T> extends FormFieldState<T> {
  @override
  void didUpdateWidget(covariant _SynchronizedSelectField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if(oldWidget.initialValue!=widget.initialValue)setValue(widget.initialValue);
  }
}
