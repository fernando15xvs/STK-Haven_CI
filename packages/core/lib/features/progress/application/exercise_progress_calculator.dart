import 'dart:math' as math;

import 'package:core/core/utils/fitness_math.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart' show isRecordedWorkingSet;

class ExerciseProgressPoint {
  final DateTime date;
  final double value;

  const ExerciseProgressPoint({required this.date, required this.value});
}

/// Explicit completed-side evidence only; no legacy fallback.
class RecordedSidePerformance {
  const RecordedSidePerformance({required this.weight,required this.reps,
    required this.maxReps,required this.volume,required this.bestSetVolume,
    required this.series,required this.averageRir,required this.estimated1RM});
  final double weight,volume,bestSetVolume;
  final int reps,maxReps,series;
  final double? averageRir,estimated1RM;
}
class _SideAccumulator {
  double weight=0,volume=0,bestSetVolume=0,rirTotal=0;
  int reps=0,maxReps=0,series=0,rirCount=0;
  double? estimated1RM;
  void add(WorkoutSet set,WorkoutSide side) {
    final pair=ExerciseProgressCalculator.recordedSide(set,side);
    if(pair==null)return;
    final load=pair.weight,count=pair.reps;
    if(series==0||load>weight||(load==weight&&count>reps)){
      weight=load;reps=count;
    }
    series++;
    maxReps=math.max(maxReps,count);
    volume+=load*count;
    bestSetVolume=math.max(bestSetVolume,load*count);
    final rir=side==WorkoutSide.left?set.leftRir:set.rightRir;
    if(rir!=null&&rir>=0&&rir<=10){rirTotal+=rir;rirCount++;}
    final estimate=FitnessMath.estimated1RM(load,count);
    if(estimate!=null&&(estimated1RM==null||estimate>estimated1RM!))estimated1RM=estimate;
  }
  RecordedSidePerformance? get result=>series==0?null:RecordedSidePerformance(
    weight:weight,reps:reps,maxReps:maxReps,volume:volume,bestSetVolume:bestSetVolume,
    series:series,averageRir:rirCount==0?null:rirTotal/rirCount,estimated1RM:estimated1RM);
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
  final RecordedSidePerformance? leftRecorded,rightRecorded;
  final bool hasSharedWorkingSets;
  final bool wasUnilateral;
  /// Modes come from recorded working slots, not the current routine default.
  final Set<RecordedSeriesModality> modalities;
  final int partialWorkingSets;
  final String? gymKey;
  bool get hasMixedModalities => modalities.length > 1;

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
    this.leftRecorded,this.rightRecorded,this.hasSharedWorkingSets=false,this.wasUnilateral=false,
    this.modalities = const {}, this.partialWorkingSets = 0, this.gymKey,
  });

  bool get hasRecordedPair => bestReps > 0 && bestWeight.isFinite && bestWeight >= 0;
  double? get recordedWeight => hasRecordedPair ? bestWeight : null;
  int? get recordedReps => hasRecordedPair ? bestReps : null;
  double? get recordedVolume => hasCompleteVolume && volume.isFinite && volume >= 0 ? volume : null;

  bool get hasExplicitSideRecords=>leftRecorded!=null||rightRecorded!=null;
  RecordedSidePerformance? recordedForSide(WorkoutSide side)=>side==WorkoutSide.left?leftRecorded:rightRecorded;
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
  bool get hasComparableContext =>
      latest.gymKey == previous.gymKey &&
      !latest.hasMixedModalities && !previous.hasMixedModalities &&
      (latest.modalities.isEmpty && previous.modalities.isEmpty ||
        latest.modalities.length==1 && previous.modalities.length==1 &&
        latest.modalities.single == previous.modalities.single) &&
      latest.usesLimitingSide == previous.usesLimitingSide;
  bool get hasComparablePair => latest.hasRecordedPair && previous.hasRecordedPair && hasComparableContext;
  double? get comparableWeightDelta => hasComparablePair ? weightDelta : null;
  int? get comparableRepsDelta => hasComparablePair ? repsDelta : null;
  double? get comparableVolumeDelta => latest.recordedVolume != null && previous.recordedVolume != null && hasComparableContext ? volumeDelta : null;
  double? get rirDelta => !hasComparableContext || latest.averageRir == null || previous.averageRir == null
      ? null
      : latest.averageRir! - previous.averageRir!;
  double get estimated1RmDelta => latest.estimated1RM - previous.estimated1RM;
  double? get comparableEstimated1RmDelta => hasComparableContext && latest.estimated1RM > 0 && previous.estimated1RM > 0 && latest.estimated1RM.isFinite && previous.estimated1RM.isFinite ? estimated1RmDelta : null;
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
  final Map<RecordedSeriesModality, ExerciseProgressTrend> modalityTrends;
  /// Position in the complete observation sequence, before modality filtering.
  /// A gap marks an intervening session recorded only in another modality.
  final Map<String, int> observationOrder;
  Set<RecordedSeriesModality> get modalities =>
      {for (final session in sessions) ...session.modalities};
  ExerciseProgressTrend? trendFor(RecordedSeriesModality mode) =>
      modalityTrends[mode] ?? (modalities.length == 1 && modalities.contains(mode) ? this : null);
  ExerciseSessionPerformance? sessionFor(RecordedSeriesModality mode, String sessionId) {
    final scoped = trendFor(mode);
    if (scoped == null) return null;
    for (final session in scoped.sessions) {
      if (session.sessionId == sessionId) return session;
    }
    return null;
  }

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
    this.modalityTrends = const {},
    this.observationOrder = const {},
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

  bool get hasUnilateralRecords=>sessions.any((s)=>s.wasUnilateral||s.usesLimitingSide);
  ExerciseSessionPerformance? bestRecordedSideSession(WorkoutSide side) {
    ExerciseSessionPerformance? best;
    for(final session in sessions){
      final current=session.recordedForSide(side),previous=best?.recordedForSide(side);
      if(current==null)continue;
      if(previous==null||current.weight>previous.weight||
          (current.weight==previous.weight&&current.reps>previous.reps))best=session;
    }
    return best;
  }
  ({int? reps,double? setVolume,double? estimate,int sessions}) recordedSideMaxima(WorkoutSide side){
    int? reps;
    double? volume,estimate;
    var count=0;
    for(final session in sessions){
      final value=session.recordedForSide(side);
      if(value==null)continue;
      count++;
      reps=reps==null?value.maxReps:math.max(reps,value.maxReps);
      volume=volume==null?value.bestSetVolume:math.max(volume,value.bestSetVolume);
      final e=value.estimated1RM;
      if(e!=null)estimate=estimate==null?e:math.max(estimate,e);
    }
    return (reps:reps,setVolume:volume,estimate:estimate,sessions:count);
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

  /// Compare the requested session with the nearest earlier observation of
  /// the same recording context. Never cross a modality or equipment boundary.
  ExerciseSessionComparison? comparisonFor(String sessionId) {
    final index=sessions.indexWhere((item)=>item.sessionId==sessionId);
    if(index<=0)return null;
    for(var i=index-1;i>=0;i--){
      final comparison=ExerciseSessionComparison(latest:sessions[index],previous:sessions[i]);
      if(comparison.hasComparableContext)return comparison;
    }
    return null;
  }

  /// A visual connection is valid only over an uninterrupted range of
  /// observations in the same recorded context. Missing observations and
  /// context changes stay visible even when chart sampling omits a session.
  bool canConnectObservations(String fromId, String toId,
      {required bool Function(ExerciseSessionPerformance) hasObservation}) {
    final from = sessions.indexWhere((s) => s.sessionId == fromId);
    final to = sessions.indexWhere((s) => s.sessionId == toId);
    if (from < 0 || to <= from || !hasObservation(sessions[from])) return false;
    for (var i = from + 1; i <= to; i++) {
      final currentOrder = observationOrder[sessions[i].sessionId];
      final priorOrder = observationOrder[sessions[i - 1].sessionId];
      if ((currentOrder != null && priorOrder != null &&
          currentOrder != priorOrder + 1) || !hasObservation(sessions[i]) ||
          !ExerciseSessionComparison(latest: sessions[i], previous: sessions[i - 1]).hasComparableContext) return false;
    }
    return true;
  }

  /// Informational signal only. It means the last three e1RM observations are
  /// within a narrow two-percent band; it is not a diagnosis nor an automatic
  /// reason to deload.
  bool get hasPlateauSignal {
    if (modalities.length > 1 || sessions.map((s)=>s.gymKey).toSet().length>1) return false;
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
  static ({double weight,int reps})? recordedSide(WorkoutSet set,WorkoutSide side) =>
      set.recordedPairForSide(side);

  /// Use the actual pair, not independent extrema or stale side fields.
  static ({double weight,int reps})? representativePair(WorkoutSet set,
      {RecordedSeriesModality? modality}) {
    final bySide = modality == RecordedSeriesModality.unilateralBySide ||
        (modality == null && set.hasRecordedSideEvidence);
    if (!bySide) return set.recordedSharedPair;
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
    RecordedSeriesModality? modality,
    String? gymKey,
  }) {
    final performances = <ExerciseSessionPerformance>[];
    final observationDates = <String, DateTime>{};
    var completedWorkSets = 0;
    var totalVolume = 0.0;
    var maxWeight = 0.0;
    var bestSetVolume = 0.0;
    var hasRecordedSetVolume = false;

    for (final session in history) {
      if (from != null && session.finishedAt.isBefore(from)) continue;
      if (to != null && !session.finishedAt.isBefore(to)) continue;
      final sessionGymKey = GymProfiles.gymKey(session.gymNameSnapshot ?? '');

      var max1RmInSession = 0.0;
      var bestWeightInSession = 0.0;
      var repsAtBestWeight = 0;
      var maxRepsInSession = 0;
      var sessionVolume = 0.0;
      var sessionCompletedSets = 0;
      var rirTotal = 0.0;
      var rirCount = 0;
      var hasCompleteVolume = true;
      var usesLimitingSide = false;
      var hasSharedWorkingSets=false;
      var wasUnilateral=false;
      var partialWorkingSets=0;
      final modes=<RecordedSeriesModality>{};
      final leftRecords=_SideAccumulator(),rightRecords=_SideAccumulator();

      for (final exercise in session.exercises.where(
        (item) => item.exerciseId == exerciseId,
      )) {
        for (final set in exercise.sets) {
          final mode=exercise.modalityFor(set);
          final complete=isRecordedWorkingSet(set);
          final partial=set.setType==WorkoutSetType.working && !set.completed &&
              mode==RecordedSeriesModality.unilateralBySide &&
              (recordedSide(set,WorkoutSide.left)!=null ||
               recordedSide(set,WorkoutSide.right)!=null ||
               (set.leftCompleted && set.leftResistanceLabel!=null) ||
               (set.rightCompleted && set.rightResistanceLabel!=null));
          if (!complete && !partial) continue;
          // Retain the chronology of every eligible observation before
          // projecting gym and modality; otherwise a return to the same
          // context draws a misleading continuous line across the gap.
          observationDates[session.id] = session.finishedAt;
          if (gymKey != null && sessionGymKey != gymKey) continue;
          if (modality != null && mode != modality) continue;
          modes.add(mode);
          wasUnilateral=wasUnilateral||mode!=RecordedSeriesModality.bilateral;
          if (partial) {
            partialWorkingSets++;
            // Partial observations are visible in the explicit side projection,
            // but do not alter legacy aggregate completed-set metrics.
            if (modality==RecordedSeriesModality.unilateralBySide && !EquipmentIdentity.isNonMass(exerciseId) && !set.hasNonMassRecordFor(mode)) {
              leftRecords.add(set,WorkoutSide.left);
              rightRecords.add(set,WorkoutSide.right);
              usesLimitingSide=true;
            }
            continue;
          }
          sessionCompletedSets++;
          completedWorkSets++;
          hasSharedWorkingSets=hasSharedWorkingSets||mode!=RecordedSeriesModality.unilateralBySide;
          if(EquipmentIdentity.isNonMass(exerciseId)||set.hasNonMassRecordFor(mode)){
            hasCompleteVolume=false;
            continue;
          }
          if(mode==RecordedSeriesModality.unilateralBySide){
            leftRecords.add(set,WorkoutSide.left);
            rightRecords.add(set,WorkoutSide.right);
          }
          final pair = representativePair(set, modality:mode);
          // Preserve the legacy per-side average convention, but do not
          // fill missing explicit side evidence with shared legacy fields.
          final rawVolume = set.recordedMassVolumeFor(mode);
          final validVolume = rawVolume != null;
          final setVolume = rawVolume ?? 0.0;
          hasCompleteVolume = hasCompleteVolume && validVolume;
          hasRecordedSetVolume = hasRecordedSetVolume || validVolume;
          sessionVolume += setVolume;
          totalVolume += setVolume;
          usesLimitingSide = usesLimitingSide || mode==RecordedSeriesModality.unilateralBySide;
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

          final rir = mode == RecordedSeriesModality.unilateralBySide
            ? (set.leftCompleted && set.rightCompleted && set.leftRir!=null && set.rightRir!=null
              ? math.min(set.leftRir!,set.rightRir!) : null)
            : set.rir;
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


        }
      }

      if (sessionCompletedSets == 0 && partialWorkingSets == 0) continue;
      final left=leftRecords.result,right=rightRecords.result;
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
          leftEstimated1RM:left?.estimated1RM,
          rightEstimated1RM:right?.estimated1RM,
          leftVolume:left?.volume,
          rightVolume:right?.volume,
          hasCompleteVolume: hasCompleteVolume && sessionCompletedSets > 0 && partialWorkingSets == 0,
          usesLimitingSide: usesLimitingSide,
          leftRecorded:left,rightRecorded:right,
          hasSharedWorkingSets:hasSharedWorkingSets,wasUnilateral:wasUnilateral,
          modalities:Set<RecordedSeriesModality>.unmodifiable(modes),
          partialWorkingSets:partialWorkingSets,
          gymKey:sessionGymKey,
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
            ExerciseSessionComparison(latest:performances.last,previous:candidate).hasComparableContext &&
            candidate.estimated1RM > 0) {
          baseline = candidate;
          break;
        }
      }
    }

    double? absoluteChange30Days;
    double? percentChange30Days;
    final observedModes={for(final session in performances)...session.modalities};
    if (baseline != null && current1Rm > 0 && observedModes.length <= 1) {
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

    final observationIds = observationDates.keys.toList()..sort((a,b) {
      final order = observationDates[a]!.compareTo(observationDates[b]!);
      return order == 0 ? a.compareTo(b) : order;
    });
    return ExerciseProgressTrend(
      current1RM: current1Rm,
      observationOrder: Map.unmodifiable({
        for (final (index, id) in observationIds.indexed) id: index,
      }),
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
      modalityTrends: modality==null && (observedModes.length>1 || performances.any((s)=>s.partialWorkingSets>0)) ? Map<RecordedSeriesModality,ExerciseProgressTrend>.unmodifiable({
        for(final mode in observedModes)
          mode:calculateTrend(history,exerciseId,from:from,to:to,
            maxChartPoints:maxChartPoints,modality:mode,gymKey:gymKey),
      }) : const {},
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
