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
  test('fixed assignment cannot be silently removed', () {
    final fixed = program().copyWith(scheduleMode: ProgramScheduleMode.fixed,
      fixedWeekdayRoutineIds: const {DateTime.monday: 'a'});
    expect(() => ProgramRoutineOrderPolicy.editCatalog(existing: fixed,
      ids: ['b','c'], routines: routines, now: now), throwsStateError);
  });
}
