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
  });

  final String label;
  final String value;
  final String spokenLabel;
  final String? spokenValue;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      container: true,
      label: '$spokenLabel: ${spokenValue ?? value}',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: colors.surfaceHigh,
            borderRadius: AppRadius.sm_,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                softWrap: true,
                style: AppTypography.headlineMedium.copyWith(
                  color: colors.textPrimary,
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
