import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/core/utils/numeric_input.dart';
import 'package:gym_tracker/core/layout/keyboard_field_navigation.dart';
import 'dart:async';
import 'package:core/core/utils/weight_converter.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/tools/application/training_tools.dart';
import 'package:core/features/tools/application/training_timer.dart';
import 'package:core/features/workout/application/exercise_performance_memory.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/action_navigation_group.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/adaptive_action_row.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/barbell_calculator_modal.dart';

Future<void> _toolSheet(BuildContext context,Widget child) =>
    BottomActionSheet.open<void>(context: context, builder: (_) => child);

class TrainingToolsPage extends StatelessWidget {
  const TrainingToolsPage({super.key});
  static Future<void> show(BuildContext context) async {
    final choice=await BottomActionSheet.show<String>(context:context,title:'Herramientas',
      contentBuilder:(_)=>const TrainingToolsPage());
    if(!context.mounted)return;
    switch(choice){
      case 'oneRm':await OneRmTool.show(context);break;
      case 'plates':await BarbellCalculatorModal.show(context);break;
      case 'timer':await TrainingTimerTool.show(context);break;
    }
  }
  @override Widget build(BuildContext context)=>ActionNavigationGroup(children:[
    ActionNavigationTile(icon:Icons.calculate_outlined,title:'Calculadora 1RM',
      subtitle:'Fuerza estimada e intensidad',onTap:()=>Navigator.pop(context,'oneRm')),
    ActionNavigationTile(icon:Icons.fitness_center,title:'Calculadora de discos',
      subtitle:'Configura la carga de tu barra',onTap:()=>Navigator.pop(context,'plates')),
    ActionNavigationTile(icon:Icons.timer_outlined,title:'Temporizador',
      subtitle:'Cuenta regresiva y cronómetro',onTap:()=>Navigator.pop(context,'timer')),
  ]);
}
class OneRmTool extends ConsumerStatefulWidget {
  const OneRmTool({super.key,this.exerciseId,this.weightKg,this.reps});
  final String? exerciseId;
  final double? weightKg;
  final int? reps;
  static Future<void> show(BuildContext context,{String? exerciseId,double? weightKg,int? reps})=>
      _toolSheet(context,OneRmTool(exerciseId:exerciseId,weightKg:weightKg,reps:reps));
  @override ConsumerState<OneRmTool> createState()=>_OneRmToolState();
}
class _OneRmToolState extends ConsumerState<OneRmTool> {
  final _weight=TextEditingController();
  final _reps=TextEditingController();
  final _weightFocus=FocusNode(),_repsFocus=FocusNode();
  String? _exerciseId;
  String? _reference;
  late final WeightUnit _unit;
  @override void initState(){
    super.initState();
    _unit=ref.read(settingsProvider).weightUnit;
    _exerciseId=widget.exerciseId;
    if(widget.weightKg!=null && widget.reps!=null){
      _weight.text=WeightConverter.displayWeight(widget.weightKg!,_unit).toStringAsFixed(3);
      _reps.text='${widget.reps}';
      _reference='Serie de referencia · editable';
    }else if(_exerciseId!=null){
      _loadHistory(_exerciseId);
    }
  }
  void _loadHistory(String? id){
    _exerciseId=id;
    _weight.clear();_reps.clear();_reference=null;
    if(id==null)return;
    final memory=ExercisePerformanceMemory.latestForExercise(ref.read(workoutHistoryProvider),id);
    final set=memory?.latestRepresentativeSet;
    if(set==null)return;
    _weight.text=WeightConverter.displayWeight(set.performanceWeight,_unit).toStringAsFixed(3);
    _reps.text='${set.performanceReps}';
    _reference='Última serie completada · editable';
  }
  @override void dispose(){_weight.dispose();_reps.dispose();_weightFocus.dispose();_repsFocus.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final exercises=ref.watch(exerciseListProvider);
    final supported=exercises.where((e)=>ExerciseToolAdvisor.forExercise(e).primary.contains(TrainingToolKind.oneRm)).toList();
    final unit=_unit;
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    final typed=NumericInput.parseDecimal(_weight.text);
    final reps=NumericInput.parseInteger(_reps.text);
    final result=typed==null||reps==null?0.0:OneRmCalculator.estimate(weight:WeightConverter.toCanonicalKg(typed,unit),reps:reps);
    return AppSheetFrame(title:'Calculadora 1RM',onClose:()=>Navigator.pop(context),
      maxHeightFraction:0.85,content:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
      DropdownButtonFormField<String>(
        key:ValueKey(_exerciseId),initialValue:supported.any((e)=>e.id==_exerciseId)?_exerciseId:'',
        isExpanded:true,decoration:const InputDecoration(labelText:'Ejercicio (opcional)'),
        items:[const DropdownMenuItem(value:'',child:Text('Cálculo manual')),
          for(final Exercise e in supported) DropdownMenuItem(value:e.id,child:Text(e.name,overflow:TextOverflow.ellipsis))],
        onChanged:(value)=>setState(()=>_loadHistory(value==null||value.isEmpty?null:value))),
      if(_reference!=null) Text(_reference!,style:AppTypography.bodySmall),
      SizedBox(height:ui.itemGap),
      TextField(controller:_weight,focusNode:_weightFocus,keyboardType:const TextInputType.numberWithOptions(decimal:true),inputFormatters:const [NumericDraftFormatter()],textInputAction:TextInputAction.next,
        decoration:InputDecoration(labelText:'Peso (${unit.label})'),
        onChanged:(_)=>setState(()=>_reference=null)),
      SizedBox(height:ui.itemGap),
      TextField(controller:_reps,focusNode:_repsFocus,keyboardType:TextInputType.number,inputFormatters:const [NumericDraftFormatter(integer:true)],textInputAction:TextInputAction.done,
        decoration:const InputDecoration(labelText:'Repeticiones (1–10)'),
        onChanged:(_)=>setState(()=>_reference=null)),
      KeyboardFieldNavigation(fields:[_weightFocus,_repsFocus]),
      SizedBox(height:ui.sectionGap),
      if(result>0 && result.isFinite)...[
        PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('1RM estimado',style:AppTypography.bodyMedium),
          Text(WeightConverter.formatWeight(result,unit),style:AppTypography.headlineLarge.copyWith(color:colors.primary)),
        ])),
        const SizedBox(height:10),
        for(final entry in OneRmCalculator.percentageTable(result).entries)
          Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[
            Expanded(child:Text('${entry.key}%')),
            Text(WeightConverter.formatWeight(entry.value,unit)),
          ])),
      ]else const Text('Introduce un peso positivo y entre 1 y 10 repeticiones.'),
      SizedBox(height:ui.itemGap),
      const Text('Referencia aproximada. No cambia series, récords ni objetivos de carga.'),
    ]));
  }
}

