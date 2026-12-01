import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/app_ui_styles.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A compact, shared menu placed inside each analytical tab header.
/// The selected window is owned exclusively by timeFilterProvider.
class CompactProgressPeriodSelector extends ConsumerWidget {
  const CompactProgressPeriodSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(timeFilterProvider);
    final colors = AppColors.of(context);
    final tokens = AppUiTokens.of(context);
    return AppContextMenu<TimeFilter>(
      key: const ValueKey('progress_shared_period'),
      tooltip: 'Seleccionar período de análisis',
      initialValue: selected,
      onSelected: (period) =>
          ref.read(timeFilterProvider.notifier).setFilter(period),
      itemBuilder: (_) => [
        for (final option in TimeFilter.values)
          PopupMenuItem<TimeFilter>(
            value: option,
            child: Text('${option.label} · ${option.description}'),
          ),
      ],
      child: Semantics(
        button: true,
        label: 'Período de análisis: ${selected.label}. ${selected.description}. Cambiar período',
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
          decoration: BoxDecoration(
            color: colors.surfaceHigh,
            borderRadius: BorderRadius.circular(tokens.buttonRadius),
            border: Border.all(
              color: colors.surfaceBorder, width: tokens.borderWidth),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.calendar_today_outlined,
                  color: colors.textSecondary, size: 17),
              const SizedBox(width: 6),
              Text(
                selected.label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontVariations: const [FontVariation('wght', 700)],
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 3),
              Icon(Icons.keyboard_arrow_down_rounded,
                  color: colors.textSecondary, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
