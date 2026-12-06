import 'dart:math' as math;

import 'package:core/core/utils/fitness_math.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart' show isRecordedWorkingSet;

class ExerciseProgressPoint {
  final DateTime date;
  final double value;

  const ExerciseProgressPoint({required this.date, required this.value});
}

class ExerciseSessionPerformance {
  final String sessionId;
  final DateTime date;
  final String? routineId;
  final String routineName;
  final double bestWeight;
  final int bestReps;
  final double? averageRir;
  final double estimated1RM;
  final double volume;
  final int completedWorkingSets;
  final double? leftEstimated1RM;
  final int maxReps;
  final double? rightEstimated1RM;
  final double? leftVolume;
  final double? rightVolume;
  final bool hasCompleteVolume;
  final bool usesLimitingSide;

  const ExerciseSessionPerformance({
    required this.sessionId,
    required this.date,
    required this.routineId,
    required this.routineName,
    required this.bestWeight,
    required this.bestReps,
    required this.averageRir,
    required this.estimated1RM,
    required this.volume,
    required this.completedWorkingSets,
    this.leftEstimated1RM,
    this.maxReps = 0,
    this.rightEstimated1RM,
    this.leftVolume,
    this.rightVolume,
    this.hasCompleteVolume = true,
    this.usesLimitingSide = false,
  });

  bool get hasRecordedPair => bestReps > 0 && bestWeight.isFinite && bestWeight >= 0;
  double? get recordedWeight => hasRecordedPair ? bestWeight : null;
  int? get recordedReps => hasRecordedPair ? bestReps : null;
  double? get recordedVolume => hasCompleteVolume && volume.isFinite && volume >= 0 ? volume : null;

  bool get hasUnilateralDetail =>
      leftEstimated1RM != null ||
      rightEstimated1RM != null ||
      leftVolume != null ||
      rightVolume != null;
}

class ExerciseSessionComparison {
  final ExerciseSessionPerformance latest;
  final ExerciseSessionPerformance previous;

  const ExerciseSessionComparison({
    required this.latest,
    required this.previous,
  });

  double get weightDelta => latest.bestWeight - previous.bestWeight;
  int get repsDelta => latest.bestReps - previous.bestReps;
  bool get hasComparablePair => latest.hasRecordedPair && previous.hasRecordedPair && latest.usesLimitingSide == previous.usesLimitingSide;
  double? get comparableWeightDelta => hasComparablePair ? weightDelta : null;
  int? get comparableRepsDelta => hasComparablePair ? repsDelta : null;
  double? get comparableVolumeDelta => latest.recordedVolume != null && previous.recordedVolume != null && latest.usesLimitingSide == previous.usesLimitingSide ? volumeDelta : null;
  double? get rirDelta => latest.averageRir == null || previous.averageRir == null
      ? null
      : latest.averageRir! - previous.averageRir!;
  double get estimated1RmDelta => latest.estimated1RM - previous.estimated1RM;
  double? get comparableEstimated1RmDelta => latest.usesLimitingSide == previous.usesLimitingSide && latest.estimated1RM > 0 && previous.estimated1RM > 0 && latest.estimated1RM.isFinite && previous.estimated1RM.isFinite ? estimated1RmDelta : null;
  double get volumeDelta => latest.volume - previous.volume;
}

class ExerciseProgressTrend {
  final double current1RM;
  final double? absoluteChange30Days;
  final double? percentChange30Days;
  final List<ExerciseProgressPoint> history1RM;
  final List<ExerciseProgressPoint> historyWeight;
  final List<ExerciseProgressPoint> historyReps;
  final List<ExerciseProgressPoint> historyRir;
  final List<ExerciseProgressPoint> historyVolume;
  final int chartPointLimit;
  final List<ExerciseSessionPerformance> sessions;
  final int sessionCount;
  final int completedWorkSets;
  final double totalVolume;
  final double maxWeight;
  final double bestSetVolume;
  final double lastSessionVolume;
  final DateTime? lastPerformedAt;
  final bool hasRecordedSetVolume;

