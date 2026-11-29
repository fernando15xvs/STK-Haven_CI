import 'package:core/core/utils/numeric_input.dart';
import 'package:core/core/utils/weight_converter.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';

/// Canonical values for both bilateral and unilateral editors, including quick
/// entry. A zero load is valid; zero repetitions only belong to pending drafts.
class WorkoutEntryValues {
  const WorkoutEntryValues({required this.weight,required this.reps,required this.rir});
  final double weight;
  final int reps;
  final int? rir;

  bool get canComplete => weight.isFinite && weight>=0 && reps>0 && (rir==null||rir!>=0);

  static WorkoutEntryValues fromSet(WorkoutSet set,{WorkoutSide? side}) =>
    WorkoutEntryValues(weight:side==null?set.weight:set.weightForSide(side),
      reps:side==null?set.reps:set.repsForSide(side),
      rir:side==null?set.rir:set.rirForSide(side));

  /// Retain the exact canonical value if the displayed rounded text did not
  /// change. Invalid intermediate text preserves each independent last value.
  static WorkoutEntryValues draft({required WorkoutEntryValues previous,
    required String weightText,required String repsText,required String rirText,
    required String displayedPreviousWeight,required WeightUnit unit,required bool rirEnabled}) {
    final weight=NumericInput.parseDecimal(weightText);
    final reps=NumericInput.parseInteger(repsText);
    final rir=NumericInput.parseInteger(rirText);
    return WorkoutEntryValues(
      weight:weight==null||weight==NumericInput.parseDecimal(displayedPreviousWeight)?previous.weight:WeightConverter.toCanonicalKg(weight,unit),
      reps:reps??previous.reps,
      rir:!rirEnabled?previous.rir:rirText.trim().isEmpty?null:rir??previous.rir);
  }

  /// Completion requires all visible inputs to be valid; an empty optional
  /// RIR means unknown, not zero. Disabled RIR is preserved.
  static WorkoutEntryValues? completion({required WorkoutEntryValues previous,
    required String weightText,required String repsText,required String rirText,
    required String displayedPreviousWeight,required WeightUnit unit,required bool rirEnabled}) {
    if(NumericInput.parseDecimal(weightText)==null||
       NumericInput.parseInteger(repsText)==null||
       (rirEnabled&&rirText.trim().isNotEmpty&&NumericInput.parseInteger(rirText)==null))return null;
    final value=draft(previous:previous,weightText:weightText,repsText:repsText,rirText:rirText,
      displayedPreviousWeight:displayedPreviousWeight,unit:unit,rirEnabled:rirEnabled);
    return value.canComplete?value:null;
  }

  WorkoutSet applyTo(WorkoutSet set,{bool? completed}) =>
    set.copyWith(weight:weight,reps:reps,rir:rir,clearRir:rir==null,completed:completed);
}
