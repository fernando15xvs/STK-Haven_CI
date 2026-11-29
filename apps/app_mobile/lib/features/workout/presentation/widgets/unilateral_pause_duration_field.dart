import 'package:core/features/profile/application/unilateral_rest_choices.dart';
import 'package:flutter/material.dart';
import 'package:core/core/utils/numeric_input.dart';
import 'package:gym_tracker/core/layout/keyboard_field_navigation.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';

/// Reused by routine setup and the in-workout unilateral editor.
/// Zero belongs to the "Directo" mode and is handled by the parent; positive
/// durations are displayed and customized here without changing saved data.
class UnilateralPauseDurationField extends StatelessWidget {
  const UnilateralPauseDurationField({
    super.key,
    required this.seconds,
    required this.onChanged,
    required this.keyPrefix,
  });

  final int seconds;
  final ValueChanged<int> onChanged;
  final String keyPrefix;

  static String formatSeconds(int value) {
    if (value < 60) return '$value s';
    final minutes = value ~/ 60;
    final seconds = value % 60;
    return seconds == 0
        ? '$minutes min'
        : '$minutes min $seconds s';
  }

  Future<void> _customize(BuildContext context) async {
    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) => _PauseDurationDialog(
        seconds: seconds, keyboardVisible: MobileKeyboard.isVisible(dialogContext)),
    );
    if (context.mounted && result != null) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final options = <int>{
      15,
      ...UnilateralRestChoices.forSelected(seconds),
      seconds,
    }.where((value) => value > 0).toList()
      ..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<int>(
          key: ValueKey('${keyPrefix}_duration_$seconds'),
          initialValue: seconds,
          decoration: const InputDecoration(
            labelText: 'Pausa antes del otro lado',
          ),
          items: options.map((value) => DropdownMenuItem<int>(
            value: value,
            child: Text(formatSeconds(value)),
          )).toList(growable: false),
          onChanged: (value) {
            if (value != null) onChanged(value);
          },
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            key: ValueKey('${keyPrefix}_custom'),
            onPressed: () => _customize(context),
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: const Text('Personalizar'),
          ),
        ),
      ],
    );
  }
}

/// Route-owned controllers/focus survive the closing animation.
class _PauseDurationDialog extends StatefulWidget {
  const _PauseDurationDialog({required this.seconds,required this.keyboardVisible});
  final int seconds;
  final bool keyboardVisible;
  @override
  State<_PauseDurationDialog> createState()=>_PauseDurationDialogState();
}

class _PauseDurationDialogState extends State<_PauseDurationDialog> {
  final _formKey=GlobalKey<FormState>();
  final _focus=FocusNode();
  late final _controller=TextEditingController(text:'${widget.seconds}');
  @override
  void dispose(){_focus.dispose();_controller.dispose();super.dispose();}
  void _apply(){
    if(_formKey.currentState?.validate()!=true)return;
    Navigator.pop(context,NumericInput.parseInteger(_controller.text));
  }
  @override
  Widget build(BuildContext context)=>AlertDialog(
    scrollable:true,
    title:Text('Pausa entre lados',style:AppTypography.headlineMedium),
    content:Form(key:_formKey,child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextFormField(
        controller:_controller,focusNode:_focus,autofocus:true,
        keyboardType:TextInputType.number,textInputAction:TextInputAction.done,
        inputFormatters:const [NumericDraftFormatter(integer:true)],
        decoration:const InputDecoration(labelText:'Duración en segundos',helperText:'Entre 1 s y 10 min'),
        validator:(value){
          final parsed=NumericInput.parseInteger(value??'');
          return parsed==null||parsed<1||parsed>600?'Introduce entre 1 y 600 segundos':null;
        },
      ),
      KeyboardFieldNavigation(fields:[_focus],keyboardVisible:widget.keyboardVisible),
    ])),
    actions:[
      TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancelar')),
      FilledButton(onPressed:_apply,child:const Text('Aplicar')),
    ],
  );
}
