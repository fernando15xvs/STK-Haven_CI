import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/program_adaptation.dart';
import 'package:core/features/programs/application/program_adaptation_policy.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/programs/application/program_schedule_projector.dart';

/// A projection slot is identified by the program, local week and ordinal,
/// never by routine ID alone. Exceptions and explicit workout attribution
/// will extend this projection in block B.
class ProgramWeekSlot {
  const ProgramWeekSlot({required this.id, required this.routineId,
    required this.ordinal, this.date, this.completion,
    this.status = PlanOccurrenceStatus.pending, this.isPaused = false});
  final String id;
  final String routineId;
  final int ordinal;
  final DateTime? date;
  final ProgramCompletion? completion;
  final PlanOccurrenceStatus status;
  final bool isPaused;
  bool get isCompleted => completion != null || status == PlanOccurrenceStatus.completed;
}

class ProgramNextSuggestion {
  const ProgramNextSuggestion(this.routineId, {this.date, this.occurrenceId});
  final String? occurrenceId;
  final String routineId;
  final DateTime? date;
}

/// Both projections use the same read-only scenario, including its counts.
class ProgramWeekForecast {
  ProgramWeekForecast._(Iterable<String> remaining, Iterable<String> next)
      : remainingRoutineIds = List.unmodifiable(remaining),
        nextWeekRoutineIds = List.unmodifiable(next),
        routineCounts = Map.unmodifiable(_count([...remaining, ...next]));

  final List<String> remainingRoutineIds;
  final List<String> nextWeekRoutineIds;
  final Map<String, int> routineCounts;

  static Map<String, int> _count(Iterable<String> ids) {
    final counts = <String, int>{};
    for (final id in ids) {
      counts[id] = (counts[id] ?? 0) + 1;
    }
    return counts;
  }

  static ProgramWeekForecast calculate({
    required TrainingProgram program,
    required Iterable<Routine> routines,
    required DateTime now,
    bool assumeRemainingAvailable = true,
  }) {
    return _fromPrepared(
      ProgramAdaptationPolicy.prepare(program, routines, now),
      routines, now, assumeRemainingAvailable,
    );
  }

  static ProgramWeekForecast _fromPrepared(
    TrainingProgram p, Iterable<Routine> routines, DateTime now,
    bool assumeRemainingAvailable,
  ) {
    if (p.durationWeeks > 0 && p.weekAt(now) > p.durationWeeks) {
      return ProgramWeekForecast._(const [], const []);
    }
    final nextWeek = TrainingProgram.shiftCalendarDays(p.adaptation!.week, 7);
    final remaining = assumeRemainingAvailable
        ? ProgramAdaptationPolicy.forecastRemainingThisWeek(p, routines, now)
        : const <String>[];
    final next = p.durationWeeks > 0 && p.weekAt(nextWeek) > p.durationWeeks
        ? const <String>[]
        : assumeRemainingAvailable
            ? ProgramAdaptationPolicy.forecastNextWeek(p, routines, now)
            : ProgramAdaptationPolicy.current(
                ProgramAdaptationPolicy.prepare(p, routines, nextWeek),
              ).map((o) => o.routineId).toList();
    return ProgramWeekForecast._(remaining, next);
  }
}

/// Single date-free flexible projection and calendar-aware suggestion.
/// Future slots are estimates, not obligations or stored completions.
class ProgramWeekPlan {
  const ProgramWeekPlan({required this.weekStart, required this.slots,
    required this.nextWeekRoutineIds, required this.nextSuggestion,
    required this.target, required this.completed, this.isPaused = false});
  final bool isPaused;
  final DateTime weekStart;
  final List<ProgramWeekSlot> slots;
  final List<String> nextWeekRoutineIds;
  final ProgramNextSuggestion? nextSuggestion;
  final int target;
  final int completed;
  bool get goalReached => target > 0 && completed >= target;
  bool get hasPending => slots.any((s) => s.status == PlanOccurrenceStatus.pending && !s.isCompleted);
  bool get closedBelowGoal => !goalReached && !hasPending && target > 0;

