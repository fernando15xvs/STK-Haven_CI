import 'package:flutter/material.dart';
import '../app_colors.dart';

/// Optional visual separators only; never use for focus or input boundaries.
class AppDecorativeDivider extends StatelessWidget {
  const AppDecorativeDivider({super.key});
  @override
  Widget build(BuildContext context) => AppColors.of(context).showCardBorders
      ? const Divider(height: 1)
      : SizedBox(height: AppUiTokens.of(context).itemGap / 2);
}

/// Equal, compact secondary actions. Wrap at larger text sizes, not clip.
class AppSummaryActions extends StatelessWidget {
  const AppSummaryActions({super.key, required this.onEdit, required this.onHistory});
  final VoidCallback? onEdit, onHistory;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, limits) {
    final edit = TextButton.icon(onPressed: onEdit,
        icon: const Icon(Icons.edit_outlined), label: const Text('Editar'));
    final history = TextButton.icon(onPressed: onHistory,
        icon: const Icon(Icons.history), label: const Text('Ver historial'));
    final gap = AppUiTokens.of(context).itemGap / 2;
    final stacked = limits.maxWidth < 320 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    return stacked
        ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [edit, history])
        : Row(children: [Expanded(child: edit), SizedBox(width: gap), Expanded(child: history)]);
  });
}

/// Same metric header geometry for interactive and read-only tiles.
class AppMetricHeader extends StatelessWidget {
  const AppMetricHeader({super.key, required this.icon, required this.title, this.action});
  final IconData icon;
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Row(children: [
      Icon(icon, color: AppColors.of(context).primary, size: 21),
      const SizedBox(width: AppSpacing.xs),
      Expanded(child: Text(title, style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.w600))),
      if (action != null) action!,
    ]),
  );
}

/// Neutral representation of a recorded proportion; no goal advice.
class AppRecordedProgress extends StatelessWidget {
  const AppRecordedProgress({super.key, required this.value, required this.label});
  final double? value;
  final String label;
  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final recorded = value;
    return Semantics(label: label, value: recorded == null ? null : "${(recorded.clamp(0.0, 1.0)*100).round()}%", child: ExcludeSemantics(
      child: LinearProgressIndicator(
        value: (value ?? 0).clamp(0.0, 1.0).toDouble(),
        minHeight: 6, borderRadius: BorderRadius.circular(AppRadius.full),
        color: colors.primary, backgroundColor: colors.surfaceBorder,
      ),
    ));
  }
}
