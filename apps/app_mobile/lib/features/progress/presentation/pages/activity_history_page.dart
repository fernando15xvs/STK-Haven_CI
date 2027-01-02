import 'package:gym_tracker/features/cardio/presentation/cardio_log_page.dart';
import 'package:core/domain/models/activity_review_period.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/progress/application/calendar_heatmap_calculator.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/calendar_heatmap_card.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/recent_workout_details.dart';

class ActivityHistoryPage extends ConsumerStatefulWidget {
  const ActivityHistoryPage({super.key, this.period});
  final ActivityReviewPeriod? period;

  static Future<void> openPeriod(BuildContext context, ActivityReviewPeriod period) =>
      Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => ActivityHistoryPage(period: period),
      ));

  static Future<void> openMonth(BuildContext context,DateTime month,{String? gym}) =>
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder:(_)=>_ActivityMonthPage(month:month,gym:gym)));

  static Future<void> openDay(BuildContext context,DateTime day,ActivityHistory history,WeightUnit unit) async {
    final sessions=history.sessionsOn(day);
    final selected=await BottomActionSheet.show<int>(context:context,
      title:AppDateText.full(day),
      children:[
        if(sessions.isEmpty)const Text('Sin sesiones registradas.'),
        for(var i=0;i<sessions.length;i++)
          ListTile(
            title:Text(sessions[i].routineNameSnapshot.isEmpty?'Entrenamiento libre':sessions[i].routineNameSnapshot),
            subtitle:Text('${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(sessions[i].finishedAt.toLocal()))}${sessions[i].gymNameSnapshot==null?'':' · ${sessions[i].gymNameSnapshot}'}'),
            trailing:const Icon(Icons.chevron_right),
            onTap:()=>Navigator.of(context).pop(i),
          ),
      ]);
    if(selected!=null && context.mounted) {
      await RecentWorkoutDetails.show(context,sessions[selected],unit);
    }
  }

  @override ConsumerState<ActivityHistoryPage> createState()=>_ActivityHistoryPageState();
}

