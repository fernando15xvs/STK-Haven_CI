import 'package:flutter/material.dart';
import '../app_colors.dart';
import 'premium_card.dart';

/// Compact, shared navigation summary. Detailed calendars and actions belong
/// to the destination; the card never computes business state.
class OrganizerSummaryCard extends StatelessWidget {
  const OrganizerSummaryCard({
    super.key,
    required this.icon,
    required this.title,
    required this.name,
    required this.onTap,
    this.subtitle,
    this.detail,
    this.actionKey,
  });

  final IconData icon;
  final String title, name;
  final String? subtitle, detail;
  final VoidCallback onTap;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ui = AppUiTokens.of(context);
    final secondary = AppTypography.bodySmall.copyWith(color: colors.textSecondary);
    return PremiumCard(
      key: actionKey,
      padding: ui.compactCardInsets,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
        child: Row(
          children: [
            Icon(icon, color: colors.primary),
            SizedBox(width: ui.itemGap),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: secondary),
                  Text(name, style: AppTypography.headlineSmall.copyWith(
                    color: colors.textPrimary)),
                  if (subtitle != null) Text(subtitle!, style: secondary),
                  if (detail != null) Text(detail!, style: secondary),
                ],
              ),
            ),
            SizedBox(width: ui.itemGap),
            Icon(Icons.chevron_right, color: colors.textSecondary),
          ],
        ),
      ),
    );
  }
}
