import 'package:core/core/utils/weight_converter.dart';
import 'package:core/domain/models/personal_record.dart';
import 'package:core/domain/models/progression_suggestion.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';

/// Centralises ALL user-facing formatting of physical quantities.
class FitnessFormatter {
  FitnessFormatter._();

  /// Whole-minute recorded duration, preserving a measured zero.
  static String formatDurationMinutes(int minutes) {
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    return [if (hours > 0) '$hours h',
      if (remainder > 0 || hours == 0) '$remainder min'].join(' ');
  }

  static String formatWeight(double weightKg, WeightUnit unit) {
    return WeightConverter.formatWeight(weightKg, unit);
  }

  /// Historical side values require actual completion and detail; legacy
  /// shared records must not masquerade as independent side evidence.
  static String? formatRecordedSide(WorkoutSet set,WorkoutSide side,WeightUnit unit) {
    if(!set.completedForSide(side) ||
        !(side==WorkoutSide.left?set.hasLeftSideData:set.hasRightSideData))return null;
    final rir=set.rirForSide(side);
    final label=side==WorkoutSide.left?set.leftResistanceLabel:set.rightResistanceLabel;
    return '${side.shortLabel}: ${label==null?formatWeight(set.weightForSide(side),unit):'Ajuste $label'} × ${set.repsForSide(side)}${rir==null?'':' · RIR $rir'}';
  }

  static String formatRecordedSet(WorkoutSet set,WeightUnit unit) {
    final sides=[for(final side in WorkoutSide.values)
      if(formatRecordedSide(set,side,unit) case final String label)label];
    if(sides.isNotEmpty)return sides.join(' · ');
    final rir=set.performanceRir;
    return '${set.resistanceLabel==null?formatWeight(set.performanceWeight,unit):'Ajuste ${set.resistanceLabel}'} × ${set.performanceReps}${rir==null?'':' · RIR $rir'}';
  }

  /// Same fixed decimal convention for dated body measurements on mobile.
  static String formatMeasuredWeight(double weightKg,WeightUnit unit,{bool includeUnit=true}) {
    final value=WeightConverter.displayWeight(weightKg,unit).toStringAsFixed(1).replaceAll('.',',');
    return includeUnit?'$value ${unit.label}':value;
  }

  /// Rounded display values must not imply a direction when they read zero.
  static String formatWeightChange(double differenceKg,WeightUnit unit) {
    final value=WeightConverter.displayWeight(differenceKg,unit);
    final magnitude=value.abs().toStringAsFixed(1);
    if(magnitude=='0.0')return 'Sin cambio';
    return '${value<0?'-':'+'}${magnitude.replaceAll('.',',')} ${unit.label}';
  }

  static String formatVolume(double volumeKg, WeightUnit unit) {
    final converted = WeightConverter.displayWeight(volumeKg, unit);
    final label = unit.label;
    if (converted >= 1000) {
      return '${(converted / 1000).toStringAsFixed(1)}k $label';
    }
    return '${converted.toStringAsFixed(0)} $label';
  }

  /// Recorded load × repetitions, not a physical mass or a target.
  static String formatRecordedVolume(double valueKg, WeightUnit unit) {
    final value=WeightConverter.displayWeight(valueKg,unit);
    final rounded=value.toStringAsFixed(1);
    final text=rounded.endsWith('.0')?rounded.substring(0,rounded.length-2):rounded.replaceAll('.',',');
    return '$text ${unit.label}·reps';
  }

  static String formatProgressionTarget(
    double suggestedWeightKg,
    int repsMin,
    int repsMax,
    WeightUnit unit,
  ) {
    final displayValue = WeightConverter.displayWeight(suggestedWeightKg, unit);
    final weightStr = displayValue % 1 == 0
        ? '${displayValue.toInt()}'
        : displayValue.toStringAsFixed(1);
    final repsStr = repsMin == repsMax ? '$repsMin' : '$repsMin-$repsMax';
    return '$weightStr ${unit.label} × $repsStr';
  }

  static String progressionTitle(ProgressionSuggestion suggestion) {
    if (suggestion.reason == ProgressionReason.differentRepContext) {
      return 'Contexto distinto entre rutinas';
    }
    return switch (suggestion.type) {
      ProgressionType.increase => 'Progresión gradual disponible',
      ProgressionType.maintain => 'Mantén la referencia',
      ProgressionType.deload => 'Ajuste opcional de descarga',
      ProgressionType.insufficientData => 'Registra más datos',
    };
  }