class _ActivityHistoryPageState extends ConsumerState<ActivityHistoryPage>{
  String? _gym;
  @override
  Widget build(BuildContext context) {
    final all=ref.watch(activityHistoryProvider);
    final period = widget.period;
    final ui=AppUiTokens.of(context);
    if (period != null) {
      final unit = ref.watch(settingsProvider).weightUnit;
      final dates = all.daysInPeriod(period);
      return Scaffold(
        appBar: AppBar(title: Text(period.name)),
        body: SafeArea(top: false, child: ListView.builder(
          padding: ui.pageInsets(),
          itemCount: dates.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) return Padding(
              padding: EdgeInsets.only(bottom: ui.itemGap),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${AppDateText.full(period.fromDay)} – ${AppDateText.full(period.throughDay)}'),
                if (dates.isEmpty) const Text('No hay sesiones de fuerza registradas en este período.'),
                TextButton.icon(
                  onPressed: () => CardioLogPage.show(context, initialRange:
                    DateTimeRange(start: period.fromDay, end: period.throughDay)),
                  icon: const Icon(Icons.directions_walk),
                  label: const Text('Consultar cardio del período'),
                ),
              ]),
            );
            final date = dates[index - 1];
            return Padding(
              padding: EdgeInsets.only(bottom: ui.itemGap),
              child: PremiumCard(padding: ui.compactCardInsets, child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(AppDateText.full(date)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => ActivityHistoryPage.openDay(context, date, all, unit),
              )),
            );
          },
        )),
      );
    }
    final gyms=all.gymNames;
    final selected=_gym==null||_gym==''||gyms.contains(_gym)?_gym:null;
    final history=all.forGym(selected);
    return Scaffold(
      appBar:AppBar(title:const Text('Historial de actividad')),
      body:SafeArea(top:false,child:ListView.builder(
        padding:ui.pageInsets(),
        itemCount:history.years.length+1,
        itemBuilder:(context,index){
          if(index==0)return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            if(gyms.isNotEmpty)AppFilterField<String>(value:selected==null?'all':'gym:$selected',label:'Gimnasio',options:[
              const DropdownMenuItem(value:'all',child:Text('Todos los gimnasios')),
              const DropdownMenuItem(value:'gym:',child:Text('Sin identificar')),
              for(final gym in gyms)DropdownMenuItem(value:'gym:$gym',child:Text(gym,overflow:TextOverflow.ellipsis)),
            ],onChanged:(v)=>setState(()=>_gym=v==null||v=='all'?null:v.substring(4))),
            if(history.years.isEmpty)const AppEmptyState(icon:Icons.calendar_today_outlined,title:'Todavía no hay actividad',description:'Tus sesiones registradas aparecerán aquí.')
            else ...[
              if(history.years.length>1)AppActivityTotals(days:history.activeDays,sessions:history.totalWorkouts,daysLabel:'Días activos'),
              SizedBox(height:ui.itemGap),
              const Text('Todos los años con actividad. Toca un mes para consultar sus días. Las casillas vacías corresponden a fechas futuras o fuera del mes.'),
              SizedBox(height:ui.sectionGap),
            ],
          ]);
          final year=history.years[index-1];
          return Padding(padding:EdgeInsets.only(bottom:ui.sectionGap),child:PremiumCard(
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('${year.year}',key:ValueKey('activity_year_${year.year}'),style:AppTypography.headlineMedium),
              SizedBox(height:ui.itemGap),
              AppActivityTotals(days:year.snapshot.activeDays,sessions:year.snapshot.totalWorkouts,daysLabel:'Días activos'),
              SizedBox(height:ui.itemGap),
              _YearMonths(key:ValueKey(year.year),months:activityMonths(year.snapshot,fullYear:true),asOf:history.asOf,onOpenMonth:(month)=>ActivityHistoryPage.openMonth(context,month,gym:selected)),
            ]),
          ));
        },
      )),
    );
  }
}

class _ActivityMonthPage extends ConsumerWidget {
  const _ActivityMonthPage({required this.month,this.gym});
  final DateTime month;
  final String? gym;
  @override
  Widget build(BuildContext context,WidgetRef ref) {
    final history=ref.watch(activityHistoryProvider).forGym(gym);
    final unit=ref.watch(settingsProvider).weightUnit;
    return Scaffold(appBar:AppBar(title:Text(AppDateText.monthYear(month))),
      body:SafeArea(top:false,child:ListView(padding:AppUiTokens.of(context).pageInsets(),children:[
        if(month.isAfter(history.asOf))const Text('Mes futuro')
        else CalendarHeatmapCard(snapshot:history.monthSnapshot(month),periodLabel:'Mes completo',
          onDaySelected:(day)=>ActivityHistoryPage.openDay(context,day,history,unit)),
      ])));
  }
}

class _YearMonths extends StatefulWidget {
  const _YearMonths({super.key,required this.months,required this.asOf,required this.onOpenMonth});
  final List<CalendarActivityMonth> months;
  final DateTime asOf;
  final ValueChanged<DateTime> onOpenMonth;
  @override
  State<_YearMonths> createState()=>_YearMonthsState();
}
class _YearMonthsState extends State<_YearMonths>{
  bool _all=false;
  @override
  Widget build(BuildContext context){
    final past=widget.months.where((m)=>!m.month.isAfter(widget.asOf)).toList();
    final active=past.where((m)=>m.activeDays>0).toList();
    final omitted=past.length-active.length;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      ActivityMonthGrid(months:_all?past:active,asOf:widget.asOf,alignMonths:true,onOpenMonth:widget.onOpenMonth),
      if(omitted>0)TextButton.icon(onPressed:()=>setState(()=>_all=!_all),
        icon:Icon(_all?Icons.expand_less:Icons.expand_more),
        label:Text(_all?'Ocultar meses sin actividad':'Ver meses sin actividad ($omitted)')),
    ]);
  }
}
