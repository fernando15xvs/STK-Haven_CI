import 'package:flutter/material.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/domain/models/appearance_settings.dart';
import 'package:gym_tracker/core/theme/app_palette.dart';
import 'package:gym_tracker/core/theme/app_ui_styles.dart';
import 'package:gym_tracker/core/theme/app_font_family.dart';
import 'package:gym_tracker/core/theme/app_typography.dart';

class AppearanceTheme {
  static ThemeMode mode(AppThemeMode mode) => switch (mode) {
    AppThemeMode.dark => ThemeMode.dark,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.system => ThemeMode.system,
  };
  static ThemeData build(AppearanceSettings settings, Brightness brightness) {
    final p = AppColors.from(settings, brightness);
    final ui = AppUiTokens.from(settings.uiStyle);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.accentSeed(settings.accent),
          brightness: brightness,
        ).copyWith(
          primary: p.primary,
          onPrimary: p.onPrimary,
          primaryContainer: p.primarySoft,
          onPrimaryContainer: p.textPrimary,
          surface: p.surface,
          onSurface: p.textPrimary,
          onSurfaceVariant: p.textSecondary,
          error: p.error,
          onError: AppColors.contrast(p.error, Colors.white) >= 4.5
              ? Colors.white
              : Colors.black,
          outline: p.controlBorder,
        );
    final base = ThemeData(
      useMaterial3: true,
      // The stock adaptive switch discards SwitchThemeData on iOS.
      adaptations: const [_AccentSwitchAdaptation()],
      colorScheme: scheme,
      fontFamily: appFontFamilyName(settings.fontFamily),
    );
    // Material and explicit widgets share one semantic typography scale.
    final readableText = AppTypography.materialTextTheme(base.textTheme)
        .apply(bodyColor: p.textPrimary, displayColor: p.textPrimary);
    return base.copyWith(
      extensions: [p, ui],
      scaffoldBackgroundColor: p.background,
      textTheme: readableText,
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: MobileSystemBars.style(brightness),
      ),
      cardTheme: CardThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: p.elevatedCards ? 2 : 0,
        shadowColor: Colors.black.withValues(alpha: .12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ui.cardRadius),
          side: BorderSide(color: p.decorativeCardBorder, width: ui.borderWidth),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ui.buttonRadius),
          side: BorderSide(color: p.surfaceBorder, width: ui.borderWidth),
        ),
        textStyle: readableText.bodyMedium,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: p.primarySoft,
        headerForegroundColor: p.textPrimary,
        headerHeadlineStyle: readableText.headlineMedium,
        headerHelpStyle: readableText.labelMedium,
        dayStyle: readableText.bodyMedium,
        weekdayStyle: readableText.labelMedium,
        yearStyle: readableText.bodyMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ui.cardRadius)),
        rangePickerBackgroundColor: p.surface,
        rangePickerHeaderBackgroundColor: p.primarySoft,
        rangePickerHeaderForegroundColor: p.textPrimary,
        rangeSelectionBackgroundColor: p.primarySoft,
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ui.cardRadius)),
        hourMinuteShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ui.inputRadius)),
        hourMinuteTextStyle: readableText.displayMedium,
        dayPeriodTextStyle: readableText.labelMedium,
        helpTextStyle: readableText.labelMedium,
        dialHandColor: p.primary,
        dialBackgroundColor: p.surfaceHigh,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surfaceHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ui.cardRadius + 4)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surfaceHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(ui.cardRadius + 4)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.surface,
        indicatorColor: p.primarySoft,
        surfaceTintColor: Colors.transparent,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: p.surface,
        indicatorColor: p.primarySoft,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.primary,
        selectionColor: p.primary.withValues(alpha: .28),
        selectionHandleColor: p.primary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ui.inputRadius),
          borderSide: BorderSide(color: p.controlBorder, width: ui.borderWidth),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ui.inputRadius),
          borderSide: BorderSide(color: p.controlBorder, width: ui.borderWidth),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ui.inputRadius),
          borderSide: BorderSide(color: p.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ui.inputRadius),
          borderSide: BorderSide(color: p.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(ui.inputRadius),
          borderSide: BorderSide(color: p.error, width: 2),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ui.buttonRadius),
        ),
        side: BorderSide(color: p.controlBorder, width: ui.borderWidth),
        backgroundColor: p.surface,
        selectedColor: p.primarySoft,
        labelStyle: readableText.bodyMedium,
        secondaryLabelStyle: readableText.bodyMedium?.copyWith(color: p.textPrimary),
        checkmarkColor: p.textPrimary,
      ),
      // Flutter adaptive switches resolve this same theme on iOS and Android.
      // Keep native unselected/disabled geometry; selected state uses the app accent.
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (!states.contains(WidgetState.selected)) return null;
          return states.contains(WidgetState.disabled) ? p.surfaceBorder : p.primary;
        }),
        thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (!states.contains(WidgetState.selected)) return null;
          return states.contains(WidgetState.disabled) ? p.textSecondary : p.onPrimary;
        }),
        overlayColor: WidgetStateProperty.resolveWith<Color?>((states) =>
          states.contains(WidgetState.focused) ? p.primary.withValues(alpha: .24) : null),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) =>
            states.contains(WidgetState.disabled) ? null :
            states.contains(WidgetState.selected) ? p.primaryFaded : p.surfaceHigh),
          foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) =>
            states.contains(WidgetState.disabled) ? null :
            states.contains(WidgetState.selected) ? p.primary : p.textPrimary),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: p.surfaceBorder,
        thickness: 1,
        space: 0,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.primary,
        foregroundColor: p.onPrimary,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ui.buttonRadius),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ui.buttonRadius),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: p.onPrimary,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ui.buttonRadius),
          ),
        ),
      ),
    );
  }
}

/// Preserve the shared palette on iOS while retaining the native switch shape.
class _AccentSwitchAdaptation extends Adaptation<SwitchThemeData> {
  const _AccentSwitchAdaptation();

  @override
  SwitchThemeData adapt(ThemeData theme, SwitchThemeData defaultValue) => defaultValue;
}
