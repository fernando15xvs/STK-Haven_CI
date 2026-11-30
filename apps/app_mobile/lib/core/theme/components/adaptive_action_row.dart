import 'package:flutter/material.dart';
import '../app_colors.dart';

/// Shared adaptive action layout for cards and forms throughout Mobile.
class AdaptiveActionRow extends StatelessWidget {
  const AdaptiveActionRow({super.key, required this.children,
    this.weights = const [], this.minimumHorizontalWidth = 280});
  final List<Widget> children;
  final List<int> weights;
  final double minimumHorizontalWidth;

  static ButtonStyle filledStyle(BuildContext context) {
    final colors = AppColors.of(context);
    return FilledButton.styleFrom(
      backgroundColor: colors.primary, foregroundColor: colors.onPrimary,
      minimumSize: const Size(48,48),
      padding: const EdgeInsets.symmetric(horizontal: 8,vertical: 10),
      textStyle: AppTypography.bodySmall,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppUiTokens.of(context).buttonRadius)),
    );
  }

  static ButtonStyle outlinedStyle(BuildContext context) {
    final colors = AppColors.of(context);
    final ui = AppUiTokens.of(context);
    return OutlinedButton.styleFrom(
      foregroundColor: colors.primary, minimumSize: const Size(48,48),
      padding: const EdgeInsets.symmetric(horizontal: 8,vertical: 10),
      textStyle: AppTypography.bodySmall,
      side: BorderSide(color: colors.surfaceBorder, width: ui.borderWidth),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ui.buttonRadius)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gap = AppUiTokens.of(context).itemGap;
    return LayoutBuilder(builder: (context, constraints) {
      final horizontal = constraints.maxWidth.isFinite &&
          constraints.maxWidth >= minimumHorizontalWidth &&
          MediaQuery.textScalerOf(context).scale(13) <= 16.25;
      if (!horizontal) return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final (index, child) in children.indexed) ...[
          if (index > 0) SizedBox(height: gap), child,
        ]]);
      return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) SizedBox(width: gap),
          Expanded(flex: weights.length == children.length ? weights[index] : 1, child: child),
        ],
      ]);
    });
  }
}
