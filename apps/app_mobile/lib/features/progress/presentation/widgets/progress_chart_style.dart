import 'package:intl/intl.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'dart:math' as math;

import 'package:core/domain/models/settings_state.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';

/// Chart text resolves the selected bundled font from ThemeData.
class ProgressChartStyle {
  ProgressChartStyle._();

  static TextStyle axisText(BuildContext context) =>
      AppTypography.labelLarge.copyWith(
        fontFamily: Theme.of(context).textTheme.labelLarge?.fontFamily ?? 'Outfit',
        color: AppColors.of(context).textSecondary,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle tooltipText(BuildContext context) =>
      AppTypography.bodyMedium.copyWith(
        fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily ?? 'Outfit',
        color: AppColors.of(context).textPrimary,
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation('wght', 600)],
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  /// A shared tooltip size avoids clipped date/weight at 160% text scale.
  static const double tooltipMaxContentWidth = 184;
  static const double tooltipMargin = 14;
  static const EdgeInsets tooltipPadding =
      EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs);

  /// Shared selection indicator: a neutral dashed vertical guide and an
  /// outlined point visible on bright/dark/OLED surfaces. The tooltip stays
  /// offset from the touched point instead of hiding its position.
  static List<TouchedSpotIndicatorData> selectedIndicators(
    BuildContext context,
    List<int> indexes,
  ) => [
        for (var i = 0; i < indexes.length; i++)
          TouchedSpotIndicatorData(
            FlLine(
              color: AppColors.of(context).textSecondary,
              strokeWidth: 1.5,
              dashArray: const [4, 4],
            ),
            FlDotData(
              show: true,
              getDotPainter: (spot, percent, barData, index) =>
                  FlDotCirclePainter(
                radius: 5,
                color: AppColors.of(context).surfaceHigh,
                strokeWidth: 2.5,
                strokeColor: AppColors.of(context).primary,
              ),
            ),
          ),
      ];

  static Color tooltipBackground(BuildContext context) =>
      AppColors.of(context).surfaceHigh;

  static Color gridColor(BuildContext context) =>
      AppColors.of(context).surfaceBorder.withValues(alpha: 0.7);

  static String date(DateTime date) =>
      AppDateText.short(date);

  static String detailedDate(DateTime date) =>
      '${AppDateText.short(date)} ${date.toLocal().year}';

  static String calendarMonth(DateTime date) =>
      '${AppDateText.shortMonths[date.toLocal().month-1]} ${date.toLocal().year}';

  static String number(double value) {
    final formatter = NumberFormat.decimalPattern('es')
      ..maximumFractionDigits = 1;
    return formatter.format(value);
  }

  static String measurement(double value, WeightUnit unit) =>
      '${number(value)} ${unit.label}';

  static String volume(double value, WeightUnit unit) => '${number(value)} ${unit.label}·reps';

  static String axisNumber(double value) => value.abs() >= 1000
      ? '${number(value / 1000)}k' : number(value);

  /// Shared visible numeric axis; no redundant dates inside the plot.
  static FlTitlesData numericTitles(BuildContext context, ProgressChartBounds bounds) {
    final interval = bounds.tickInterval;
    return FlTitlesData(
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles:false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles:false)),
      bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles:false)),
      leftTitles: AxisTitles(sideTitles: SideTitles(showTitles:true,
        reservedSize: (MediaQuery.textScalerOf(context).scale(12)*3.8).clamp(38.0,82.0).toDouble(),
        interval: interval,
        getTitlesWidget:(value, meta) => Padding(padding:const EdgeInsets.only(right:4),
          child: Text(axisNumber(value),textAlign:TextAlign.right,
            style:axisText(context).copyWith(fontSize:12),maxLines:1)),
      )),
    );
  }

  /// Days on the horizontal axis, preserving gaps between real dates.
  static double elapsedDays(DateTime date, DateTime first) =>
      date.difference(first).inMilliseconds /
      Duration.millisecondsPerDay;

  /// Account for flat curves and reserve vertical space for selected values.
  /// Call with values ALREADY converted to the requested display unit.
  static ProgressChartBounds bounds(
    Iterable<double> displayValues, {
    bool includeZero = false,
  }) {
    final values =
        displayValues.where((value) => value.isFinite).toList(growable: false);
    if (values.isEmpty) return const ProgressChartBounds(0, 1);
    final lowest = values.reduce(math.min);
    final highest = values.reduce(math.max);
    if (includeZero) {
      return ProgressChartBounds(0.0, math.max(1.0, highest) * 1.18);
    }
    final range = highest - lowest;
    final padding =
        range > 0 ? range * 0.18 : math.max(1.0, highest.abs() * 0.08);
    final minimum = lowest < 0 ? lowest - padding : math.max(0.0, lowest - padding);
    final maximum = highest + padding;
    return ProgressChartBounds(minimum, math.max(minimum + 0.01, maximum));
  }
}

@immutable
class ProgressChartBounds {
  const ProgressChartBounds(this.minY, this.maxY);
  final double minY;
  final double maxY;
  double get tickInterval => (maxY-minY)/3;
}
