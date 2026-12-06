import 'package:core/features/progress/application/exercise_progress_calculator.dart';

/// Sorting is presentation-only: no PR or session data is changed.
enum ExerciseProgressOrder {
  recent('Recientes'),
  alphabetical('Alfabético'),
  sessions('Sesiones registradas'),
  improvement('Mayor mejora'),
  decline('Mayor descenso'),
  inactive('Inactividad');

  const ExerciseProgressOrder(this.label);
  final String label;
}

enum ExerciseTrendMetric {
  weight('Peso'),
  repetitions('Reps'),
  rir('RIR'),
  estimatedOneRm('e1RM'),
  volume('Volumen');

  const ExerciseTrendMetric(this.label);
  final String label;

  List<ExerciseProgressPoint> points(ExerciseProgressTrend trend) =>
      switch (this) {
        ExerciseTrendMetric.weight => trend.historyWeight,
        ExerciseTrendMetric.repetitions => trend.historyReps,
        ExerciseTrendMetric.rir => trend.historyRir,
        ExerciseTrendMetric.estimatedOneRm => trend.history1RM,
        ExerciseTrendMetric.volume => trend.historyVolume,
      };
}

/// Pure, stable comparator: no percentage is fabricated when only one
/// session exists. Those entries sort after comparable improvements/declines.
int compareExerciseProgress({
  required ExerciseProgressOrder order,
  required String firstName,
  required DateTime? firstDate,
  required double? firstChange,
  required String secondName,
  required DateTime? secondDate,
  required double? secondChange,
  int firstSessionCount = 0,
  int secondSessionCount = 0,
}) {
  final byName = normalizeProgressSearch(firstName).compareTo(normalizeProgressSearch(secondName));
  final aDate = firstDate ?? DateTime(1970);
  final bDate = secondDate ?? DateTime(1970);
  return switch (order) {
    ExerciseProgressOrder.recent =>
      bDate.compareTo(aDate) != 0 ? bDate.compareTo(aDate) : byName,
    ExerciseProgressOrder.alphabetical => byName,
    ExerciseProgressOrder.sessions => firstSessionCount==secondSessionCount ? byName : secondSessionCount.compareTo(firstSessionCount),
    ExerciseProgressOrder.inactive =>
      aDate.compareTo(bDate) != 0 ? aDate.compareTo(bDate) : byName,
    ExerciseProgressOrder.improvement => _byChange(
      firstChange, secondChange, descending: true, tie: byName),
    ExerciseProgressOrder.decline => _byChange(
      firstChange, secondChange, descending: false, tie: byName),
  };
}

int _byChange(double? a, double? b,
    {required bool descending, required int tie}) {
  if (a == null || !a.isFinite) return b == null || !b.isFinite ? tie : 1;
  if (b == null || !b.isFinite) return -1;
  final c = descending ? b.compareTo(a) : a.compareTo(b);
  return c == 0 ? tie : c;
}

/// Accent-insensitive Spanish catalog search; preserve names in storage.
String normalizeProgressSearch(String value) {
  var result=value.trim().toLowerCase();
  const accents={'á':'a','é':'e','í':'i','ó':'o','ú':'u','ü':'u','ñ':'n'};
  for(final pair in accents.entries){result=result.replaceAll(pair.key,pair.value);}
  return result.replaceAll(RegExp(r'[\u0300-\u036f]'),'');
}