  const ExerciseProgressTrend({
    required this.current1RM,
    this.absoluteChange30Days,
    this.percentChange30Days,
    required this.history1RM,
    this.historyWeight = const [],
    this.historyReps = const [],
    this.historyRir = const [],
    this.historyVolume = const [],
    this.chartPointLimit = 120,
    this.sessions = const [],
    this.sessionCount = 0,
    this.completedWorkSets = 0,
    this.totalVolume = 0,
    this.maxWeight = 0,
    this.bestSetVolume = 0,
    this.lastSessionVolume = 0,
    this.lastPerformedAt,
    this.hasRecordedSetVolume = false,
  });

  bool get hasRecordedLoad => sessions.any((s)=>s.hasRecordedPair);

  /// Recorded pair from one session, never a combination of independent maxima.
  /// Equal loads prefer more recorded repetitions, then the earliest observation.
  ExerciseSessionPerformance? get bestRecordedLoadSession {
    ExerciseSessionPerformance? best;
    for(final session in sessions) {
      final weight=session.recordedWeight;
      final reps=session.recordedReps;
      if(weight==null||reps==null)continue;
      if(best==null||weight>best.bestWeight||
          (weight==best.bestWeight&&(reps>best.bestReps||
            (reps==best.bestReps&&session.date.isBefore(best.date))))) {
        best=session;
      }
    }
    return best;
  }

  int get maxRecordedReps => sessions.fold<int>(0,
    (best,session)=>math.max(best,math.max(session.maxReps,session.bestReps)));

  /// Peak among all eligible session observations supplied to this trend.
  /// For a lifetime PR, call calculateTrend with an unrestricted start date.
  /// Never derive the peak from downsampled chart points: sampling may omit it.
  double get bestRecorded1RM {
    var best = 0.0;
    for (final session in sessions) {
      final estimate = session.estimated1RM;
      if (estimate.isFinite && estimate > best) best = estimate;
    }
    return best;
  }

  DateTime? get bestRecorded1RMAt {
    if (bestRecorded1RM <= 0) return null;
    ExerciseSessionPerformance? peak;
    for (final session in sessions) {
      if (session.estimated1RM == bestRecorded1RM &&
          (peak == null || session.date.isBefore(peak.date))) {
        peak = session;
      }
    }
    return peak?.date;
  }

  bool get hasRecordedWork => sessionCount > 0;
  ExerciseSessionPerformance? get latestSession =>
      sessions.isEmpty ? null : sessions.last;
  ExerciseSessionPerformance? get previousSession =>
      sessions.length < 2 ? null : sessions[sessions.length - 2];

  ExerciseSessionComparison? get latestComparison {
    final latest = latestSession;
    final previous = previousSession;
    if (latest == null || previous == null) return null;
    return ExerciseSessionComparison(latest: latest, previous: previous);
  }

  /// Informational signal only. It means the last three e1RM observations are
  /// within a narrow two-percent band; it is not a diagnosis nor an automatic
  /// reason to deload.
  bool get hasPlateauSignal {
    final valid = sessions.where((item) => item.estimated1RM > 0).toList();
    if (valid.length < 3) return false;
    final recent = valid.sublist(valid.length - 3);
    final values = recent.map((item) => item.estimated1RM).toList();
    final high = values.reduce(math.max);
    final low = values.reduce(math.min);
    if (high <= 0) return false;
    return ((high - low) / high) <= 0.02;
  }

  /// Absolute latest e1RM difference between sides as a percentage of the
  /// stronger side. Presented as neutral information, never as a body judgment.
  double? get latestSideDifferencePercent {
    final latest = latestSession;
    final left = latest?.leftEstimated1RM;
    final right = latest?.rightEstimated1RM;
    return ExerciseProgressCalculator.sideDifferencePercent(left,right);
  }
}

class ExerciseProgressCalculator {
  /// Percentage relative to the larger observed side. Zero vs positive is
  /// valid, missing or two zeros do not have a defined comparison.
  static double? sideDifferencePercent(double? left,double? right) {
    if(left==null||right==null||!left.isFinite||!right.isFinite||left<0||right<0)return null;
    final denominator=math.max(left,right);
    return denominator>0?(left-right).abs()/denominator*100:null;
  }

