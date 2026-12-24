import 'package:flutter/material.dart';
import '../app_colors.dart';

class SectionHeading extends StatelessWidget {
  final String title;
  final Color? color;

  const SectionHeading({super.key, required this.title, this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: AppTypography.labelMedium.copyWith(
        letterSpacing: 1.2,
        color: color ?? AppColors.of(context).textSecondary,
      ),
    );
  }
}


/// Title and optional trailing action stay readable when system text grows.
class SectionHeadingRow extends StatelessWidget {
  const SectionHeadingRow({super.key, required this.heading, required this.action});
  final Widget heading, action;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder:(context, limits) {
    if (limits.maxWidth < 280 || MediaQuery.textScalerOf(context).scale(14) > 21) {
      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        heading, Align(alignment:Alignment.centerRight,child:action),
      ]);
    }
    return Row(children:[Expanded(child:heading),action]);
  });
}
