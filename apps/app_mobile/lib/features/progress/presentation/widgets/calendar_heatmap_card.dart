import 'package:core/features/progress/application/calendar_heatmap_calculator.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';

class CalendarHeatmapCard extends StatelessWidget {
  final CalendarHeatmapSnapshot snapshot;
  final String periodLabel;

  const CalendarHeatmapCard({
    super.key,
    required this.snapshot,
    required this.periodLabel,
  });

  static const _weekdayLabels = <({String short, String spoken})>[
    (short: 'L', spoken: 'Lunes'),
    (short: 'M', spoken: 'Martes'),
    (short: 'X', spoken: 'Miércoles'),
    (short: 'J', spoken: 'Jueves'),
    (short: 'V', spoken: 'Viernes'),
    (short: 'S', spoken: 'Sábado'),
    (short: 'D', spoken: 'Domingo'),
  ];
  static const _months = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  @override
  Widget build(BuildContext context) {
    // Keep weekday glyphs and rows readable at 160% without modifying dates.
    // Long-calendar columns expand with text scale for readable month labels.
    final cellExtent = (MediaQuery.textScalerOf(context).scale(12) * 2.9)
        .clamp(34.0, 68.0).toDouble();
    final weeks = <List<CalendarHeatmapDay>>[];
    for (var index = 0; index < snapshot.days.length; index += 7) {
      weeks.add(snapshot.days.sublist(index, index + 7));
    }

    return PremiumCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.of(context).primaryFaded,
                  borderRadius: AppRadius.sm_,
                ),
                child: Icon(
                  Icons.calendar_view_month_outlined,
                  color: AppColors.of(context).primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CALENDARIO DE ACTIVIDAD',
                      style: AppTypography.labelMedium.copyWith(
                        color: AppColors.of(context).primary,
                      ),
                    ),
                    Text(
                      '${_formatDate(snapshot.startDate)} – ${_formatDate(snapshot.endDate)} · $periodLabel',
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              _SummaryValue(
                key: const ValueKey('calendar_active_days'),
                value: '${snapshot.activeDays}',
                label: 'DÍAS CON SESIÓN',
              ),
              const SizedBox(width: AppSpacing.sm),
              _SummaryValue(
                key: const ValueKey('calendar_total_sessions'),
                value: '${snapshot.totalWorkouts}',
                label: snapshot.totalWorkouts == 1 ? 'SESIÓN' : 'SESIONES',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (weeks.length <= 6)
            LayoutBuilder(builder: (context, constraints) {
              final extent = constraints.maxWidth / 7;
              return Column(children: [
                Row(children: [
                  for (final weekday in _weekdayLabels)
                    Expanded(child: Semantics(label: weekday.spoken,
                      child: ExcludeSemantics(child: Text(weekday.short,
                        textAlign: TextAlign.center,
                        style: AppTypography.labelSmall.copyWith(
                          color: AppColors.of(context).textSecondary))))),
                ]),
                const SizedBox(height: 4),
                for (final week in weeks)
                  Row(children: [
                    for (final day in week)
                      Expanded(child: _buildDayCell(context, day, extent,
                        height: cellExtent.clamp(32.0,52.0).toDouble(), showDate: true)),
                  ]),
              ]);
            })
          else
            SizedBox(
              height: cellExtent * 7 + MediaQuery.textScalerOf(context).scale(12) * 1.5,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Column(children: [
                  SizedBox(height: MediaQuery.textScalerOf(context).scale(12) * 1.5),
                  for (final weekday in _weekdayLabels)
                    Semantics(label: weekday.spoken, child: ExcludeSemantics(
                      child: SizedBox(width: cellExtent, height: cellExtent,
                        child: Align(alignment: Alignment.centerLeft,
                          child: Text(weekday.short, style: AppTypography.labelSmall.copyWith(
                            color: AppColors.of(context).textSecondary)))))),
                ]),
                Expanded(child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (var i=0;i<weeks.length;i++)
                      Column(children: [
                        SizedBox(width:cellExtent,height:MediaQuery.textScalerOf(context).scale(12) * 1.5,child: Center(
                          child: Text(i==0 || weeks[i].first.date.month!=weeks[i-1].first.date.month
                            ? _months[weeks[i].first.date.month-1] : '',
                            style: AppTypography.labelSmall,
                            maxLines:1,overflow:TextOverflow.clip))),
                        for(final day in weeks[i]) _buildDayCell(context,day,cellExtent),
                      ]),
                  ]),
                )),
              ]),
            ),
          const SizedBox(height: AppSpacing.sm),
          // A two-item legend is descriptive text, not a fixed-width
          // toolbar. Allow it to wrap at 320px and large text scales.
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _LegendDot(active: false),
                  const SizedBox(width: 5),
                  Text('Sin sesión', style: AppTypography.labelSmall),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _LegendDot(active: true),
                  const SizedBox(width: 5),
                  Text('Con sesión', style: AppTypography.labelSmall),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Días con trabajo registrado; no mide calidad ni descanso.',
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.of(context).textSecondary,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayCell(
    BuildContext context, CalendarHeatmapDay day, double cellExtent, {double? height, bool showDate=false}) {
    final cellHeight=height??cellExtent;
    if (!day.isInPeriod) {
      return SizedBox(width: cellExtent, height: cellHeight);
    }

    final label = day.workoutCount == 0
        ? '${_formatDate(day.date)} · sin sesión'
        : '${_formatDate(day.date)} · ${day.workoutCount} ${day.workoutCount == 1 ? 'sesión' : 'sesiones'}';

    return SizedBox(
      width: cellExtent,
      height: cellHeight,
      child: Semantics(
        label: label,
        excludeSemantics: true,
        child: Tooltip(
          message: label,
          child: Center(
            child: Container(
              width: showDate ? cellExtent - 6 : 14,
              height: showDate ? cellHeight - 4 : 14,
              margin: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: day.isActive
                    ? AppColors.of(context).primary
                    : AppColors.of(context).surfaceHigh,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: day.isActive
                      ? AppColors.of(context).primary
                      : AppColors.of(context).surfaceBorder,
                ),
              ),
              alignment: Alignment.center,
              child: showDate ? FittedBox(fit:BoxFit.scaleDown,
                child: Text(day.date.day==1 ? '1 ${_months[day.date.month-1]}' : day.date.day.toString(),
                  style: AppTypography.bodySmall.copyWith(
                    color: day.isActive ? AppColors.of(context).onPrimary : AppColors.of(context).textPrimary))) : null,
            ),
          ),
        ),
      ),
    );
  }

  static String _formatDate(DateTime date) {
    return '${date.day} ${_months[date.month - 1]} ${date.year}';
  }
}

class _SummaryValue extends StatelessWidget {
  final String value;
  final String label;

  const _SummaryValue({super.key, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.of(context).surfaceHigh,
          borderRadius: AppRadius.sm_,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: AppTypography.headlineMedium),
            const SizedBox(height: 2),
            Text(label, style: AppTypography.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final bool active;

  const _LegendDot({required this.active});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: active
            ? AppColors.of(context).primary
            : AppColors.of(context).surfaceHigh,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: active
              ? AppColors.of(context).primary
              : AppColors.of(context).surfaceBorder,
        ),
      ),
    );
  }
}
