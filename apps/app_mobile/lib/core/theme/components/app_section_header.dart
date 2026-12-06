import 'package:flutter/material.dart';
import '../app_colors.dart';

/// One heading hierarchy for primary content sections. Actions reflow at
/// narrow widths or larger text sizes; the caller owns page insets.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ui = AppUiTokens.of(context);
    final colors = AppColors.of(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(header: true, child: Text(title, style: AppTypography.headlineMedium)),
        if (subtitle != null) ...[
          SizedBox(height: ui.itemGap / 3),
          Text(subtitle!, style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
        ],
      ],
    );
    if (trailing == null) return heading;
    return LayoutBuilder(builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final inline = constraints.maxWidth >= 270 * scale &&
          scale <= 1.3;
      if (inline) {
        return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: heading),
          SizedBox(width: ui.itemGap),
          trailing!,
        ]);
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        heading,
        SizedBox(height: ui.itemGap),
        Align(alignment: Alignment.centerRight, child: trailing!),
      ]);
    });
  }
}
