import 'package:flutter/material.dart';
import '../app_colors.dart';
import '../app_card_surface.dart';

class MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final Widget? icon;

  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.subtitle,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final ui = AppUiTokens.of(context);
    return Container(
      padding: EdgeInsets.all(ui.cardPadding),
      decoration: AppCardSurface.decoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[icon!, const SizedBox(width: 8)],
              Flexible(child: Text(label.toUpperCase(), style: AppTypography.labelSmall)),
            ],
          ),
          const SizedBox(height: 8),
          Text(value, style: AppTypography.headlineLarge),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: AppTypography.bodySmall),
          ],
        ],
      ),
    );
  }
}

/// Compact statistical value for use inside a shared card, without nesting a
/// second elevated card. Reusable by all feature screens.
class CompactMetricValue extends StatelessWidget {
  const CompactMetricValue({
    super.key,
    required this.label,
    required this.value,
    required this.spokenLabel,
    this.spokenValue,
    this.valueColor,
  });

  final String label;
  final String value;
  final String spokenLabel;
  final String? spokenValue;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      container: true,
      label: '$spokenLabel: ${spokenValue ?? value}',
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.all(AppUiTokens.of(context).compactPadding.clamp(8.0, 12.0).toDouble()),
          decoration: BoxDecoration(
            color: colors.surfaceHigh,
            borderRadius: BorderRadius.circular(AppUiTokens.of(context).buttonRadius),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                softWrap: true,
                style: AppTypography.headlineMedium.copyWith(
                  color: valueColor ?? colors.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                label,
                softWrap: true,
                style: AppTypography.labelSmall.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small bounded groups of summary tiles. Equalize the height of each row,
/// not the entire page; reflow to one column instead of squeezing content.
/// Consumers own their labels, data, semantics and optional stable keys.
class AppMetricGroup extends StatelessWidget {
  const AppMetricGroup({
    super.key,
    required this.children,
    required this.minTileWidth,
    this.preferredColumns = 2,
    this.gap,
  }) : assert(preferredColumns > 0), assert(minTileWidth > 0);

  final List<Widget> children;
  final double minTileWidth;
  final int preferredColumns;
  final double? gap;

  @override
  Widget build(BuildContext context) {
    final spacing = gap ?? AppUiTokens.of(context).itemGap;
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, double.infinity);
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth.isFinite &&
          constraints.maxWidth >= minTileWidth * scale * preferredColumns +
              spacing * (preferredColumns - 1)
          ? preferredColumns : 1;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < children.length; i += columns) ...[
          if (i > 0) SizedBox(height: spacing),
          if (columns == 1) children[i]
          else IntrinsicHeight(child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) SizedBox(width: spacing),
                Expanded(child: i + j < children.length ? children[i + j] : const SizedBox.shrink()),
              ],
            ],
          )),
        ],
      ]);
    });
  }
}
