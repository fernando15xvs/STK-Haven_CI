import 'package:flutter/material.dart';
import '../app_colors.dart';
import 'premium_card.dart';

/// Shared drag row. The handle reorders content, never dismisses a sheet.
class AppReorderableRow extends StatelessWidget {
  const AppReorderableRow({super.key,required this.index,required this.title,this.subtitle,this.trailing});
  final int index;
  final Widget title;
  final Widget? subtitle,trailing;
  @override
  Widget build(BuildContext context) {
    final ui=AppUiTokens.of(context);
    return Padding(padding:EdgeInsets.only(bottom:ui.itemGap),
      child:PremiumCard(padding:ui.compactCardInsets,child:ListTile(
        contentPadding:EdgeInsets.zero,
        leading:AppReorderHandle(index:index),
        title:title,subtitle:subtitle,trailing:trailing,
      )));
  }
}

class AppReorderHandle extends StatelessWidget {
  const AppReorderHandle({super.key,required this.index,this.grouped=false});
  final int index;
  final bool grouped;
  @override
  Widget build(BuildContext context){
    final colors=AppColors.of(context);
    return ReorderableDragStartListener(index:index,child:Tooltip(
      message:'Arrastrar para reordenar',child:Container(width:48,height:48,
        alignment:Alignment.center,
        decoration:BoxDecoration(color:grouped?colors.primaryFaded:colors.surfaceHigh,borderRadius:AppRadius.sm_),
        child:Icon(grouped?Icons.link:Icons.drag_indicator_rounded,
          color:grouped?colors.primary:colors.textSecondary))));
  }
}