  static String progressionExplanation(ProgressionSuggestion suggestion) {
    return switch (suggestion.reason) {
      ProgressionReason.consistentTopRange =>
        'Dos sesiones comparables alcanzaron el rango alto con margen suficiente.',
      ProgressionReason.exceededRepRange =>
        'Superaste el máximo de reps en alguna serie. Consolida las series con técnica y margen antes de subir la carga.',
      ProgressionReason.incrementExceedsSafeStep =>
        'El siguiente salto de tu equipo supera el 5% de esta carga. No se sugiere un paso de peso imposible; considera un incremento menor o mantén la carga.',
      ProgressionReason.confirmTopRange =>
        'Alcanzaste el rango alto una vez; confírmalo con ejecución estable antes de cambiar la carga.',
      ProgressionReason.buildRepetitions =>
        'Mantén la carga y prioriza repeticiones controladas dentro del rango.',
      ProgressionReason.incompleteWorkSets =>
        'Faltan series efectivas completadas para calcular una referencia fiable.',
      ProgressionReason.missingRir =>
        'Falta el RIR de alguna serie; no se propone aumentar la carga.',
      ProgressionReason.effortTooHigh =>
        'El esfuerzo quedó muy cerca del límite; mantén la carga y prioriza control.',
      ProgressionReason.recoveryCaution =>
        'El check-in sugiere moderar la exigencia; no se propone aumentar la carga.',
      ProgressionReason.invalidLoad =>
        'La carga registrada no permite calcular un incremento fiable.',
      ProgressionReason.plateau =>
        'Varias sesiones sin cambio sugieren valorar una descarga temporal.',
      ProgressionReason.differentRepContext =>
        'La última ejecución usa un rango de repeticiones distinto. Se conserva la carga como referencia y se usa e1RM/RIR como contexto, sin copiar una progresión automática.',
    };
  }

  static String progressionEvidence(ProgressionSuggestion suggestion) {
    final sourceParts = <String>[];
    final sourceDate = suggestion.sourcePerformedAt;
    if (sourceDate != null) {
      sourceParts.add('Última vez: ${_shortDate(sourceDate)}');
    }
    final routine = suggestion.sourceRoutineName?.trim();
    if (routine != null && routine.isNotEmpty) sourceParts.add(routine);

    if (suggestion.differentContext) {
      sourceParts.add('Contexto distinto');
      if (suggestion.sourceRepsMin != null && suggestion.sourceRepsMax != null) {
        final min = suggestion.sourceRepsMin!;
        final max = suggestion.sourceRepsMax!;
        sourceParts.add(min == max ? '$min reps' : '$min-$max reps');
      }
      if (suggestion.sourceEstimated1RmKg != null) {
        sourceParts.add('e1RM/RIR considerado');
      }
      return sourceParts.join(' · ');
    }

    if (sourceParts.isNotEmpty) {
      if (suggestion.evidenceSessions > 1) {
        sourceParts.add('${suggestion.evidenceSessions} sesiones comparables');
      }
      return sourceParts.join(' · ');
    }

    if (suggestion.evidenceSessions <= 1) {
      return 'Basado en la sesión más reciente';
    }
    return 'Basado en ${suggestion.evidenceSessions} sesiones comparables';
  }

  static String _shortDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month';
  }

  static const String progressionSafetyNote =
      'Referencia opcional: la técnica, el control y entrenar sin molestias tienen prioridad.';

  static String formatPRValue(double valueKg, PRType type, WeightUnit unit) {
    switch (type) {
      case PRType.maxWeight:
      case PRType.estimated1RM:
        return formatWeight(valueKg, unit);
      case PRType.bestSetVolume:
        return _formatSetVolume(valueKg, unit);
    }
  }

  static String _formatSetVolume(double volumeKg, WeightUnit unit) {
    final converted = WeightConverter.displayWeight(volumeKg, unit);
    final label = unit.label;
    if (converted % 1 == 0) {
      return '${converted.toInt()} $label·reps';
    }
    return '${converted.toStringAsFixed(1)} $label·reps';
  }
}
