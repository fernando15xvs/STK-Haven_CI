import 'package:flutter/material.dart';
import '../app_colors.dart';

/// Shared 1–5 subjective scale. Direction changes presentation, not values.
class AppRatingSelector extends StatelessWidget {
  const AppRatingSelector({super.key, required this.icon, required this.label,
    required this.low, required this.high, required this.value,
    required this.onChanged, this.reverse=false, this.enabled=true});
  final IconData icon;
  final String label, low, high;
  final int? value;
  final ValueChanged<int> onChanged;
  final bool reverse, enabled;

  @override
  Widget build(BuildContext context) {
    final colors=AppColors.of(context);
    final ui=AppUiTokens.of(context);
    final rating=value;
    final favorable=rating==null?null:reverse?6-rating:rating;
    final status=favorable==null?'':favorable>=4?'Favorable':favorable==3?'Moderada':'Desfavorable';
    final tint=favorable==null?colors.primary:favorable>=4?colors.success:favorable==3?colors.warning:colors.error;
    final ink=AppColors.contrast(tint,Colors.white)>=4.5?Colors.white:Colors.black;
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[Icon(icon,size:20,color:colors.primary),SizedBox(width:ui.itemGap),
        Expanded(child:Text(label,style:AppTypography.headlineSmall))]),
      SizedBox(height:ui.itemGap/2),
      Row(children:[for(var v=1;v<=5;v++)Expanded(child:Padding(
        padding:EdgeInsets.only(right:v==5?0:4),
        child:Semantics(button:true,selected:rating==v,label:'$label $v de 5',
          child:InkWell(key:ValueKey('recovery_rating_${label}_$v'),
            onTap:enabled?()=>onChanged(v):null,
            borderRadius:BorderRadius.circular(ui.buttonRadius),
            child:AnimatedContainer(duration:MediaQuery.disableAnimationsOf(context)?Duration.zero:const Duration(milliseconds:100),
              constraints:const BoxConstraints(minHeight:48),
              alignment:Alignment.center,
              decoration:BoxDecoration(color:rating==v?tint:colors.surface,
                borderRadius:BorderRadius.circular(ui.buttonRadius),
                border:Border.all(color:rating==v?tint:colors.surfaceBorder,width:ui.borderWidth)),
              child:Text('$v',style:AppTypography.bodyMedium.copyWith(color:rating==v?ink:colors.textSecondary)),
            ),
          ),
        ),
      ))]),
      SizedBox(height:ui.itemGap/2),
      Row(children:[Expanded(child:Text(low,style:AppTypography.bodySmall)),
        if(rating!=null)Expanded(child:Text(status,textAlign:TextAlign.center,style:AppTypography.labelSmall.copyWith(color:colors.textPrimary))),
        Expanded(child:Text(high,textAlign:TextAlign.end,style:AppTypography.bodySmall))]),
    ]);
  }
}
