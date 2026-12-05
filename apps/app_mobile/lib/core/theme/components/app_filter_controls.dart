import 'package:flutter/material.dart';
import '../app_colors.dart';
import 'bottom_action_sheet.dart';
import 'premium_card.dart';

/// Shared presentation only. A feature owns its draft, defaults and query.
class AppFilterSheet extends StatelessWidget {
  const AppFilterSheet({super.key,required this.title,required this.content,
    required this.activeCount,required this.onReset,required this.onApply,
    this.applyLabel='Aplicar filtros',this.resetEnabled=true,this.resetKey,this.applyKey,
    this.resultLabel});
  final String title;
  final Widget content;
  final int activeCount;
  final VoidCallback onReset,onApply;
  final String applyLabel;
  final bool resetEnabled;
  final Key? resetKey,applyKey;
  final String? resultLabel;
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final stacked=MediaQuery.sizeOf(context).width<350 ||
      MediaQuery.textScalerOf(context).scale(14)>19;
    final reset=OutlinedButton(key:resetKey,onPressed:resetEnabled?onReset:null,child:const Text('Restablecer'));
    final apply=FilledButton(key:applyKey,onPressed:onApply,child:Text(applyLabel,textAlign:TextAlign.center));
    return AppSheetFrame(title:title,onClose:()=>Navigator.pop(context),
      content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(activeCount==0?'Sin filtros activos':'$activeCount ${activeCount==1?'filtro activo':'filtros activos'}',
          style:AppTypography.bodySmall.copyWith(color:AppColors.of(context).textSecondary)),
        SizedBox(height:ui.itemGap),
        content,
      ]),footer:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(resultLabel!=null)...[Text(resultLabel!,style:AppTypography.bodySmall),SizedBox(height:ui.itemGap/2)],
        if(stacked) ...[apply,SizedBox(height:ui.itemGap/2),reset]
        else Row(children:[Expanded(child:reset),SizedBox(width:ui.itemGap),Expanded(child:apply)]),
      ]));
  }
}

class AppFilterSection extends StatelessWidget {
  const AppFilterSection({super.key,required this.title,required this.children,
    this.expanded=true,this.onToggle,this.subtitle,this.activeCount=0});
  final String title;
  final List<Widget> children;
  final bool expanded;
  final VoidCallback? onToggle;
  final String? subtitle;
  final int activeCount;
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    final heading=Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(title,style:AppTypography.labelMedium),
      if(subtitle!=null)Text(subtitle!,style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
    ]);
    return PremiumCard(padding:ui.compactCardInsets,child:Column(
      mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(onToggle==null)heading else Semantics(button:true,expanded:expanded,
          child:InkWell(onTap:onToggle,child:Padding(padding:EdgeInsets.symmetric(vertical:ui.itemGap/2),
            child:Row(children:[Expanded(child:heading),
              if(activeCount>0)Text('$activeCount',style:AppTypography.labelMedium),
              Icon(expanded?Icons.expand_less:Icons.expand_more,color:colors.textSecondary)])))),
        if(expanded)for(final child in children)...[SizedBox(height:ui.itemGap/2),child],
      ]));
  }
}

/// Compact, accessible choices keep the application's global Chip theme.
class AppFilterChoice extends StatelessWidget {
  const AppFilterChoice({super.key,required this.label,required this.selected,
    required this.onSelected,this.avatar,this.accentSelection=false});
  final Widget label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final Widget? avatar;
  final bool accentSelection;
  @override
  Widget build(BuildContext context){
    final colors=AppColors.of(context);
    return ConstrainedBox(
    constraints:const BoxConstraints(minHeight:48,minWidth:48),
    child:ChoiceChip(label:label,selected:selected,avatar:avatar,onSelected:onSelected,
      selectedColor:accentSelection?colors.primaryFaded:null,
      checkmarkColor:accentSelection?colors.primary:null,
      side:accentSelection&&selected?BorderSide(color:colors.primary,width:AppUiTokens.of(context).borderWidth):null,
      labelStyle:accentSelection?AppTypography.bodyMedium.copyWith(color:selected?colors.primary:colors.textSecondary):null,
      visualDensity:VisualDensity.standard,padding:EdgeInsets.symmetric(horizontal:AppUiTokens.of(context).itemGap/2),
      materialTapTargetSize:MaterialTapTargetSize.padded));
  }
}

class AppFilterToggle extends StatelessWidget {
  const AppFilterToggle({super.key,required this.title,required this.value,
    required this.onChanged,this.subtitle});
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context)=>SwitchListTile(contentPadding:EdgeInsets.zero,
    title:Text(title,style:AppTypography.bodyMedium),value:value,onChanged:onChanged,
    subtitle:subtitle==null?null:Text(subtitle!,style:AppTypography.bodySmall));
}

class AppFilterButton extends StatelessWidget {
  const AppFilterButton({super.key,required this.count,required this.onPressed});
  final int count;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context)=>IconButton(
    tooltip:count==1?'Filtros (1 activo)':'Filtros ($count activos)',onPressed:onPressed,
    constraints:const BoxConstraints(minHeight:48,minWidth:48),
    icon:Badge(isLabelVisible:count>0,label:Text('$count'),child:const Icon(Icons.tune_rounded)));
}

/// Removable facets, with horizontal scrolling rather than repeated lines.
class AppFilterSummaryBar extends StatelessWidget {
  const AppFilterSummaryBar({super.key,required this.labels,required this.onRemove,
    this.keys=const []});
  final List<String> labels;
  final List<Key> keys;
  final ValueChanged<int> onRemove;
  @override
  Widget build(BuildContext context){
    if(labels.isEmpty)return const SizedBox.shrink();
    final ui=AppUiTokens.of(context);
    return SingleChildScrollView(scrollDirection:Axis.horizontal,
      padding:EdgeInsets.symmetric(horizontal:ui.pageHorizontalPadding),
      child:Row(children:[for(final (i,label) in labels.indexed)
        Padding(padding:EdgeInsets.only(right:ui.itemGap/2),child:InputChip(
          key:i<keys.length?keys[i]:null,label:Text(label),onDeleted:()=>onRemove(i),
          deleteButtonTooltipMessage:'Quitar $label',visualDensity:VisualDensity.standard,
          materialTapTargetSize:MaterialTapTargetSize.padded))]));
  }
}
