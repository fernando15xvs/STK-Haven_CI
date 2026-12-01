import 'package:core/core/utils/numeric_input.dart';
import 'package:flutter/material.dart';
import '../../layout/keyboard_field_navigation.dart';
import '../../layout/mobile_content_frame.dart';

/// The two rest editors share syntax, focus, validation and route lifetime.
/// Each caller supplies its own limits and mutation; Done only hides the IME.
class NumericDurationDialog extends StatefulWidget {
  const NumericDurationDialog({super.key,required this.title,required this.label,
    required this.helper,required this.maxSeconds,required this.actionLabel,this.initialSeconds,this.unitLabel='segundos',this.minValue=1});
  final String title,label,helper,actionLabel;
  final int maxSeconds,minValue;
  final String unitLabel;
  final int? initialSeconds;

  static Future<int?> show(BuildContext context,{required String title,required String label,
    required String helper,required int maxSeconds,required String actionLabel,int? initialSeconds,String unitLabel='segundos',int minValue=1}) =>
    showDialog<int>(context:context,barrierDismissible:false,builder:(_)=>NumericDurationDialog(
      title:title,label:label,helper:helper,maxSeconds:maxSeconds,actionLabel:actionLabel,
      initialSeconds:initialSeconds,unitLabel:unitLabel,minValue:minValue));

  @override
  State<NumericDurationDialog> createState()=>_NumericDurationDialogState();
}

class _NumericDurationDialogState extends State<NumericDurationDialog> {
  final _formKey=GlobalKey<FormState>();
  final _focus=FocusNode();
  late final _controller=TextEditingController(text:widget.initialSeconds?.toString()??'');
  @override
  void dispose(){_focus.dispose();_controller.dispose();super.dispose();}

  void _apply(){
    if(_formKey.currentState?.validate()!=true)return;
    final value=NumericInput.parseInteger(_controller.text);
    MobileKeyboard.dismiss();
    Navigator.pop(context,value);
  }

  Future<void> _close() async {
    if(_controller.text != (widget.initialSeconds?.toString()??'')) {
      final discard=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:const Text('Descartar cambios'),content:const Text('El valor no se guardará.'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Seguir editando')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Descartar'))],
      ));
      if(discard!=true)return;
    }
    if(mounted)Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context)=>PopScope<int>(canPop:false,
    onPopInvokedWithResult:(didPop,_) {if(!didPop)_close();},child:AlertDialog(
    scrollable:true,
    title:Row(children:[Expanded(child:Text(widget.title)),IconButton(tooltip:'Cerrar',onPressed:_close,icon:const Icon(Icons.close))]),
    content:Form(key:_formKey,child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextFormField(controller:_controller,focusNode:_focus,autofocus:true,
        keyboardType:TextInputType.number,textInputAction:TextInputAction.done,
        inputFormatters:const [NumericDraftFormatter(integer:true)],
        decoration:InputDecoration(labelText:widget.label,helperText:widget.helper,helperMaxLines:3),
        validator:(text){
          final value=NumericInput.parseInteger(text??'');
          return value==null||value<widget.minValue||value>widget.maxSeconds?'Introduce entre ${widget.minValue} y ${widget.maxSeconds} ${widget.unitLabel}':null;
        }),
      KeyboardFieldNavigation(fields:[_focus],keyboardVisible:MobileKeyboard.isVisible(context)),
    ])),
    actions:[
      SizedBox(width:double.infinity,child:FilledButton(onPressed:_apply,child:Text(widget.actionLabel))),
    ],
  ));
}
