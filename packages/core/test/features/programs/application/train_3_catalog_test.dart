import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/programs/application/program_adaptation_policy.dart';
import 'package:core/features/programs/application/program_routine_order_policy.dart';
import 'package:core/features/programs/application/program_week_plan.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026, 11, 23, 10);
  final routines = ['a', 'b', 'c', 'd'].map((id) => Routine(
    id: id, name: id, scheduledDays: const [], exercises: const [], createdAt: now)).toList();
  TrainingProgram program() => TrainingProgram(id: 'p', name: 'Plan',
    routineIds: const ['a', 'b', 'c'], createdAt: now, startedAt: now,
    scheduleMode: ProgramScheduleMode.flexible, targetSessionsPerWeek: 3);
  test('adding preserves allocated occurrences, progress and weekly goal', () {
    final prepared = ProgramAdaptationPolicy.prepare(program(), routines, now);
    final before = prepared.adaptation!.toJson();
    final updated = ProgramRoutineOrderPolicy.appendToCatalog(
      existing: prepared, additions: ['d'], routines: routines, now: now);
    expect(updated.routineIds, ['a', 'b', 'c', 'd']);
    expect(updated.adaptation!.toJson(), before);
    expect(updated.targetSessionsPerWeek, 3);
    expect(updated.startedAt, prepared.startedAt);
    expect(updated.completions, prepared.completions);
    expect(() => ProgramRoutineOrderPolicy.appendToCatalog(
      existing: updated, additions: ['a'], routines: routines, now: now), throwsArgumentError);
  });
  test('following skips occurrence, not routine, without changing plan', () {
    final p = ProgramAdaptationPolicy.prepare(program(), routines, now);
    final initial = ProgramWeekPlan.calculate(program: p, routines: routines, now: now).nextSuggestion!;
    final json = p.adaptation!.toJson();
    final following = ProgramWeekPlan.following(program: p, routines: routines,
      now: now, afterOccurrenceId: initial.occurrenceId);
    expect(initial.routineId, 'a');
    expect(following?.routineId, 'b');
    expect(following?.occurrenceId, isNot(initial.occurrenceId));
    expect(p.adaptation!.toJson(), json);
  });
  test('catalog reorder retains allocated occurrence identities', () {
    final p = ProgramAdaptationPolicy.prepare(program(), routines, now);
    final reordered = ProgramRoutineOrderPolicy.editCatalog(existing: p,
      ids: ['c', 'b', 'a'], routines: routines, now: now);
    expect(reordered.routineIds, ['c', 'b', 'a']);
    expect(reordered.adaptation!.occurrences.map((o) => o.id),
      p.adaptation!.occurrences.map((o) => o.id));
    expect(reordered.completions, p.completions);
  });
  test('weekly assignment changes next week only and survives JSON backup', () {
    final weekly = program().copyWith(sequencePolicy: ProgramSequencePolicy.weekly,
      weeklySequenceRoutineIds: ['a','b','c']);
    final prepared = ProgramAdaptationPolicy.prepare(weekly, routines, now);
    final updated = ProgramRoutineOrderPolicy.appendToCatalog(existing: prepared,
      additions: ['d'], routines: routines, now: now, assignments: {1: 'd'});
    expect(updated.weeklySequence, ['a','d','c']);
    expect(updated.adaptation!.toJson(), prepared.adaptation!.toJson());
    final restored = TrainingProgram.fromJson(updated.toJson());
    expect(restored.weeklySequence, ['a','d','c']);
    expect(restored.adaptation!.toJson(), updated.adaptation!.toJson());
    final next = ProgramAdaptationPolicy.prepare(restored, routines, now.add(const Duration(days: 7)));
    expect(ProgramAdaptationPolicy.current(next).map((o) => o.routineId), ['a','d','c']);
  });
  test('fixed replacement keeps target and current dates, changes next week', () {
    final fixed = program().copyWith(scheduleMode: ProgramScheduleMode.fixed,
      fixedWeekdayRoutineIds: {1:'a', 3:'b', 5:'c'});
    final p = ProgramAdaptationPolicy.prepare(fixed, routines, now);
    final updated = ProgramRoutineOrderPolicy.appendToCatalog(existing: p,
      additions: ['d'], routines: routines, now: now, assignments: {3:'d'});
    expect(updated.fixedWeekdayRoutineIds, {1:'a', 3:'d', 5:'c'});
    expect(updated.targetSessionsPerWeek, 3);
    expect(updated.adaptation!.toJson(), p.adaptation!.toJson());
    final next = ProgramAdaptationPolicy.prepare(updated, routines, now.add(const Duration(days: 7)));
    expect(ProgramAdaptationPolicy.current(next).map((o) => o.routineId), ['a','d','c']);
    expect(() => ProgramRoutineOrderPolicy.appendToCatalog(existing: fixed,
      additions: ['d'], routines: routines, now: now, assignments: {2:'d'}), throwsArgumentError);
  });
  test('explicit insertion preserves allocated occurrences and next identity', () {
    final p = ProgramAdaptationPolicy.prepare(program(), routines, now);
    final updated = ProgramRoutineOrderPolicy.appendToCatalog(existing: p,
      additions: ['d'], routines: routines, now: now, insertionIndex: 1);
    expect(updated.routineIds, ['a','d','b','c']);
    expect(ProgramAdaptationPolicy.current(updated).map((o) => o.id),
      ProgramAdaptationPolicy.current(p).map((o) => o.id));
    expect(updated.nextRoutineId, p.nextRoutineId);
  });
  test('finished program has no suggested session or lookahead', () {
    final p = program().copyWith(durationWeeks: 1);
    final later = now.add(const Duration(days: 15));
    expect(ProgramWeekPlan.calculate(program: p, routines: routines, now: later).nextSuggestion, isNull);
    expect(ProgramWeekPlan.following(program: p, routines: routines, now: later), isNull);
  });
  test('fixed assignment cannot be silently removed', () {
    final fixed = program().copyWith(scheduleMode: ProgramScheduleMode.fixed,
      fixedWeekdayRoutineIds: const {DateTime.monday: 'a'});
    expect(() => ProgramRoutineOrderPolicy.editCatalog(existing: fixed,
      ids: ['b','c'], routines: routines, now: now), throwsStateError);
  });
}
