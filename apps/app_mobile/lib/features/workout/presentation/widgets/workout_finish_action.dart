import 'package:flutter/material.dart';

/// Single finish action; session validation remains in the route and Core.
class WorkoutFinishAction extends StatelessWidget {
  const WorkoutFinishAction({super.key,required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    key:const ValueKey('workout_finish_header'),
    onPressed:onPressed,
    style:TextButton.styleFrom(
      padding:const EdgeInsets.symmetric(horizontal:6),
      minimumSize:const Size(48,48),
    ),
    child:const Text('Finalizar',semanticsLabel:'Finalizar entrenamiento'),
  );
}
