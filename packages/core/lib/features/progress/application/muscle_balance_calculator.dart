import 'package:core/domain/models/exercise.dart';
import 'package:core/features/exercises/application/canonical_muscle_projection.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/workout_session.dart';
import 'progress_metrics_service.dart' show isRecordedWorkingSet, hasRecordedTrainingActivity, timeFilterProvider, progressObservationClockProvider, TimeFilterExtension;
import 'package:riverpod/riverpod.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';

/// Shared computed report. UI toggles never recalculate the history.
final muscleBalanceReportProvider = Provider.autoDispose<MuscleBalanceReport>((ref) {
  final now=ref.watch(progressObservationClockProvider);
  return MuscleBalanceCalculator.calculate(history:ref.watch(workoutHistoryProvider),
    exercises:ref.watch(exerciseListProvider),from:ref.watch(timeFilterProvider).startDateAt(now),now:now);
});

/// Read-only training distribution based exclusively on completed working sets.
/// Indirect exposure is a *separate estimate* based on the stored classification
/// when available, otherwise the current catalogue (legacy records only); it is never merged into direct working sets or saved to history.
class MuscleBalanceReport {
  final List<MuscleBalanceItem> groups;
  final DateTime recentWeekStart;
  final DateTime previousWeekStart;
  final int sessionsWithComparablePlan;

  const MuscleBalanceReport({
    required this.groups,
    required this.recentWeekStart,
    required this.previousWeekStart,
    required this.sessionsWithComparablePlan,
  });

  int get totalDirectSets =>
      groups.fold(0, (sum, item) => sum + item.directSets);
  bool get hasRecordedWork => totalDirectSets > 0;

  /// Counts of canonical reporting categories never include unresolved labels.
  List<MuscleBalanceItem> get classifiedGroups => groups.where((g)=>g.canonicalGroupId!=null).toList(growable:false);
  List<MuscleBalanceItem> get unclassifiedRecordedGroups => groups.where((g)=>g.canonicalGroupId==null&&(g.directSets>0||g.estimatedSecondarySets>0)).toList(growable:false);
  int get unclassifiedDirectSets => unclassifiedRecordedGroups.fold(0,(sum,g)=>sum+g.directSets);
  int get classifiedDirectSets => totalDirectSets-unclassifiedDirectSets;
}

/// Stable exercise identity with historical display name; the count denotes
/// recorded working sets contributing to this category, not a target.
class MuscleExerciseContribution {
  const MuscleExerciseContribution({required this.exerciseId,required this.name,
    required this.muscleSnapshot,required this.recordedSets});
  final String exerciseId,name,muscleSnapshot;
  final int recordedSets;
  double get estimatedSecondarySets=>recordedSets*MuscleBalanceCalculator.secondarySetFactor;
}

class MuscleBalanceItem {
  final String name;
  final String? canonicalGroupId;
  final int directSets;
  final double estimatedSecondarySets;
  final int trainingDays;
  final DateTime? lastTrainedAt;
  final Map<String, int> directExerciseSets;
  final List<MuscleExerciseContribution> directContributions,secondaryContributions;
  final int previousFullWeekSets;
  final int recentFullWeekSets;
  final int previousFullWeekDays;
  final int recentFullWeekDays;

  /// Compatibility name: counts working slots in the saved session, not
  /// the current routine nor an immutable original program snapshot.
  /// Null means there is no recorded session with work and slots for this group.
  final int? plannedSetsInPerformedSessions;
  final int completedSetsInPlannedExercises;

  const MuscleBalanceItem({
    required this.name,
    this.canonicalGroupId,
    required this.directSets,
    required this.estimatedSecondarySets,
    required this.trainingDays,
    required this.lastTrainedAt,
    required this.directExerciseSets,
    this.directContributions=const [],this.secondaryContributions=const [],
    required this.previousFullWeekSets,
    required this.recentFullWeekSets,
    required this.previousFullWeekDays,
    required this.recentFullWeekDays,
    required this.plannedSetsInPerformedSessions,
    required this.completedSetsInPlannedExercises,
  });
}

