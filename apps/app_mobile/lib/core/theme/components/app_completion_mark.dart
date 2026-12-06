import 'package:flutter/material.dart';
import '../app_colors.dart';

/// Recorded completion is an accent state; semantic warning colors are independent.
class AppCompletionMark extends StatelessWidget {
  const AppCompletionMark({super.key,required this.completed,this.size=23});
  final bool completed;
  final double size;
  @override
  Widget build(BuildContext context){
    final colors=AppColors.of(context);
    return Icon(completed?Icons.check_circle_rounded:Icons.radio_button_unchecked,
      size:size,color:completed?colors.primary:colors.textSecondary);
  }
}
