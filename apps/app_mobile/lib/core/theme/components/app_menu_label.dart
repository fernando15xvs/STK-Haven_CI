import 'package:flutter/material.dart';
import '../app_colors.dart';

/// One contextual action label; selection and execution remain with callers.
class AppMenuLabel extends StatelessWidget {
  const AppMenuLabel({super.key, required this.icon, required this.label,
    this.active = false, this.destructive = false, this.enabled = true});
  final IconData icon;
  final String label;
  final bool active, destructive, enabled;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final color = !enabled ? colors.textDisabled : destructive ? colors.error : colors.textPrimary;
    return Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 20, color: !enabled ? colors.textDisabled :
          destructive ? colors.error : active ? colors.primary : colors.textSecondary),
        SizedBox(width: AppUiTokens.of(context).itemGap),
        Flexible(child: Text(label, semanticsLabel: label, style: AppTypography.bodyMedium.copyWith(color: color))),
      ]);
  }
}
