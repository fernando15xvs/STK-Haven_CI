import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import '../../data/recovery_note_repository.dart';

/// History and Home share the same private source; Home only shows presence.
class RecoveryPrivateNote extends ConsumerWidget {
  const RecoveryPrivateNote({super.key,required this.id,this.compact=false,this.expandable=false});
  final String id;
  final bool compact, expandable;
  @override
  Widget build(BuildContext context,WidgetRef ref) {
    final owner=ref.watch(recoveryNoteScopeProvider).asData?.value;
    if(owner==null||owner!=RecoveryNoteRepository.scope)return const SizedBox.shrink();
    final value=ref.watch(recoveryPrivateNoteProvider(id));
    final note=value.asData?.value;
    if(note==null||note.isEmpty){
      if(value.hasError&&!compact)return TextButton(
        onPressed:()=>ref.invalidate(recoveryPrivateNoteProvider(id)),
        child:const Text('Reintentar lectura de nota privada'));
      return const SizedBox.shrink();
    }
    final style=AppTypography.bodySmall.copyWith(color:AppColors.of(context).textSecondary);
    if (expandable && !compact) {
      return ExpansionTile(
        tilePadding:EdgeInsets.zero, childrenPadding:EdgeInsets.zero,
        leading:const Icon(Icons.lock_outline),
        title:Text('Nota privada',style:style),
        expandedCrossAxisAlignment:CrossAxisAlignment.start,
        children:[Align(alignment:Alignment.centerLeft,
          child:Text(note,style:AppTypography.bodyMedium))],
      );
    }
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      SizedBox(height:AppUiTokens.of(context).itemGap),
      Row(children:[
        Icon(compact?Icons.sticky_note_2_outlined:Icons.lock_outline,size:16,color:AppColors.of(context).textSecondary),
        const SizedBox(width:AppSpacing.xs),
        Expanded(child:Text(compact?'Nota registrada':'Nota privada',style:style)),
      ]),
      if(!compact)Padding(padding:const EdgeInsets.only(top:AppSpacing.xs),
        child:Text(note,style:AppTypography.bodyMedium)),
    ]);
  }
}

