import 'package:core/features/progress/application/calendar_heatmap_calculator.dart';
import 'package:flutter/material.dart';
import '../app_colors.dart';
import '../app_date_text.dart';
import 'metric_tile.dart';

/// One compact month renderer for the rolling overview and multi-year history.
class ActivityMonthGrid extends StatelessWidget {
  const ActivityMonthGrid({super.key,required this.months,this.onOpenMonth,this.asOf,this.alignMonths=false});
  final List<CalendarActivityMonth> months;
  final ValueChanged<DateTime>? onOpenMonth;
  final DateTime? asOf;
  final bool alignMonths;

  @override
  Widget build(BuildContext context) {
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    return LayoutBuilder(builder:(context,constraints){
      final scale=MediaQuery.textScalerOf(context).scale(12)/12;
      final columns=constraints.maxWidth>=360*scale?4:
          constraints.maxWidth>=230*scale?3:2;
      final width=(constraints.maxWidth-ui.itemGap*(columns-1))/columns;
      return Wrap(spacing:ui.itemGap,runSpacing:ui.itemGap,children:[
        for(final month in months)
          SizedBox(width:width,child:Builder(builder:(context){
            final name='${AppDateText.shortMonths[month.month.month-1]} ${month.month.year}';
            final future=asOf!=null&&month.month.isAfter(asOf!);
            final action=onOpenMonth==null||future?null:()=>onOpenMonth!(month.month);
            // Keep weekday positions, but omit entire unobserved weeks.
            final first=month.days.indexWhere((day)=>day.isInPeriod);
            final last=month.days.lastIndexWhere((day)=>day.isInPeriod);
            final firstWeek=first<0?0:(month.leadingDays+first)~/7;
            final lastWeek=last<0?-1:(month.leadingDays+last)~/7;
            return Semantics(
              label:'$name · ${future?'Mes futuro':'${month.activeDays} días activos, ${month.totalWorkouts} sesiones'}',
              button:action!=null,onTap:action,excludeSemantics:true,
              child:InkWell(onTap:action,excludeFromSemantics:true,borderRadius:AppRadius.sm_,
                child:Padding(padding:const EdgeInsets.symmetric(vertical:AppSpacing.xs),
                  child:Column(children:[
                    Text(name,style:AppTypography.labelSmall,textAlign:TextAlign.center,maxLines:2),
                    const SizedBox(height:AppSpacing.xs),
                    for(var week=alignMonths?0:firstWeek;week<=(alignMonths?5:lastWeek);week++)
                      Row(key: ValueKey('activity_week_${month.month.year}_${month.month.month}_$week'),children:[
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

/// One presentation of two distinct Core counts. Identical counts mean exactly
/// one recorded session on each active day; do not repeat the numeral visually.
class AppActivityTotals extends StatelessWidget {
  const AppActivityTotals({super.key,required this.days,required this.sessions,
    this.daysLabel='Días con sesión',this.sessionsLabel='Sesiones'});

  final int days,sessions;
  final String daysLabel,sessionsLabel;

  @override
  Widget build(BuildContext context) {
    if(days==0&&sessions==0) {
      return const Text('Sin sesiones registradas en este período.',
        key:ValueKey('calendar_no_activity'));
    }
    if(days==sessions) {
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        CompactMetricValue(key:const ValueKey('calendar_active_days'),
          label:daysLabel,spokenLabel:daysLabel,value:'$days',
          spokenValue:'$days; $sessions ${sessions==1?'sesión':'sesiones'}'),
        SizedBox(height:AppUiTokens.of(context).itemGap/2),
        Text('Una sesión por día activo',style:AppTypography.bodySmall.copyWith(
          color:AppColors.of(context).textSecondary)),
      ]);
    }
    return AppMetricGroup(minTileWidth:112,children:[
      CompactMetricValue(key:const ValueKey('calendar_active_days'),
        label:daysLabel,spokenLabel:daysLabel,value:'$days'),
      CompactMetricValue(key:const ValueKey('calendar_total_sessions'),
        label:sessionsLabel,spokenLabel:'Sesiones',value:'$sessions'),
    ]);
  }
}