  /// Only recorded, completed side pairs qualify; never fill missing side
  /// values with shared legacy fields for side-specific statistics.
  static ({double weight,int reps})? recordedSide(WorkoutSet set,WorkoutSide side) {
    final weight=side==WorkoutSide.left?set.leftWeight:set.rightWeight;
    final reps=side==WorkoutSide.left?set.leftReps:set.rightReps;
    if(!set.completedForSide(side)||weight==null||reps==null||!weight.isFinite||weight<0||reps<=0)return null;
    return (weight:weight,reps:reps);
  }

  /// Use the limiting actual pair, not independent minima of weight and reps.
  static ({double weight,int reps})? representativePair(WorkoutSet set) {
    if(!set.hasDetailedSideData) {
      return set.weight.isFinite&&set.weight>=0&&set.reps>0
        ?(weight:set.weight,reps:set.reps):null;
    }
    final l=recordedSide(set,WorkoutSide.left),r=recordedSide(set,WorkoutSide.right);
    if(l==null||r==null)return null;
    final le=FitnessMath.estimated1RM(l.weight,l.reps);
    final re=FitnessMath.estimated1RM(r.weight,r.reps);
    if(le!=null&&re!=null)return le<=re?l:r;
    // A bodyweight observation may have no e1RM. Preserve the actual pair
    // for load/reps rather than inventing a strength estimate.
    return l.weight<r.weight||(l.weight==r.weight&&l.reps<=r.reps)?l:r;
  }