class TrainingTimerTool extends ConsumerStatefulWidget {
  const TrainingTimerTool({super.key});
  static Future<void> show(BuildContext context)=>_toolSheet(context,const TrainingTimerTool());
  @override ConsumerState<TrainingTimerTool> createState()=>_TrainingTimerToolState();
}
class _TrainingTimerToolState extends ConsumerState<TrainingTimerTool> with WidgetsBindingObserver {
  Timer? _repaint;
  final _minutes=TextEditingController(),_seconds=TextEditingController();
  final _minutesFocus=FocusNode(),_secondsFocus=FocusNode();
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setDurationDraft(ref.read(trainingTimerProvider).duration);
    _repaint=Timer.periodic(const Duration(milliseconds:250),(_){if(mounted && ref.read(trainingTimerProvider).running)setState((){});});
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed){ref.read(trainingTimerProvider.notifier).refresh();if(mounted)setState((){});}
  }
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);_repaint?.cancel();_minutes.dispose();_seconds.dispose();_minutesFocus.dispose();_secondsFocus.dispose();super.dispose();}
  void _setDurationDraft(int duration){
    _minutes.text='${duration~/60}';
    _seconds.text='${duration%60}';
  }
  String _format(int value)=>'${(value~/60).toString().padLeft(2,'0')}:${(value%60).toString().padLeft(2,'0')}';
  @override Widget build(BuildContext context){
    final timer=ref.watch(trainingTimerProvider);
    final controller=ref.read(trainingTimerProvider.notifier);
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    final now=DateTime.now();
    return AppSheetFrame(title:'Temporizador',onClose:()=>Navigator.pop(context),
      maxHeightFraction:0.85,content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(spacing:ui.itemGap/2,runSpacing:ui.itemGap/2,children:[
        AppFilterChoice(label:const Text('Cuenta regresiva'),selected:!timer.stopwatch,accentSelection:true,
          onSelected:timer.running?null:(selected){if(selected&&timer.stopwatch)controller.configure(timer.duration);}),
        AppFilterChoice(label:const Text('Cronómetro'),selected:timer.stopwatch,accentSelection:true,
          onSelected:timer.running?null:(selected){if(selected&&!timer.stopwatch)controller.configure(timer.duration,stopwatch:true);}),
      ]),
      SizedBox(height:ui.itemGap),
      PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(timer.completeAt(now)?'Intervalo finalizado':timer.running?'En curso':timer.elapsed>0?'En pausa':'Listo',
          textAlign:TextAlign.center,style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
        Text(_format(timer.displayAt(now)),textAlign:TextAlign.center,
          style:AppTypography.displayMedium.copyWith(color:colors.primary)),
      ])),
      SizedBox(height:ui.itemGap),
      if(!timer.stopwatch)...[
        Wrap(spacing:ui.itemGap/2,runSpacing:ui.itemGap/2,children:[
          for(final seconds in [30,60,90,120,180])
            AppFilterChoice(label:Text('${seconds}s'),selected:timer.duration==seconds,accentSelection:true,
              onSelected:timer.running?null:(selected){if(selected&&timer.duration!=seconds){_setDurationDraft(seconds);controller.configure(seconds);}}),
        ]),
        SizedBox(height:AppUiTokens.of(context).itemGap),
        ExpansionTile(tilePadding:EdgeInsets.zero,shape:const Border(),collapsedShape:const Border(),title:const Text('Personalizar duración'),
          children:[
            KeyboardFieldGroup(fields:[_minutesFocus,_secondsFocus],child:Row(children:[
              Expanded(child:TextField(controller:_minutes,focusNode:_minutesFocus,
                enabled:!timer.running,keyboardType:TextInputType.number,
                inputFormatters:const [NumericDraftFormatter(integer:true)],textInputAction:TextInputAction.next,
                decoration:const InputDecoration(labelText:'Minutos'))),
              SizedBox(width:AppUiTokens.of(context).itemGap),
              Expanded(child:TextField(controller:_seconds,focusNode:_secondsFocus,
                enabled:!timer.running,keyboardType:TextInputType.number,
                inputFormatters:const [NumericDraftFormatter(integer:true)],textInputAction:TextInputAction.done,
                decoration:const InputDecoration(labelText:'Segundos'))),
            ])),
            KeyboardFieldNavigation(fields:[if(!timer.running)...[_minutesFocus,_secondsFocus]]),
            TextButton(onPressed:timer.running?null:(){
              final duration=TrainingTimerState.durationFromParts(
                NumericInput.parseInteger(_minutes.text),NumericInput.parseInteger(_seconds.text));
              if(duration!=null){MobileKeyboard.dismiss();controller.configure(duration);}
              else ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Usa 0–1440 minutos y 0–59 segundos, hasta 24 horas.')));
            },child:const Text('Aplicar duración')),
          ]),

      ],
      SizedBox(height:ui.itemGap),
      const Text('Independiente del descanso de entrenamiento. El tiempo sigue al cerrar esta hoja; los avisos requieren permiso del dispositivo.'),
    ]),footer:AdaptiveActionRow(weights:const [3,2],children:[
        FilledButton.icon(onPressed:timer.running?controller.pause:controller.start,
          icon:Icon(timer.running?Icons.pause:Icons.play_arrow),label:Text(timer.running?'Pausar':'Iniciar')),
        OutlinedButton(onPressed:controller.reset,child:const Text('Reiniciar')),
      ]));
  }
}
