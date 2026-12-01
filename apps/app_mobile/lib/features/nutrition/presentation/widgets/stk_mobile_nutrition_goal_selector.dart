import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/app_ui_styles.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:core/features/nutrition/application/stk_age_aware_nutrition_plans.dart';
import 'package:flutter/material.dart';

/// The overview shows one goal. Choices live in a separate, cancellable sheet.
class StkMobileNutritionGoalSelector extends StatelessWidget {
  const StkMobileNutritionGoalSelector({
    super.key, required this.audience, required this.selected,
    required this.onSelected, this.onOpenAdultPlanner, this.hasConfirmedGoal = true, this.embedded = false,
  });
  final StkNutritionAudience audience;
  final StkNutritionIntent selected;
  final ValueChanged<StkNutritionIntent> onSelected;
  final VoidCallback? onOpenAdultPlanner;
  final bool hasConfirmedGoal;
  final bool embedded;

  String _label(StkNutritionIntent intent) => audience.isAdolescent
      ? switch (intent) {
        StkNutritionIntent.maintenance => 'Energía y bienestar',
        StkNutritionIntent.volume => 'Fuerza y recuperación',
        StkNutritionIntent.deficit => 'Hábitos saludables',
      } : StkAgeAwareNutritionPlans.label(intent);

  String _summary(StkNutritionIntent intent) => audience.isAdolescent
      ? switch (intent) {
        StkNutritionIntent.maintenance => 'Comidas variadas y energía suficiente para crecer.',
        StkNutritionIntent.volume => 'Entrena fuerza, aliméntate bien y recupérate.',
        StkNutritionIntent.deficit => 'Hábitos y bienestar, sin dietas restrictivas.',
      } : switch (intent) {
        StkNutritionIntent.maintenance => 'Equilibrio entre alimentación y recuperación.',
        StkNutritionIntent.volume => 'Alimentación suficiente para progresar con fuerza.',
        StkNutritionIntent.deficit => 'Hábitos sostenibles y ajustes graduales.',
      };

  bool get _canChoose => audience != StkNutritionAudience.under15 &&
      audience != StkNutritionAudience.unknownAge;

  Future<void> _choose(BuildContext context) async {
    final result = await BottomActionSheet.open<StkNutritionIntent>(context: context, showClose: true, builder: (sheet) => SafeArea(top: false,
        child: SingleChildScrollView(padding: AppUiTokens.of(sheet).pageInsets(),
          child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(audience.isAdolescent ? 'Mi enfoque' : 'Elegir objetivo',
                style: Theme.of(sheet).textTheme.titleLarge),
              for (final intent in StkNutritionIntent.values)
                ListTile(
                  key: ValueKey('stk_mobile_goal_${intent.name}'),
                  title: Text(_label(intent)), subtitle: Text(_summary(intent)),
                  trailing: selected == intent && hasConfirmedGoal
                    ? Icon(Icons.check_circle_outline, color: Theme.of(sheet).colorScheme.primary) : null,
                  onTap: () => Navigator.pop(sheet, intent),
                ),
              TextButton(onPressed: () => Navigator.pop(sheet), child: const Text('Cancelar')),
            ]))));
    if (context.mounted && result != null) onSelected(result);
  }

  @override
  Widget build(BuildContext context) {
    final ui = AppUiTokens.of(context);
    final typography = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final content = Column(key: const ValueKey('stk_mobile_nutrition_goal_selector'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(audience.isAdolescent ? 'Mi enfoque' : 'Tu objetivo',
            style: typography.titleMedium)),
          if (_canChoose) TextButton(
            key: const ValueKey('stk_mobile_change_goal'),
            onPressed: () => _choose(context),
            child: Text(hasConfirmedGoal ? 'Cambiar' : 'Elegir')),
        ]),
        Text(!_canChoose
          ? (audience == StkNutritionAudience.under15 ? 'Orientación no disponible' : 'Hábitos saludables')
          : hasConfirmedGoal ? _label(selected) : 'Elige tu objetivo',
          style: typography.headlineSmall),
        SizedBox(height: ui.itemGap),
        Text(!_canChoose
          ? (audience == StkNutritionAudience.under15 ? 'STK Haven está diseñado para personas de 15 años o más.' : 'Completa tu edad en Perfil para adaptar la orientación.')
          : hasConfirmedGoal ? _summary(selected) : 'Usaremos tus datos existentes para preparar una referencia.',
          key: const ValueKey('stk_mobile_goal_summary'),
          style: typography.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        if (audience.canUseAdultPlanner && onOpenAdultPlanner != null)
          TextButton.icon(key: const ValueKey('stk_mobile_open_adult_planner'),
            onPressed: onOpenAdultPlanner, icon: const Icon(Icons.calculate_outlined),
            label: const Text('Revisar mi plan')),
      ]);
    return embedded ? content : PremiumCard(child: content);
  }
}
