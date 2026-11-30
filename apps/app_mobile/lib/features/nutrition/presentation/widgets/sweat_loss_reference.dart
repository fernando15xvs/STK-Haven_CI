import 'package:core/core/utils/numeric_input.dart';
import 'package:core/features/nutrition/application/hydration_day_context.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/layout/keyboard_field_navigation.dart';

Future<void> showSweatLossReference(BuildContext context) => showDialog<void>(
  context: context, builder: (_) => const _SweatLossDialog());

class _SweatLossDialog extends StatefulWidget {
  const _SweatLossDialog();
  @override
  State<_SweatLossDialog> createState() => _SweatLossDialogState();
}
class _SweatLossDialogState extends State<_SweatLossDialog> {
  final fields = List.generate(5, (_) => TextEditingController());
  final nodes=List.generate(5,(_)=>FocusNode());
  double? rate;
  bool calculated = false;
  @override
  void dispose() {
    for (final field in fields) { field.dispose(); }
    for(final node in nodes){node.dispose();}
    super.dispose();
  }
  void _calculate() {
    FocusManager.instance.primaryFocus?.unfocus();
    final values = fields.take(4).map((e) => NumericInput.parseDecimal(e.text)).toList();
    final minutes = NumericInput.parseInteger(fields[4].text);
    setState(() {
      calculated = true;
      rate = values.any((e) => e == null) || minutes == null ? null :
        SweatLossReference.litersPerHour(beforeKg: values[0]!, afterKg: values[1]!,
          consumedMl: values[2]!, urineMl: values[3]!, minutes: minutes);
    });
  }
  @override
  Widget build(BuildContext context) {
    const labels = ['Peso antes (kg)', 'Peso después (kg)', 'Líquidos consumidos (ml)',
      'Orina durante la sesión (ml; 0 si ninguna)', 'Duración (min)'];
    return AlertDialog(scrollable: true, title: const Text('Pérdidas de líquidos'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Usa mediciones de la misma sesión, con condiciones de pesaje similares. No se guardan ni modifican tus Medidas.'),
        for (var i=0;i<fields.length;i++) Padding(padding: const EdgeInsets.only(top: 12), child: TextField(
          controller: fields[i], focusNode:nodes[i], onSubmitted:(_)=>KeyboardFieldNavigation.next(nodes[i],nodes), keyboardType: TextInputType.numberWithOptions(decimal: i!=4),
          inputFormatters: [NumericDraftFormatter(integer: i==4)],
          textInputAction: i==4?TextInputAction.done:TextInputAction.next,
          decoration: InputDecoration(labelText: labels[i]),
          onChanged: (_) => setState(() { calculated=false; rate=null; }))),
        if(calculated) Padding(padding: const EdgeInsets.only(top:12), child: Text(rate==null?
          'Revisa las mediciones y la duración. No se puede estimar una pérdida fiable.':
          'Pérdida estimada: ${rate!.toStringAsFixed(2)} L/h. No es una meta de bebida ni se añade al total diario.')),
        const SizedBox(height:8),
        const Text('Evita beber más de lo que pierdes. Las pérdidas cambian según la sesión, el clima y la intensidad.'),
      ]), actions: [
        Column(mainAxisSize:MainAxisSize.min,children:[
          KeyboardFieldNavigation(fields:nodes,androidFallback:true),
          Wrap(alignment:WrapAlignment.end,spacing:8,children:[
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
            FilledButton(onPressed: _calculate, child: const Text('Estimar')),
          ]),
        ]),
      ]);
  }
}
