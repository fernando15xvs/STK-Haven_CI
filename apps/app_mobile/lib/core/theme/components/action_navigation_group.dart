import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import '../app_card_surface.dart';

/// Shared card paint (including relief), with Material ink inside.
class ActionNavigationGroup extends StatelessWidget {
  const ActionNavigationGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final tokens = AppUiTokens.of(context);
    return DecoratedBox(decoration:AppCardSurface.decoration(context),child:Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        side: BorderSide(color: colors.decorativeCardBorder, width: tokens.borderWidth),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, color: colors.surfaceBorder,
              indent: children[i] is ActionNavigationTile &&
                  children[i - 1] is ActionNavigationTile &&
                  (children[i] as ActionNavigationTile).compact ==
                      (children[i - 1] as ActionNavigationTile).compact
                ? tokens.cardPadding + (children[i] as ActionNavigationTile).leadingWidth + AppSpacing.sm
                : 0,
              endIndent: tokens.cardPadding,
            ),
            children[i],
          ],
        ],
      ),
    ));
  }
}

/// Normal navigation follows the chosen accent. Neutral is available for
/// contexts where an action should not compete with a primary affordance.
enum ActionNavigationTone { accent, neutral }

/// Full-width Material action with feedback and wrapping text.
class ActionNavigationTile extends StatelessWidget {
  const ActionNavigationTile({
    super.key, required this.icon, required this.title, this.subtitle, this.value, this.compact=false,
    this.tone = ActionNavigationTone.accent, required this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final bool compact;
  final ActionNavigationTone tone;
  final VoidCallback? onTap;
  double get leadingWidth => compact ? 22 : 40;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final tokens = AppUiTokens.of(context);
    final enabled = onTap != null;
    final actionColor = !enabled ? colors.textDisabled :
        tone == ActionNavigationTone.accent ? colors.primary : colors.textSecondary;
    return Semantics(
      button: true,
      enabled: enabled,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.cardPadding, vertical:compact?tokens.compactPadding/2:tokens.itemGap),
            child: LayoutBuilder(builder: (context, constraints) => Row(children: [
              if (compact) Icon(icon, size: leadingWidth, color: actionColor) else Container(
                width: leadingWidth, height: leadingWidth,
                decoration: BoxDecoration(
                  color: enabled && tone == ActionNavigationTone.accent ? colors.primaryFaded : colors.surfaceHigh,
                  borderRadius: BorderRadius.circular(tokens.buttonRadius),
                ),
                child: Icon(icon, color: actionColor,
                  size: 22),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: (compact?AppTypography.bodyMedium:AppTypography.headlineSmall).copyWith(
                    color: enabled ? colors.textPrimary : colors.textDisabled)),
                  if (subtitle != null) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    Text(subtitle!, style: AppTypography.bodySmall.copyWith(
                      color: enabled ? colors.textSecondary : colors.textDisabled)),
                  ],
                ],
              )),
              // A bounded, intrinsic trailing value is not a second flex
              // sibling. The title consumes all remaining space; every
              // chevron remains at the trailing edge even with short values.
              if (value != null && value!.isNotEmpty) ...[
                SizedBox(width: tokens.itemGap),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth:
                    (constraints.maxWidth * 0.32).clamp(0.0, 160.0).toDouble()),
                  child: Text(value!, textAlign: TextAlign.end, softWrap: true,
                    style: AppTypography.bodySmall.copyWith(color: actionColor)),
                ),
              ],
              const SizedBox(width: AppSpacing.xs),
              Icon(Icons.chevron_right, size: 20,
                color: enabled ? colors.textSecondary : colors.textDisabled),
            ])),
          ),
        ),
      ),
    );
  }
}

class ActionSectionHeading extends StatelessWidget {
  const ActionSectionHeading(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Semantics(
      header: true,
      child: Text(title.toUpperCase(), style: AppTypography.labelMedium.copyWith(
        color: AppColors.of(context).textSecondary)),
    ),
  );
}
