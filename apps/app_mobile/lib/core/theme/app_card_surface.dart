import 'package:flutter/material.dart';
import 'app_palette.dart';
import 'app_ui_styles.dart';

/// Shared paint only: relief does not affect layout dimensions.
class AppCardSurface {
  const AppCardSurface._();
  static BoxDecoration decoration(BuildContext context, {
    Color? background, Color? border, bool decorativeBorder = false,
  }) {
    final palette = AppColors.of(context);
    final tokens = AppUiTokens.of(context);
    return BoxDecoration(
      color: background ?? palette.surface,
      borderRadius: BorderRadius.circular(tokens.cardRadius),
      border: Border.all(color: palette.cardBorder(border, decorative: decorativeBorder),
        width: tokens.borderWidth),
      boxShadow: palette.shadows,
    );
  }
}

