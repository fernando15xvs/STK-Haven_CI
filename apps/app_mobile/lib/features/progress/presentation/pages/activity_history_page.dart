import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/progress/application/calendar_heatmap_calculator.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/metric_tile.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/calendar_heatmap_card.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/recent_workout_details.dart';

class ActivityHistoryPage extends ConsumerWidget {
  const ActivityHistoryPage({super.key});

  static Future<void> openMonth(BuildContext context,DateTime month) =>
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder:(_)=>_ActivityMonthPage(month:month)));

  static Future<void> openDay(BuildContext context,DateTime day,ActivityHistory history,WeightUnit unit) async {
    final sessions=history.sessionsOn(day);
    final selected=await BottomActionSheet.show<int>(context:context,
      title:MaterialLocalizations.of(context).formatFullDate(day),
      children:[
        if(sessions.isEmpty)const Text('Sin sesiones registradas.'),
        for(var i=0;i<sessions.length;i++)
          ListTile(
            title:Text(sessions[i].routineNameSnapshot.isEmpty?'Entrenamiento libre':sessions[i].routineNameSnapshot),
            subtitle:Text(MaterialLocalizations.of(context).formatTimeOfDay(
              TimeOfDay.fromDateTime(sessions[i].finishedAt.toLocal()))),
            trailing:const Icon(Icons.chevron_right),
            onTap:()=>Navigator.of(context).pop(i),
          ),
      ]);
    if(selected!=null && context.mounted) {
      await RecentWorkoutDetails.show(context,sessions[selected],unit);
    }
  }

  @override
  Widget build(BuildContext context,WidgetRef ref) {
    final history=ref.watch(activityHistoryProvider);
    final ui=AppUiTokens.of(context);
    return Scaffold(
      appBar:AppBar(title:const Text('Historial de actividad')),
      body:SafeArea(top:false,child:ListView.builder(
        padding:ui.pageInsets(),
        itemCount:history.years.length+1,
        itemBuilder:(context,index){
          if(index==0)return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            if(history.years.isEmpty)const Text('Todavía no tienes sesiones con trabajo registrado.')
            else ...[
              _ActivityTotals(days:history.activeDays,sessions:history.totalWorkouts),
              SizedBox(height:ui.itemGap),
              const Text('Todos los años con actividad. Toca un mes para consultar sus días. Las casillas vacías corresponden a fechas futuras o fuera del mes.'),
              SizedBox(height:ui.sectionGap),
            ],
          ]);
          final year=history.years[index-1];
          final top=year.snapshot.activeDays==history.maxActiveDays;
          return Padding(padding:EdgeInsets.only(bottom:ui.sectionGap),child:PremiumCard(
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('${year.year}',key:ValueKey('activity_year_${year.year}'),style:AppTypography.headlineMedium),
              if(top)Text('Año más activo',style:AppTypography.labelMedium.copyWith(color:AppColors.of(context).primary)),
              SizedBox(height:ui.itemGap),
              _ActivityTotals(days:year.snapshot.activeDays,sessions:year.snapshot.totalWorkouts),
              SizedBox(height:ui.itemGap),
              ActivityMonthGrid(months:activityMonths(year.snapshot,fullYear:true),asOf:history.asOf,
                onOpenMonth:(month)=>openMonth(context,month)),
            ]),
          ));
        },
      )),
    );
  }
}

class _ActivityTotals extends StatelessWidget {
  const _ActivityTotals({required this.days,required this.sessions});
  final int days,sessions;
  @override
  Widget build(BuildContext context)=>Row(children:[
    Expanded(child:CompactMetricValue(label:'Días activos',spokenLabel:'Días activos',value:'$days')),
    SizedBox(width:AppUiTokens.of(context).itemGap),
    Expanded(child:CompactMetricValue(label:'Sesiones',spokenLabel:'Sesiones',value:'$sessions')),
  ]);
}

class _ActivityMonthPage extends ConsumerWidget {
  const _ActivityMonthPage({required this.month});
  final DateTime month;
  @override
  Widget build(BuildContext context,WidgetRef ref) {
    final history=ref.watch(activityHistoryProvider);
    final unit=ref.watch(settingsProvider).weightUnit;
    return Scaffold(appBar:AppBar(title:Text(MaterialLocalizations.of(context).formatMonthYear(month))),
      body:SafeArea(top:false,child:ListView(padding:AppUiTokens.of(context).pageInsets(),children:[
        if(month.isAfter(history.asOf))const Text('Mes futuro')
        else CalendarHeatmapCard(snapshot:history.monthSnapshot(month),periodLabel:'Mes completo',
          onDaySelected:(day)=>ActivityHistoryPage.openDay(context,day,history,unit)),
      ])));
  }
}