class _MuscleAccumulator {
  final String name;
  final String? canonicalGroupId;
  int directSets = 0;
  double estimatedSecondarySets = 0;
  DateTime? lastTrainedAt;
  final Set<String> trainingDates = {};
  final Set<String> lastFullWeekDates = {};
  final Set<String> previousFullWeekDates = {};
  final Map<String, int> contributions = {};
  final Map<String, MuscleExerciseContribution> directById={},secondaryById={};
  final Map<String, DateTime> directDates={},secondaryDates={};
  int recentWeekSets = 0;
  int previousWeekSets = 0;
  int? planned;
  int completedAgainstPlan = 0;
  _MuscleAccumulator(this.name, this.canonicalGroupId);

  void addContribution(WorkoutExercise exercise,String name,String primary,int count,DateTime date,{bool secondary=false}){
    final values=secondary?secondaryById:directById;
    final dates=secondary?secondaryDates:directDates;
    final id=exercise.exerciseId,old=values[id],last=dates[id];
    final useLatest=old==null||last==null||date.isAfter(last)||
      (date==last&&name.compareTo(old.name)<0);
    values[id]=MuscleExerciseContribution(exerciseId:id,
      name:useLatest?name:(old?.name??name),muscleSnapshot:useLatest?primary:(old?.muscleSnapshot??primary),
      recordedSets:(old?.recordedSets??0)+count);
    if(useLatest)dates[id]=date;
  }
}

class MuscleBalanceCalculator {
  const MuscleBalanceCalculator._();
  static const double secondarySetFactor=0.5;

