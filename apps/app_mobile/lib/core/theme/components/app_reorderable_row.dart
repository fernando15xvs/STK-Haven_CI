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
        leading:ReorderableDragStartListener(index:index,child:const Tooltip(
          message:'Arrastrar para reordenar',child:SizedBox(width:48,height:48,
            child:Icon(Icons.drag_indicator_rounded)))),
        title:title,subtitle:subtitle,trailing:trailing,
      )));
  }
}
