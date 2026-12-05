import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';

/// Accessible weekday selector shared by any weekly schedule.
/// At <= 320dp available screen width it uses four + three 44dp targets.
class AppWeekdaySelector extends StatelessWidget {
  const AppWeekdaySelector({
    super.key,
    required this.selectedDays,
    required this.onDayTapped,
    this.compactReadOnly=false,
  });

  final Set<int> selectedDays;
  final ValueChanged<int>? onDayTapped;
  final bool compactReadOnly;

  static const labels = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];
  static const fullNames = [
    'Lunes', 'Martes', 'Miércoles', 'Jueves',
    'Viernes', 'Sábado', 'Domingo',
  ];

  @override
  Widget build(BuildContext context) {
    if (compactReadOnly && onDayTapped == null) {
      return AppWeekStrip(days: [
        for (var i = 0; i < labels.length; i++)
          AppWeekStripDay(weekday: i + 1, habitual: selectedDays.contains(i + 1)),
      ]);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = AppUiTokens.of(context).itemGap.clamp(4.0,8.0).toDouble();
        const daySize = 44.0;
        final compact = constraints.maxWidth < 7 * daySize + 6 * gap;
        final compactCellWidth = (constraints.maxWidth - 3 * gap) / 4;
        final buttons = List.generate(7, (index) {
          final day = index + 1;
          final selected = selectedDays.contains(day);
          return SizedBox(
            width: compact ? compactCellWidth : daySize,
            child: Center(
              child: Semantics(
                button: onDayTapped != null,
                selected: selected,
                label: fullNames[index],
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onDayTapped == null ? null : () => onDayTapped!(day),
                  child: Container(
                    width: daySize,
                    height: daySize,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? AppColors.of(context).primary
                          : AppColors.of(context).surfaceHigh,
                      border: Border.all(
                        color: selected
                            ? AppColors.of(context).primary
                            : AppColors.of(context).border,
                      ),
                    ),
                    child: Text(
                      labels[index],
                      style: AppTypography.labelLarge.copyWith(
                        color: selected
                            ? AppColors.of(context).onPrimary
                            : AppColors.of(context).textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        });
        return compact
            ? Wrap(spacing: gap, runSpacing: gap, children: buttons)
            : Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: buttons,
              );
      },
    );
  }
}


/// Read-only weekly calendar. Seven equal columns at ordinary phone sizes;
/// at large accessibility scales the complete days scroll horizontally rather
/// than wrapping into a misleading partial second calendar row.
enum AppWeekDayStatus { completed, planned, adjustedRest, paused, omitted, pendingReview, none }

class AppWeekStripDay {
  const AppWeekStripDay({required this.weekday, this.date, this.habitual,
    this.status, this.isToday = false});
  final int weekday;
  final DateTime? date;
  final bool? habitual;
  final AppWeekDayStatus? status;
  final bool isToday;
}

class AppWeekStrip extends StatelessWidget {
  const AppWeekStrip({super.key, required this.days});
  final List<AppWeekStripDay> days;

  static String statusLabel(AppWeekDayStatus status) => switch (status) {
    AppWeekDayStatus.completed => 'Completada',
    AppWeekDayStatus.planned => 'Prevista',
    AppWeekDayStatus.adjustedRest => 'Descanso ajustado',
    AppWeekDayStatus.paused => 'Pausada',
    AppWeekDayStatus.omitted => 'Omitida',
    AppWeekDayStatus.pendingReview => 'Pendiente de revisar',
    AppWeekDayStatus.none => 'Sin sesión prevista',
  };

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ui = AppUiTokens.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(builder: (context, constraints) {
      final gap = scale > 1.3 ? AppSpacing.xs : AppSpacing.xxs;
      final minimum = 34.0 * scale.clamp(1.0, 2.0);
      final natural = (constraints.maxWidth - gap * (days.length - 1)) / days.length;
      final width = natural < minimum ? minimum : natural;
      final row = Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, day) in days.indexed) ...[
            if (index > 0) SizedBox(width: gap),
            SizedBox(width: width, child: _day(context, day, colors, ui)),
          ],
        ],
      );
      if (natural >= minimum) return row;
      return SingleChildScrollView(
        key: const ValueKey('app_week_strip_scroll'),
        scrollDirection: Axis.horizontal, child: row);
    });
  }

  Widget _day(BuildContext context, AppWeekStripDay day, AppColors colors, AppUiTokens ui) {
    final habitual = day.habitual == true;
    final date = day.date;
    final status = day.status;
    final label = AppWeekdaySelector.fullNames[day.weekday - 1];
    final statusColor = switch (status) {
      AppWeekDayStatus.completed => colors.success,
      AppWeekDayStatus.planned => colors.primary,
      AppWeekDayStatus.pendingReview => colors.warning,
      _ => colors.textSecondary,
    };
    final statusIcon = switch (status) {
      AppWeekDayStatus.completed => Icons.check_circle_outline,
      AppWeekDayStatus.planned => Icons.calendar_today_outlined,
      AppWeekDayStatus.adjustedRest => Icons.bedtime_outlined,
      AppWeekDayStatus.paused => Icons.pause_circle_outline,
      AppWeekDayStatus.omitted => Icons.skip_next_outlined,
      AppWeekDayStatus.pendingReview => Icons.pending_outlined,
      _ => Icons.remove,
    };
    return Semantics(
      label: [label, if (date != null) '${date.day}/${date.month}',
        if (day.habitual != null) habitual ? 'Día habitual' : 'No habitual',
        if (status != null) statusLabel(status), if (day.isToday) 'Hoy'].join(' · '),
      child: ExcludeSemantics(child: Column(
        key: ValueKey('app_week_strip_day_${day.weekday}'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(AppWeekdaySelector.labels[day.weekday - 1],
            style: AppTypography.bodySmall.copyWith(color: colors.textSecondary)),
          const SizedBox(height: AppSpacing.xxs),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: habitual ? colors.primaryFaded : colors.surfaceHigh,
              borderRadius: BorderRadius.circular(ui.buttonRadius),
              border: day.isToday ? Border.all(color: colors.primary, width: ui.borderWidth) : null,
            ),
            child: date == null
                ? Icon(habitual ? Icons.check : Icons.remove, size: 18,
                    color: habitual ? colors.primary : colors.textSecondary)
                : Text('${date.day}', style: AppTypography.headlineSmall.copyWith(
                    color: habitual && AppColors.contrast(colors.primary, colors.primaryFaded) >= 4.5
                      ? colors.primary : colors.textPrimary)),
          ),
          if (status != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Icon(statusIcon, key: ValueKey('app_week_status_${day.weekday}'),
              size: 17, color: statusColor),
          ],
        ],
      )),
    );
  }
}