  static MuscleBalanceReport calculate({
    required Iterable<WorkoutSession> history,
    required Iterable<Exercise> exercises,
    Iterable<Routine> routines = const [],
    required DateTime from,
    required DateTime now,
  }) {
    final exerciseMap = {for (final e in exercises) e.id: e};
    // The routines argument is retained for source compatibility only.
    // Current templates must never rewrite historical comparisons.
    final groups = <String, _MuscleAccumulator>{};

    _MuscleAccumulator ensure(String raw) {
      final projection = CanonicalMuscleProjector.resolve(raw);
      if (projection == null) {
        throw ArgumentError('Empty muscle label');
      }
      return groups.putIfAbsent(
        projection.key,
        () => _MuscleAccumulator(projection.label, projection.reportGroupId),
      );
    }

    // Include known muscle groups even when there is no activity. The
    // catalogue may include groups with no corresponding training history.
    for (final exercise in exercises) {
      if (exercise.muscleGroup.trim().isNotEmpty) {
        ensure(exercise.muscleGroup);
      }
      for (final secondary in exercise.secondaryMuscles) {
        if (secondary.trim().isNotEmpty) ensure(secondary);
      }
    }

    DateTime day(DateTime date) {
      final local = date.toLocal();
      return DateTime(local.year, local.month, local.day);
    }

    // Only COMPLETED Monday–Sunday calendar weeks are compared, never the
    // current partial week. They are independent of the rolling filter.
    final today = day(now);
    final recentEnd = DateTime(today.year, today.month, today.day - today.weekday + 1);
    final recentStart = DateTime(recentEnd.year, recentEnd.month, recentEnd.day - 7);
    final previousStart = DateTime(recentStart.year, recentStart.month, recentStart.day - 7);
    final fromDate = from;
    var comparableSessions = 0;

    for (final session in history) {
      // The last-completed-week comparison may predate the selected window.
      // Never include sessions dated in the future.
      final finished = session.finishedAt;
      if (finished.isAfter(now) || !hasRecordedTrainingActivity(session)) continue;
      final inPeriod = !finished.isBefore(fromDate);
      final localDay = day(finished);
      final dateKey = '${localDay.year}-${localDay.month}-${localDay.day}';
      final inRecent = !localDay.isBefore(recentStart) &&
          localDay.isBefore(recentEnd);
      final inPrevious = !localDay.isBefore(previousStart) &&
          localDay.isBefore(recentStart);
      if (!inPeriod && !inRecent && !inPrevious) continue;

      // The persisted set list is evidence of the session as saved, including
      // pending/skipped slots. It is not the original plan at session start.
      if (inPeriod && session.exercises.any((e) => e.sets.any(
          (s) => s.setType == WorkoutSetType.working))) comparableSessions++;

      for (final exercise in session.exercises) {
        final rawPrimary = exercise.muscleGroupSnapshot.trim();
        final primary = rawPrimary.isEmpty ? 'Sin clasificación' : rawPrimary;
        final slots = exercise.sets.where((set) =>
            set.setType == WorkoutSetType.working).length;
        if (slots == 0) continue;
        final validSets = exercise.sets.where(isRecordedWorkingSet).length;
        final item = ensure(primary);
        if (inPeriod) {
          item.planned = (item.planned ?? 0) + slots;
          item.completedAgainstPlan += validSets;
        }
        if (validSets == 0) continue;
        if (inPeriod) {
          item.directSets += validSets;
          item.trainingDates.add(dateKey);
          if (item.lastTrainedAt == null ||
              finished.isAfter(item.lastTrainedAt!)) {
            item.lastTrainedAt = finished;
          }
          final label = exercise.exerciseNameSnapshot.trim().isNotEmpty
              ? exercise.exerciseNameSnapshot.trim()
              : (exerciseMap[exercise.exerciseId]?.name ??
                  'Ejercicio sin nombre');
          item.contributions.update(
            label, (count) => count + validSets,
            ifAbsent: () => validSets,
          );
          item.addContribution(exercise,label,primary,validSets,finished);
          // Prefer the captured snapshot; only legacy null uses the catalogue.
          // Estimate 0.5 per completed set outside direct counts. Deduplicate.
          final secondaryKeys = <String>{};
          final primaryKey = CanonicalMuscleProjector.resolve(primary)?.key;
          for (final secondary in exercise.secondaryMusclesSnapshot ?? exerciseMap[exercise.exerciseId]
                  ?.secondaryMuscles ?? const <String>[]) {
            final projected = CanonicalMuscleProjector.resolve(secondary);
            if (projected == null || projected.key == primaryKey ||
                !secondaryKeys.add(projected.key)) continue;
            final secondaryItem=ensure(secondary);
            secondaryItem.estimatedSecondarySets += validSets * secondarySetFactor;
            secondaryItem.addContribution(exercise,label,primary,validSets,finished,secondary:true);
          }
        }
        if (inRecent) {
          item.recentWeekSets += validSets;
          item.lastFullWeekDates.add(dateKey);
        }
        if (inPrevious) {
          item.previousWeekSets += validSets;
          item.previousFullWeekDates.add(dateKey);
        }
      }
    }

    final rows = [
      for (final item in groups.values)
        MuscleBalanceItem(
          name: item.name,
          canonicalGroupId: item.canonicalGroupId,
          directSets: item.directSets,
          estimatedSecondarySets: item.estimatedSecondarySets,
          trainingDays: item.trainingDates.length,
          lastTrainedAt: item.lastTrainedAt,
          directExerciseSets: Map.unmodifiable(item.contributions),
          directContributions:List.unmodifiable(item.directById.values),
          secondaryContributions:List.unmodifiable(item.secondaryById.values),
          previousFullWeekSets: item.previousWeekSets,
          recentFullWeekSets: item.recentWeekSets,
          previousFullWeekDays: item.previousFullWeekDates.length,
          recentFullWeekDays: item.lastFullWeekDates.length,
          plannedSetsInPerformedSessions: item.planned,
          completedSetsInPlannedExercises: item.completedAgainstPlan,
        ),
    ]..sort((a, b) {
        final direct = b.directSets.compareTo(a.directSets);
        if (direct != 0) return direct;
        final indirect =
            b.estimatedSecondarySets.compareTo(a.estimatedSecondarySets);
        return indirect != 0 ? indirect : a.name.compareTo(b.name);
      });

    return MuscleBalanceReport(
      groups: List.unmodifiable(rows),
      recentWeekStart: recentStart,
      previousWeekStart: previousStart,
      sessionsWithComparablePlan: comparableSessions,
    );
  }
}
