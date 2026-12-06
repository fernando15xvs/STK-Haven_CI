import 'package:flutter/material.dart';
import '../app_colors.dart';

/// Shared presentation of measured or explicitly unavailable values.
class AppSummaryMetric {
  const AppSummaryMetric({required this.icon,required this.label,required this.value});
  final IconData icon;
  final String label,value;
}

class AppSummaryMetrics extends StatelessWidget {
  const AppSummaryMetrics({super.key,required this.metrics});
  final List<AppSummaryMetric> metrics;
  @override
  Widget build(BuildContext context) {
    final colors=AppColors.of(context),ui=AppUiTokens.of(context);
    Widget metric(AppSummaryMetric item)=>Column(
      crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,
      children:[
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Icon(item.icon,size:18,color:colors.primary),
          const SizedBox(width:AppSpacing.xs),
          Expanded(child:Text(item.label,style:AppTypography.bodySmall.copyWith(color:colors.textSecondary))),
        ]),
        const SizedBox(height:AppSpacing.xs),
        Text(item.value,style:AppTypography.headlineSmall),
      ]);
    return LayoutBuilder(builder:(context,limits){
      final horizontal=metrics.length==2&&limits.maxWidth.isFinite&&
          limits.maxWidth>=250&&MediaQuery.textScalerOf(context).scale(14)<=19;
      if(horizontal)return Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Expanded(child:metric(metrics.first)),
        SizedBox(width:ui.itemGap),
        Expanded(child:metric(metrics.last)),
      ]);
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        for(final (index,item) in metrics.indexed)...[
          if(index>0)SizedBox(height:ui.itemGap),metric(item),
        ],
      ]);
    });
  }
}