  /// Global exercise dashboard keyed by [exerciseId]. Routine membership is
  /// context only. Aggregate metrics use all filtered sessions while chart
  /// collections are downsampled independently.
  static ExerciseProgressTrend calculateTrend(
    List<WorkoutSession> history,
    String exerciseId, {
    DateTime? from,
    DateTime? to,
    int maxChartPoints = 120,
  }) {
    final performances = <ExerciseSessionPerformance>[];
    var completedWorkSets = 0;
    var totalVolume = 0.0;
    var maxWeight = 0.0;
    var bestSetVolume = 0.0;
    var hasRecordedSetVolume = false;

    for (final session in history) {
      if (from != null && session.finishedAt.isBefore(from)) continue;
      if (to != null && !session.finishedAt.isBefore(to)) continue;

      var max1RmInSession = 0.0;
      var bestWeightInSession = 0.0;
      var repsAtBestWeight = 0;
      var maxRepsInSession = 0;
      var sessionVolume = 0.0;
      var sessionCompletedSets = 0;
      var rirTotal = 0.0;
      var rirCount = 0;
      double? leftBest1Rm;
      double? rightBest1Rm;
      var leftRawVolume = 0.0;
      var rightRawVolume = 0.0;
      var hasLeftDetail = false;
      var hasRightDetail = false;
      var hasCompleteVolume = true;
      var usesLimitingSide = false;

      for (final exercise in session.exercises.where(
        (item) => item.exerciseId == exerciseId,
      )) {
        for (final set in exercise.sets) {
          if (!isRecordedWorkingSet(set)) continue;

          sessionCompletedSets++;
          completedWorkSets++;
          final pair = representativePair(set);
          // Preserve the legacy per-side average convention, but do not
          // fill missing explicit side evidence with shared legacy fields.
          final rawVolume = set.performedVolume;
          final validVolume = pair != null && rawVolume.isFinite && rawVolume >= 0;
          final setVolume = validVolume ? rawVolume : 0.0;
          hasCompleteVolume = hasCompleteVolume && validVolume;
          hasRecordedSetVolume = hasRecordedSetVolume || validVolume;
          sessionVolume += setVolume;
          totalVolume += setVolume;
          usesLimitingSide = usesLimitingSide || set.hasDetailedSideData;
          final performanceWeight = pair?.weight ?? 0.0;
          final performanceReps = pair?.reps ?? 0;
          if(performanceReps>maxRepsInSession)maxRepsInSession=performanceReps;
          if (performanceWeight > maxWeight) maxWeight = performanceWeight;
          if (performanceWeight > bestWeightInSession ||
              (performanceWeight == bestWeightInSession &&
                  performanceReps > repsAtBestWeight)) {
            bestWeightInSession = performanceWeight;
            repsAtBestWeight = performanceReps;
          }
          if (setVolume > bestSetVolume) bestSetVolume = setVolume;

          final rir = set.hasDetailedSideData
            ? (set.leftCompleted && set.rightCompleted && set.leftRir!=null && set.rightRir!=null
              ? math.min(set.leftRir!,set.rightRir!) : null)
            : set.performanceRir;
          if (rir != null && rir >= 0 && rir <= 10) {
            rirTotal += rir;
            rirCount++;
          }

          final estimated = FitnessMath.estimated1RM(
            performanceWeight,
            performanceReps,
          );
          if (estimated != null && estimated > max1RmInSession) {
            max1RmInSession = estimated;
          }

          if (set.hasDetailedSideData) {
            final left=recordedSide(set,WorkoutSide.left);
            final right=recordedSide(set,WorkoutSide.right);
            if (left!=null) {
              hasLeftDetail = true;
              final weight = left.weight;
              final reps = left.reps;
              leftRawVolume += weight * reps;
              final estimate = FitnessMath.estimated1RM(weight, reps);
              if (estimate != null &&
                  (leftBest1Rm == null || estimate > leftBest1Rm)) {
                leftBest1Rm = estimate;
              }
            }
            if (right!=null) {
              hasRightDetail = true;
              final weight = right.weight;
              final reps = right.reps;
              rightRawVolume += weight * reps;
              final estimate = FitnessMath.estimated1RM(weight, reps);
              if (estimate != null &&
                  (rightBest1Rm == null || estimate > rightBest1Rm)) {
                rightBest1Rm = estimate;
              }
            }
          }
        }
      }

      if (sessionCompletedSets == 0) continue;
      performances.add(
        ExerciseSessionPerformance(
          sessionId: session.id,
          date: session.finishedAt,
          routineId: session.routineId,
          routineName: session.routineNameSnapshot,
          bestWeight: bestWeightInSession,
          bestReps: repsAtBestWeight,
          maxReps: maxRepsInSession,
          averageRir: rirCount == 0 ? null : rirTotal / rirCount,
          estimated1RM: max1RmInSession,
          volume: sessionVolume,
          completedWorkingSets: sessionCompletedSets,
          leftEstimated1RM: hasLeftDetail ? leftBest1Rm : null,
          rightEstimated1RM: hasRightDetail ? rightBest1Rm : null,
          leftVolume: hasLeftDetail ? leftRawVolume : null,
          rightVolume: hasRightDetail ? rightRawVolume : null,
          hasCompleteVolume: hasCompleteVolume,
          usesLimitingSide: usesLimitingSide,
        ),
      );
    }

    performances.sort((a,b) {
      final order=a.date.compareTo(b.date);
      return order==0?a.sessionId.compareTo(b.sessionId):order;
    });
    if (performances.isEmpty) {
      return ExerciseProgressTrend(
        current1RM: 0,
        history1RM: const [],
        completedWorkSets: completedWorkSets,
        totalVolume: totalVolume,
        maxWeight: maxWeight,
        bestSetVolume: bestSetVolume,
      );
    }

    final current1Rm = performances.last.estimated1RM;
    final latestDate = performances.last.date;
    // "Last 30 days" means a real calendar window, not the oldest workout
    // found before the date 30 days prior to the last workout. That old
    // lookup could produce a misleading comparison to an event months ago.
    final today = DateTime.now();
    final comparisonEnd = to != null && to.isBefore(today) ? to : today;
    final comparisonStart =
        comparisonEnd.subtract(const Duration(days: 30));
    ExerciseSessionPerformance? baseline;
    final latestIsRecent =
        !latestDate.isBefore(comparisonStart) &&
        !latestDate.isAfter(comparisonEnd);
    if (latestIsRecent) {
      // Earliest valid evidence in the same rolling 30-day window.
      for (final candidate in performances) {
        if (!candidate.date.isBefore(comparisonStart) &&
            candidate.date.isBefore(latestDate) &&
            candidate.estimated1RM > 0) {
          baseline = candidate;
          break;
        }
      }
    }

    double? absoluteChange30Days;
    double? percentChange30Days;
    if (baseline != null && current1Rm > 0) {
      absoluteChange30Days = current1Rm - baseline.estimated1RM;
      percentChange30Days =
          (absoluteChange30Days / baseline.estimated1RM) * 100;
    }

    final all1Rm = performances
        .where((item) => item.estimated1RM > 0)
        .map(
          (item) => ExerciseProgressPoint(
            date: item.date,
            value: item.estimated1RM,
          ),
        )
        .toList(growable: false);
    final allWeight = performances
        .where((item)=>item.hasRecordedPair)
        .map(
          (item) => ExerciseProgressPoint(
            date: item.date,
            value: item.bestWeight,
          ),
        )
        .toList(growable: false);
    final allReps = performances
        .where((item)=>item.hasRecordedPair)
        .map(
          (item) => ExerciseProgressPoint(
            date: item.date,
            value: item.bestReps.toDouble(),
          ),
        )
        .toList(growable: false);
    final allRir = performances
        .where((item) => item.averageRir != null)
        .map(
          (item) => ExerciseProgressPoint(
            date: item.date,
            value: item.averageRir!,
          ),
        )
        .toList(growable: false);

    return ExerciseProgressTrend(
      current1RM: current1Rm,
      absoluteChange30Days: absoluteChange30Days,
      percentChange30Days: percentChange30Days,
      history1RM: _downsample(all1Rm, maxChartPoints),
      historyWeight: _downsample(allWeight, maxChartPoints),
      historyReps: _downsample(allReps, maxChartPoints),
      historyRir: _downsample(allRir, maxChartPoints),
      historyVolume: _downsample(performances.where((s)=>s.recordedVolume!=null).map((s)=>ExerciseProgressPoint(date:s.date,value:s.recordedVolume!)).toList(),maxChartPoints),
      chartPointLimit: maxChartPoints,
      sessions: List.unmodifiable(performances),
      sessionCount: performances.length,
      completedWorkSets: completedWorkSets,
      totalVolume: totalVolume,
      maxWeight: maxWeight,
      bestSetVolume: bestSetVolume,
      lastSessionVolume: performances.last.volume,
      lastPerformedAt: performances.last.date,
      hasRecordedSetVolume: hasRecordedSetVolume,
    );
  }

