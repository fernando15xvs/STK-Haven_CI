import 'package:core/domain/models/verse.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';

/// Keeps the application note visually distinct from the Bible quotation.
class ContextualPassageDetails extends StatelessWidget {
  final Verse verse;
  final VoidCallback onReadChapter;
  final bool compact;

  const ContextualPassageDetails({
    super.key,
    required this.verse,
    required this.onReadChapter,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (verse.explanation?.isNotEmpty == true) ...[
          SizedBox(height: ui.itemGap),
          Text('¿Qué significa este pasaje?',
              style: compact ? textTheme.labelLarge : textTheme.titleMedium),
          SizedBox(height: ui.itemGap/2),
          Text(verse.explanation!, style: textTheme.bodyMedium),
        ],
        if (verse.reflectionQuestion?.isNotEmpty == true) ...[
          SizedBox(height: ui.itemGap),
          Container(width:double.infinity,padding:ui.compactCardInsets,
            decoration:BoxDecoration(color:colors.surfaceHigh,borderRadius:BorderRadius.circular(ui.cardRadius)),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('Para reflexionar',style:AppTypography.labelMedium.copyWith(color:colors.primary)),
              SizedBox(height:ui.itemGap/2),
              Text(verse.reflectionQuestion!,style:textTheme.bodyMedium?.copyWith(fontStyle:FontStyle.italic)),
            ])),
        ],
        SizedBox(height: ui.itemGap/2),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text('Leer el capítulo'),
            onPressed: onReadChapter,
          ),
        ),
      ],
    );
  }
}
