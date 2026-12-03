import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
import 'package:gym_tracker/core/theme/components/app_date_picker.dart';
import 'package:core/features/recovery/application/recovery_history_range.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:intl/intl.dart';

class RecoveryHistoryFilter extends StatelessWidget {
  const RecoveryHistoryFilter({super.key,required this.now,required this.days,required this.custom,required this.onDays,required this.onCustom,this.earliest});
  final DateTime now;
  final int? days;
  final DateTimeRange? custom;
  final DateTime? earliest;
  final ValueChanged<int?> onDays;
  final ValueChanged<DateTimeRange> onCustom;
  RecoveryHistoryRange get range=>custom==null?RecoveryHistoryRange.last(now,days):RecoveryHistoryRange.between(custom!.start,custom!.end);
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Wrap(spacing:ui.itemGap,runSpacing:AppSpacing.xs,children:[
        for(final option in const <int?>[7,30,90,null])
          AppFilterChoice(label:Text(option==null?'Todo':'$option días'),selected:custom==null&&days==option,onSelected:(_)=>onDays(option)),
        ActionChip(visualDensity:VisualDensity.compact,materialTapTargetSize:MaterialTapTargetSize.padded,avatar:const Icon(Icons.calendar_today_outlined,size:18),label:Text(custom==null?'Fechas':
          '${DateFormat('dd/MM/yy').format(custom!.start)} – ${DateFormat('dd/MM/yy').format(custom!.end)}'),
          onPressed:()async{
            final last=DateTime(now.year,now.month,now.day);
            final first=earliest!=null&&earliest!.isBefore(DateTime(2000))?earliest!:DateTime(2000);
            final selected=await AppDateRangePicker.show(context:context,firstDate:first,lastDate:last,initialDateRange:custom);
            if(context.mounted&&selected!=null)onCustom(selected);
          }),
      ]),
    ]);
  }
}