  static List<ExerciseProgressPoint> _downsample(
    List<ExerciseProgressPoint> points,
    int maxPoints,
  ) {
    return chartSampleIndices(points.map((p)=>p.value).toList(),maxPoints)
        .map((i)=>points[i]).toList(growable:false);
  }

  /// Preserve first/last, extrema and the selected observation when possible.
  /// Keep the full session list for exact selection and historical records.
  static List<int> chartSampleIndices(List<double> values,int limit,{int? selected}) {
    if(limit<=0||values.length<=limit)return List.generate(values.length,(i)=>i);
    if(limit==1)return [selected!=null&&selected>=0&&selected<values.length?selected:values.length-1];
    final indices=<int>{0,values.length-1};
    if(selected!=null&&selected>=0&&selected<values.length&&indices.length<limit)indices.add(selected);
    var low=0,high=0;
    for(var i=1;i<values.length;i++){
      if(values[i]<values[low])low=i;
      if(values[i]>values[high])high=i;
    }
    if(indices.length<limit)indices.add(high);
    if(indices.length<limit)indices.add(low);
    for(var i=1;i<limit-1&&indices.length<limit;i++){
      indices.add((i*(values.length-1)/(limit-1)).round());
    }
    for(var i=1;indices.length<limit;i++)indices.add(i);
    return indices.toList()..sort();
  }
}