  static ProgramWeekPlan calculate({required TrainingProgram program,
      required Iterable<Routine> routines, required DateTime now}) {
    // The base projection seeds the ledger; reads never persist it.
    final p = ProgramAdaptationPolicy.prepare(program, routines, now);
    final state = p.adaptation!;
    final completions = {for (final c in p.completions) c.workoutSessionId: c};
    final current = ProgramAdaptationPolicy.current(p);
    final projected = p.scheduleMode != ProgramScheduleMode.flexible
        ? ProgramAdaptationPolicy.projectedDates(p, routines, now) : const <String, DateTime>{};
    final slots = <ProgramWeekSlot>[
      for (final (index, o) in current.indexed)
        ProgramWeekSlot(id: o.id, routineId: o.routineId, ordinal: index,
          date: p.scheduleMode == ProgramScheduleMode.flexible ? null :
            o.status == PlanOccurrenceStatus.completed && completions[o.workoutId] != null
              ? (TrainingProgram.localWeekStart(completions[o.workoutId]!.completedAt)==o.week
                  ? ProgramAdaptationPolicy.day(completions[o.workoutId]!.completedAt) : null)
              : p.scheduleMode != ProgramScheduleMode.flexible && o.status == PlanOccurrenceStatus.pending
                ? projected[o.id] : o.date,
          completion: completions[o.workoutId], status: o.status,
          isPaused: state.routinePausedAt(o.routineId, now)),
    ];
    final next = ProgramAdaptationPolicy.nextOccurrence(p, routines, now);
    final nextDate = next == null ? null : ProgramAdaptationPolicy.scheduledOpportunity(p, routines, next, now);
    final target = ProgramAdaptationPolicy.targetForWeek(p, routines, now);
    final completed = p.completionsInLocalWeek(now).where((c) => !c.completedAt.isAfter(now)).length;
    final ended = p.durationWeeks > 0 && p.weekAt(now) > p.durationWeeks;
    final future = ProgramWeekForecast._fromPrepared(p, routines, now, true).nextWeekRoutineIds;
    return ProgramWeekPlan(weekStart: state.week, slots: List.unmodifiable(slots),
      target: target, completed: completed, isPaused: state.programPausedAt(now),
      nextWeekRoutineIds: future,
      nextSuggestion: ended || next == null || completed >= target ||
          (nextDate != null && p.durationWeeks > 0 && p.weekAt(nextDate) > p.durationWeeks)
          ? null : ProgramNextSuggestion(
        next.routineId, occurrenceId: next.id,
        date: p.scheduleMode == ProgramScheduleMode.flexible && next.notBefore == null &&
            nextDate == ProgramAdaptationPolicy.day(now)
          ? null : nextDate));
  }

  /// Read-only lookahead. Exclude the occurrence featured today, not its
  /// routine ID (the same routine can appear in consecutive slots).
  static ProgramNextSuggestion? following({required TrainingProgram program,
      required Iterable<Routine> routines, required DateTime now,
      String? afterOccurrenceId}) {
    if (!program.isActive || program.isTemplate ||
        (program.durationWeeks > 0 && program.weekAt(now) > program.durationWeeks)) return null;
    final p = ProgramAdaptationPolicy.prepare(program, routines, now);
    final state = p.adaptation!;
    if (state.programPausedAt(now)) return null;
    final target = ProgramAdaptationPolicy.targetForWeek(p, routines, now);
    final completed = p.completionsInLocalWeek(now).where((c) => !c.completedAt.isAfter(now)).length;
    final reserved = ProgramAdaptationPolicy.current(p).where((o) =>
      o.status == PlanOccurrenceStatus.pending && state.bindings.containsValue(o.id)).length;
    final remaining = target - completed - reserved - (afterOccurrenceId == null ? 0 : 1);
    if (remaining > 0) {
      final next = ProgramAdaptationPolicy.nextOccurrence(p, routines, now,
          excludingOccurrenceId: afterOccurrenceId);
      if (next != null) {
        final date = ProgramAdaptationPolicy.scheduledOpportunity(p, routines, next, now);
        if (date == null || p.durationWeeks <= 0 || p.weekAt(date) <= p.durationWeeks) {
          return ProgramNextSuggestion(next.routineId, occurrenceId: next.id,
              date: p.scheduleMode == ProgramScheduleMode.flexible && next.notBefore == null ? null : date);
        }
      }
    }
    // A forecast is intentionally not a reservable occurrence.
    final nextWeek = TrainingProgram.shiftCalendarDays(state.week, 7);
    if (p.durationWeeks > 0 && p.weekAt(nextWeek) > p.durationWeeks) return null;
    final ids = ProgramAdaptationPolicy.forecastNextWeek(p, routines, now);
    if (ids.isEmpty || state.routinePausedAt(ids.first, nextWeek) ||
        !routines.any((r) => r.id == ids.first)) return null;
    return ProgramNextSuggestion(ids.first);
  }

