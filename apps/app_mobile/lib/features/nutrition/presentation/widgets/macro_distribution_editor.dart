import 'package:core/domain/models/macro_distribution.dart';
import 'package:core/domain/models/nutrition_goal_plan.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/app_ui_styles.dart';

/// A local draft. Only the parent may persist after checking current access.
class MacroDistributionEditor extends StatefulWidget {
  const MacroDistributionEditor({super.key, required this.plan,
    required this.initial, required this.onConfirm, required this.onCancel, this.saving = false});
  final NutritionGoalPlan plan;
  final MacroDistribution? initial;
  final ValueChanged<MacroDistribution> onConfirm;
  final VoidCallback onCancel;
  final bool saving;

  @override
  State<MacroDistributionEditor> createState() => _MacroDistributionEditorState();
}

class _MacroDistributionEditorState extends State<MacroDistributionEditor> {
  late int _protein;
  late int _fat;

  @override
  void initState() {
    super.initState();
    final value = widget.initial;
    _protein = value == null ? 20 :
        (value.proteinG * 400 / value.energy).round().clamp(10, 35).toInt();
    _fat = value == null ? 25 :
        (value.fatG * 900 / value.energy).round().clamp(20, 35).toInt();
  }

  @override
  Widget build(BuildContext context) {
    final ui = AppUiTokens.of(context);
    final text = Theme.of(context).textTheme;
    final preview = MacroDistribution.fromPercentages(widget.plan.estimate,
      widget.plan.ageYears, proteinPercent: _protein, fatPercent: _fat);
    final carbs = 100 - _protein - _fat;
    Widget control(String label, int value, int min, int max, ValueChanged<int> change) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('$label · $value %', style: text.titleMedium),
        Slider(value: value.toDouble(), min: min.toDouble(), max: max.toDouble(),
          divisions: max - min, label: '$value %', onChanged: widget.saving ? null : (v) => change(v.round())),
      ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('Personalizar distribución', style: text.titleLarge),
        Text('Ajusta las proporciones de referencia. La energía del plan no cambia.', style: text.bodyMedium),
        SizedBox(height: ui.itemGap),
        PremiumCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          control('Proteínas', _protein, MacroDistribution.proteinPercentLow, MacroDistribution.proteinPercentHigh,
            (v) => setState(() => _protein = v)),
          control('Grasas', _fat, MacroDistribution.fatPercentLow, MacroDistribution.fatPercentHigh,
            (v) => setState(() => _fat = v)),
          Text('Carbohidratos · $carbs %', style: text.titleMedium),
          const Text('Se ajustan al porcentaje restante.'),
          if (preview == null) Text('Esta combinación no encaja en los rangos generales o en el rango energético guardado. Ajusta los porcentajes.',
            style: text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
          if (preview != null) ...[
            const Divider(),
            Text('${preview.energy} kcal estimadas', style: text.headlineSmall),
            Text('Proteínas: ${preview.proteinG} g · Carbohidratos: ${preview.carbsG} g · Grasas: ${preview.fatG} g'),
            const Text('Gramos aproximados; el redondeo puede variar los porcentajes ligeramente.'),
          ],
        ])),
        SizedBox(height: ui.itemGap),
        FilledButton(onPressed: preview == null || widget.saving ? null : () => widget.onConfirm(preview),
          child: Text(widget.saving ? 'Guardando…' : 'Guardar referencia')),
        TextButton(onPressed: widget.saving ? null : widget.onCancel, child: const Text('Cancelar')),
      ]);
  }
}
