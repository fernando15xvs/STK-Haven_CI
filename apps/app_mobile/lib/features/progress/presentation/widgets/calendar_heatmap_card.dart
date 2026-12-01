import 'package:core/features/progress/application/calendar_heatmap_calculator.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/metric_tile.dart';

class CalendarHeatmapCard extends StatelessWidget {
  final CalendarHeatmapSnapshot snapshot;
  final String periodLabel;
  final VoidCallback? onOpenHistory;
  final ValueChanged<DateTime>? onOpenMonth;
  final ValueChanged<DateTime>? onDaySelected;

  const CalendarHeatmapCard({
    super.key,
    required this.snapshot,
    required this.periodLabel,
    this.onOpenHistory,
    this.onOpenMonth,
    this.onDaySelected,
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
              Expanded(child: CompactMetricValue(
                key: const ValueKey('calendar_active_days'),
                value: '${snapshot.activeDays}',
                label: 'DÍAS CON SESIÓN', spokenLabel: 'Días con sesión',
              )),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: CompactMetricValue(
                key: const ValueKey('calendar_total_sessions'),
                value: '${snapshot.totalWorkouts}',
                label: snapshot.totalWorkouts == 1 ? 'SESIÓN' : 'SESIONES', spokenLabel: 'Sesiones',
              )),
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
            ActivityMonthGrid(months: activityMonths(snapshot), onOpenMonth:onOpenMonth),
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
          if(onOpenHistory!=null) ...[
            SizedBox(height:AppUiTokens.of(context).itemGap),
            TextButton(onPressed:onOpenHistory,child:const Text('Ver historial de actividad')),
          ],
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
        button: onDaySelected!=null,
        onTap: onDaySelected==null?null:()=>onDaySelected!(day.date),
        excludeSemantics: true,
        child: Tooltip(
          message: label,
          child: InkWell(onTap:onDaySelected==null?null:()=>onDaySelected!(day.date),
            excludeFromSemantics:true, child:Center(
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
          )),
        ),
      ),
    );
  }

  static String _formatDate(DateTime date) {
    return '${date.day} ${_months[date.month - 1]} ${date.year}';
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


/// One compact month renderer for the rolling overview and multi-year history.
class ActivityMonthGrid extends StatelessWidget {
  const ActivityMonthGrid({super.key,required this.months,this.onOpenMonth,this.asOf});
  final List<CalendarActivityMonth> months;
  final ValueChanged<DateTime>? onOpenMonth;
  final DateTime? asOf;

  @override
  Widget build(BuildContext context) {
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    return LayoutBuilder(builder:(context,constraints){
      final columns=constraints.maxWidth>=360?4:
          constraints.maxWidth>=230 && MediaQuery.textScalerOf(context).scale(12)<=18?3:2;
      final width=(constraints.maxWidth-ui.itemGap*(columns-1))/columns;
      return Wrap(spacing:ui.itemGap,runSpacing:ui.itemGap,children:[
        for(final month in months)
          SizedBox(width:width,child:Builder(builder:(context){
            final name='${CalendarHeatmapCard._months[month.month.month-1]} ${month.month.year}';
            final future=asOf!=null&&month.month.isAfter(asOf!);
            final action=onOpenMonth==null||future?null:()=>onOpenMonth!(month.month);
            return Semantics(
              label:'$name · ${future?'Mes futuro':'${month.activeDays} días activos, ${month.totalWorkouts} sesiones'}',
              button:action!=null,onTap:action,excludeSemantics:true,
              child:InkWell(onTap:action,excludeFromSemantics:true,borderRadius:AppRadius.sm_,
                child:Padding(padding:const EdgeInsets.symmetric(vertical:AppSpacing.xs),
                  child:Column(children:[
                    Text(name,style:AppTypography.labelSmall,textAlign:TextAlign.center,maxLines:2),
                    const SizedBox(height:AppSpacing.xs),
                    for(var week=0;week<6;week++)
                      Row(children:[
                        for(var weekday=0;weekday<7;weekday++)
                          Expanded(child:AspectRatio(aspectRatio:1,child:Builder(builder:(context){
                            final index=week*7+weekday-month.leadingDays;
                            if(index<0||index>=month.days.length)return const SizedBox();
                            final day=month.days[index];
                            return Padding(padding:const EdgeInsets.all(1),
                              child:DecoratedBox(decoration:BoxDecoration(
                                borderRadius:BorderRadius.circular(2),
                                color:day.isActive?colors.primary:day.isInPeriod?colors.surfaceHigh:Colors.transparent,
                                border:day.isInPeriod?Border.all(color:day.isActive?colors.primary:colors.surfaceBorder):null,
                              )));
                          }))),
                      ]),
                    Text(future?'—':'${month.activeDays} d',style:AppTypography.labelSmall),
                  ]),
                ),
              ),
            );
          })),
      ]);
    });
  }
}