  static ProgramWeekPlan calculateBase({required TrainingProgram program,
      required Iterable<Routine> routines, required DateTime now}) {
    final start = TrainingProgram.localWeekStart(now);
    final local = now.toLocal();
    final today = DateTime(local.year, local.month, local.day);
    final target = ProgramScheduleProjector.effectiveTargetSessionsPerWeek(program, routines);
    final completed = program.completionsInLocalWeek(now)
        .where((item) => !item.completedAt.isAfter(now)).toList();
    final fixed = program.scheduleMode == ProgramScheduleMode.fixed;
    final weekdays = ProgramScheduleProjector.effectiveTrainingWeekdays(program, routines);
    final hasDates = fixed || (program.scheduleMode == ProgramScheduleMode.continuous &&
        weekdays.isNotEmpty);
    final calendar = hasDates ? ProgramScheduleProjector.projectWeek(
        program: program, routines: routines, weekStart: start) : const <ProgramScheduledSession>[];
    final usedDays = completed.map((c) => ProgramAdaptationPolicy.day(c.completedAt)).toSet();
    final opportunities = calendar.where((item) => !item.date.isBefore(today) && !usedDays.contains(item.date)).toList();
    final slots = <ProgramWeekSlot>[];
    void add(String routine, {DateTime? date, ProgramCompletion? completion}) {
      slots.add(ProgramWeekSlot(id: '${program.id}:${start.toIso8601String()}:${slots.length}',
        routineId: routine, ordinal: slots.length, date: date, completion: completion));
    }
    final ids = program.routineIds;
    final remaining = (target - completed.length).clamp(0, 7).toInt();
    final nextWeek = <String>[];
    if (fixed) {
      final matched = <String>{};
      for (final item in calendar) {
        ProgramCompletion? match;
        for (final c in completed) {
          final date = c.completedAt.toLocal();
          if (c.routineId == item.routineId && date.weekday == item.date.weekday &&
              matched.add(c.workoutSessionId)) {
            match = c;
            break;
          }
        }
        add(item.routineId, date: item.date, completion: match);
      }
      // Preserve actual completions whose original weekday was edited.
      for (final c in completed.where((c) => !matched.contains(c.workoutSessionId))) {
        add(c.routineId, completion: c);
      }
      final nextStart = TrainingProgram.shiftCalendarDays(start, 7);
      nextWeek.addAll(ProgramScheduleProjector.projectWeek(program: program,
          routines: routines, weekStart: nextStart).map((item) => item.routineId));
    } else if (ids.isNotEmpty) {
      for (final c in completed) {
        final date = c.completedAt.toLocal();
        add(c.routineId, completion: c, date: hasDates ? DateTime(date.year,date.month,date.day) : null);
      }
      final weekly = program.weeklySequence;
      for (var i = 0; i < remaining; i++) {
        final index = completed.length + i;
        final routineId = program.repeatsWeekly
            ? (index < weekly.length ? weekly[index] : null)
            : ids[(program.normalizedNextRotationIndex + i) % ids.length];
        if (routineId == null) break;
        add(routineId, date: i < opportunities.length ? opportunities[i].date : null);
      }
      if (program.repeatsWeekly) {
        nextWeek.addAll(weekly);
      } else {
        for (var i = 0; i < target; i++) {
          nextWeek.add(ids[(program.normalizedNextRotationIndex + remaining + i) % ids.length]);
        }
      }
    }
    // Keep legacy rolling recommendation semantics until block D exposes the
    // goal-reached state. Weekly mode cannot consume extra sequence positions.
    ProgramNextSuggestion? next;
    if (!hasDates) {
      final id = program.nextRoutineIdAt(now);
      if (id != null) next = ProgramNextSuggestion(id);
    } else if (fixed || ids.isNotEmpty) {
      final projected = ProgramScheduleProjector.project(program: program, routines: routines,
          from: today, days: 21,
          initialRotationIndex: ProgramScheduleProjector.rotationIndexAt(program, now));
      if (projected.isNotEmpty) {
        final item = projected.first;
        next = ProgramNextSuggestion(item.routineId, date: item.date);
      }
    }
    return ProgramWeekPlan(weekStart: start, slots: List.unmodifiable(slots),
      nextWeekRoutineIds: List.unmodifiable(nextWeek), nextSuggestion: completed.length >= target ? null : next,
      target: target, completed: completed.length);
  }
}
