import 'package:flutter/material.dart';
import '../app_colors.dart';

/// Single policy for anchored contextual actions. Callers retain their domain
/// callbacks, disabled states and confirmation dialogs.
class AppContextMenu<T> extends StatelessWidget {
  const AppContextMenu({super.key, required this.itemBuilder, this.onSelected,
    this.initialValue, this.tooltip = 'Más opciones', this.enabled = true,
    this.icon, this.child, this.style, this.iconSize, this.padding, this.constraints});

  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T>? onSelected;
  final T? initialValue;
  final String tooltip;
  final bool enabled;
  final Widget? icon, child;
  final ButtonStyle? style;
  final double? iconSize;
  final EdgeInsetsGeometry? padding;
  /// Legacy trigger bounds; popup width is never set by individual callers.
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    final ui = AppUiTokens.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final width = MediaQuery.sizeOf(context).width;
    final maxWidth = (width - ui.pageHorizontalPadding * 2).clamp(112.0, 280.0).toDouble();
    return PopupMenuButton<T>(
      itemBuilder: itemBuilder, onSelected: onSelected, initialValue: initialValue,
      enabled: enabled, tooltip: tooltip, icon: icon, child: child,
      iconSize: iconSize, padding: padding ?? EdgeInsets.zero,
      style: style ?? IconButton.styleFrom(minimumSize: const Size(48, 48)),
      // Legacy callers supplied trigger-like bounds to the popup itself.
      // All popup bounds now come from the shared policy.
      constraints: BoxConstraints(minWidth: 112, maxWidth: maxWidth),
      position: PopupMenuPosition.under,
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      popUpAnimationStyle: reduced ? AnimationStyle.noAnimation : const AnimationStyle(
        duration: Duration(milliseconds: 120), reverseDuration: Duration(milliseconds: 100),
        curve: Curves.easeOut, reverseCurve: Curves.easeIn),
    );
  }
}
