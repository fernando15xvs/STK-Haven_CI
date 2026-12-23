import 'package:core/features/workout/application/workout_entry_values.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:gym_tracker/core/layout/keyboard_field_navigation.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/core/utils/weight_converter.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class QuickSetEntryDialog {
  const QuickSetEntryDialog._();

  static int nextPendingIndex(WorkoutExercise exercise) {
    final working=exercise.sets.indexWhere((s)=>s.setType==WorkoutSetType.working&&!s.resolved);
    return working>=0?working:exercise.sets.indexWhere((s)=>!s.resolved);
  }

  static bool canOpen(WorkoutExercise exercise) {
    final index=nextPendingIndex(exercise);
    return index>=0&&!EquipmentIdentity.isNonMass(exercise.exerciseId)&&!exercise.usesUnilateralTracking(exercise.sets[index]);
  }

  static Future<void> show(
    BuildContext context,
    WidgetRef ref, {
    required int exerciseIndex,
    required WorkoutExercise exercise,
    required SettingsState settings,
  }) async {
    if(!canOpen(exercise))return;
    final setIndex=nextPendingIndex(exercise);

    await showDialog<void>(
      context: context,
      builder: (_) => _QuickSetEntryDialogBody(
        exerciseIndex: exerciseIndex,
        setIndex: setIndex,
        exercise: exercise,
        settings: settings,
        initial: exercise.sets[setIndex],
      ),
    );
  }
}

class _QuickSetEntryDialogBody extends ConsumerStatefulWidget {
  const _QuickSetEntryDialogBody({
    required this.exerciseIndex,
    required this.setIndex,
    required this.exercise,
    required this.settings,
    required this.initial,
  });

  final int exerciseIndex;
  final int setIndex;
  final WorkoutExercise exercise;
  final SettingsState settings;
  final WorkoutSet initial;

  @override
  ConsumerState<_QuickSetEntryDialogBody> createState() =>
      _QuickSetEntryDialogBodyState();
}

class _QuickSetEntryDialogBodyState
    extends ConsumerState<_QuickSetEntryDialogBody> {
  late final TextEditingController _weight;
  late final TextEditingController _reps;
  late final TextEditingController _rir;
  final _weightFocus=FocusNode();
  late final FocusNode _repsFocus;
  late final FocusNode _rirFocus;
  String? _validationMessage;

  @override
  void initState() {
    super.initState();
    final displayWeight = WeightConverter.displayWeight(
      widget.initial.weight,
      widget.settings.weightUnit,
    );
    _weight = TextEditingController(
      text: _number(displayWeight),
    );
    _reps = TextEditingController(
      text: widget.initial.reps <= 0 ? '' : '${widget.initial.reps}',
    );
    _rir = TextEditingController(
      text: widget.initial.rir == null ? '' : '${widget.initial.rir}',
    );
    _repsFocus = FocusNode();
    _rirFocus = FocusNode();
  }

  @override
  void dispose() {
    _weight.dispose();
    _reps.dispose();
    _rir.dispose();
    _weightFocus.dispose();
    _repsFocus.dispose();
    _rirFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.settings;
    final exercise = widget.exercise;
    final showRir=settings.isRirEnabled&&widget.initial.setType==WorkoutSetType.working;

    return AlertDialog(
      title: Text(
        'Serie ${widget.setIndex + 1} · ${exercise.exerciseNameSnapshot}',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: SingleChildScrollView(
          keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _weight,
                focusNode:_weightFocus,
                inputFormatters:const [NumericDraftFormatter()],
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Peso (${settings.weightUnit.label})',
                ),
                onSubmitted: (_) => _repsFocus.requestFocus(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _reps,
                inputFormatters:const [NumericDraftFormatter(integer:true)],
                focusNode: _repsFocus,
                keyboardType: TextInputType.number,
                textInputAction: showRir
                    ? TextInputAction.next
                    : TextInputAction.done,
                decoration: const InputDecoration(labelText: 'Repeticiones'),
                onSubmitted: (_) {
                  if (showRir) {
                    _rirFocus.requestFocus();
                  }
                },
              ),
              if (showRir) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _rir,
                  inputFormatters:const [NumericDraftFormatter(integer:true)],
                  focusNode: _rirFocus,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(labelText: 'RIR'),
                ),
              ],
              KeyboardFieldNavigation(fields:[_weightFocus,_repsFocus,if(showRir)_rirFocus],keyboardVisible:MobileKeyboard.isVisible(context)),
              if (_validationMessage != null) ...[
                const SizedBox(height: 12),
                Text(
                  _validationMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _save,
          icon: const Icon(Icons.check_rounded),
          label: const Text('Completar serie'),
        ),
      ],
    );
  }

  void _save() {
    final notifier=ref.read(activeWorkoutProvider.notifier);
    final live=notifier.entrySet(widget.exerciseIndex,widget.setIndex,instanceId:widget.exercise.instanceId,unilateral:false,setId:widget.initial.setId);
    if(live==null||live.resolved||!identical(live,widget.initial)){
      setState(()=>_validationMessage='Esta serie ya no está disponible.');
      return;
    }
    final entry=WorkoutEntryValues.completion(previous:WorkoutEntryValues.fromSet(live),
      weightText:_weight.text,repsText:_reps.text,rirText:_rir.text,
      displayedPreviousWeight:_number(WeightConverter.displayWeight(live.weight,widget.settings.weightUnit)),
      unit:widget.settings.weightUnit,rirEnabled:widget.settings.isRirEnabled&&live.setType==WorkoutSetType.working);
    if(entry==null){
      setState(()=>_validationMessage='Revisa peso, repeticiones y RIR. Peso 0 válido.');
      return;
    }
    if(notifier.recordBilateralEntry(widget.exerciseIndex,widget.setIndex,instanceId:widget.exercise.instanceId,setId:widget.initial.setId,entry:entry)){
      MobileKeyboard.dismiss();
      Navigator.pop(context);
    }else{setState(()=>_validationMessage='No se pudo registrar la serie.');}
  }

  static String _number(double value) => value % 1 == 0
      ? '${value.toInt()}'
      : value.toStringAsFixed(1);
}
