import 'package:flutter/material.dart';
import '../app_colors.dart';

/// Stable equal-width sections; labels wrap rather than changing tab width.
class AppSectionSelector extends StatelessWidget {
  const AppSectionSelector({super.key,required this.labels,required this.selected,required this.onChanged});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors=AppColors.of(context);
    final ui=AppUiTokens.of(context);
    return Container(
      padding:const EdgeInsets.all(4),
      decoration:BoxDecoration(color:colors.surfaceHigh,
        borderRadius:BorderRadius.circular(ui.buttonRadius)),
      child:IntrinsicHeight(child:Row(crossAxisAlignment:CrossAxisAlignment.stretch,
        children:[for(final (i,label) in labels.indexed)
          Expanded(child:Semantics(selected:selected==i,child:TextButton(
            onPressed:()=>onChanged(i),
            style:TextButton.styleFrom(
              foregroundColor:selected==i?colors.onPrimary:colors.textSecondary,
              backgroundColor:selected==i?colors.primary:Colors.transparent,
              padding:const EdgeInsets.symmetric(horizontal:4,vertical:8),
              minimumSize:const Size(0,48),
            ),
            child:Text(label,textAlign:TextAlign.center,style:AppTypography.bodyMedium),
          ))),
        ],
      )),
    );
  }
}
