import 'package:flutter/material.dart';
import '../app_colors.dart';
import 'premium_card.dart';

/// Shared first-use/empty/filter state. Callers own domain eligibility and actions.
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({super.key,required this.icon,required this.title,
    required this.description,this.actionLabel,this.onAction,this.actionKey,
    this.features=const []});
  final IconData icon;
  final String title,description;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Key? actionKey;
  final List<String> features;
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      SizedBox(height:ui.sectionGap),
      Center(child:DecoratedBox(decoration:BoxDecoration(color:colors.primaryFaded,shape:BoxShape.circle),
        child:Padding(padding:EdgeInsets.all(ui.cardPadding),child:Icon(icon,size:32,color:colors.primary)))),
      SizedBox(height:ui.itemGap),
      Semantics(header:true,child:Text(title,textAlign:TextAlign.center,style:AppTypography.headlineMedium)),
      SizedBox(height:ui.itemGap/2),
      Text(description,textAlign:TextAlign.center,style:AppTypography.bodyMedium.copyWith(color:colors.textSecondary)),
      if(onAction!=null&&actionLabel!=null)...[
        SizedBox(height:ui.sectionGap),
        FilledButton(key:actionKey,onPressed:onAction,child:Text(actionLabel!)),
      ],
      if(features.isNotEmpty)...[
        SizedBox(height:ui.sectionGap),
        PremiumCard(padding:ui.compactCardInsets,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          for(final (index,feature) in features.indexed)...[
            if(index>0)SizedBox(height:ui.itemGap),
            Row(children:[Icon(Icons.check_circle_outline,color:colors.primary,size:20),
              SizedBox(width:ui.itemGap),Expanded(child:Text(feature,style:AppTypography.bodyMedium))]),
          ],
        ])),
      ],
      SizedBox(height:ui.itemGap),
    ]);
  }
}
