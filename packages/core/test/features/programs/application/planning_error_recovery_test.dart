import 'package:core/domain/models/program_adaptation.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/programs/application/program_adaptation_policy.dart';
import 'package:core/features/programs/application/program_routine_order_policy.dart';
import 'package:core/features/programs/application/program_week_plan.dart';
import 'package:test/test.dart';

void main() {
  final monday=DateTime(2026,12,21,9);
  final wed=DateTime(2026,12,23,9);
  final thu=DateTime(2026,12,24,9);
  final fri=DateTime(2026,12,25);
  final sunday=DateTime(2026,12,27);
  final nextMonday=DateTime(2026,12,28,9);

  TrainingProgram plan({ProgramScheduleMode mode=ProgramScheduleMode.continuous}) =>
    TrainingProgram(id:'p',name:'Haven',routineIds:['A','B','C','D'],
      createdAt:monday,startedAt:monday,scheduleMode:mode,
      targetSessionsPerWeek:5,trainingWeekdays:{1,2,4,5,6},
      fixedWeekdayRoutineIds:{1:'A',2:'B',4:'C',5:'D',6:'A'});
  TrainingProgram prepare(TrainingProgram p,DateTime now) =>
    ProgramAdaptationPolicy.prepare(p,const [],now);
  List<PlanOccurrence> rows(TrainingProgram p)=>ProgramAdaptationPolicy.current(p);
  ProgramWeekPlan view(TrainingProgram p,DateTime now)=>
    ProgramWeekPlan.calculate(program:p,routines:const [],now:now);

  test('weekly scenarios share one distribution without changing the plan', () {
    final p = prepare(plan(), thu);
    final before = p.toJson();
    final forecast = ProgramWeekForecast.calculate(
      program: p, routines: const [], now: thu,
    );
    final noMore = ProgramWeekForecast.calculate(
      program: p, routines: const [], now: thu,
      assumeRemainingAvailable: false,
    );
    expect(forecast.remainingRoutineIds, isNotEmpty);
    expect(forecast.nextWeekRoutineIds, view(p, thu).nextWeekRoutineIds);
    expect(noMore.remainingRoutineIds, isEmpty);
    expect(noMore.nextWeekRoutineIds,
      rows(prepare(p, nextMonday)).map((o) => o.routineId));
    for (final scenario in [forecast, noMore]) {
      final ids = [...scenario.remainingRoutineIds, ...scenario.nextWeekRoutineIds];
      expect(scenario.routineCounts.values.fold<int>(0, (a, b) => a + b), ids.length);
      for (final id in ids.toSet()) {
        expect(scenario.routineCounts[id], ids.where((item) => item == id).length);
      }
    }
    expect(p.toJson(), before);
    expect(forecast.routineCounts.values.fold<int>(0, (a, b) => a + b),
      greaterThan(noMore.routineCounts.values.fold<int>(0, (a, b) => a + b)));
  });

  test('forecast respects the last program week and expired cycles', () {
    final p = prepare(plan().copyWith(durationWeeks: 1, startedAt: DateTime(2026, 12, 21)), thu);
    final last = ProgramWeekForecast.calculate(
      program: p, routines: const [], now: thu,
    );
    expect(last.remainingRoutineIds, isNotEmpty);
    expect(last.nextWeekRoutineIds, isEmpty);
    for (final assume in [true, false]) {
      final ended = ProgramWeekForecast.calculate(
        program: p, routines: const [], now: nextMonday,
        assumeRemainingAvailable: assume,
      );
      expect(ended.remainingRoutineIds, isEmpty);
      expect(ended.nextWeekRoutineIds, isEmpty);
      expect(ended.routineCounts, isEmpty);
    }
  });

  test('saving untouched habitual rest never blocks explicit dates',(){
    final p=prepare(plan(),wed);
    final untouched=ProgramAdaptationPolicy.editAvailability(p,const [],wed,
      {ProgramAdaptationPolicy.day(wed):null,sunday:null});
    expect(untouched.toJson(),p.toJson());
    final blocked=ProgramAdaptationPolicy.editAvailability(p,const [],wed,{sunday:false});
    expect(blocked.adaptation!.unavailableDays,[sunday]);
    expect(ProgramAdaptationPolicy.availabilityOverride(blocked,sunday),isFalse);
    final reset=ProgramAdaptationPolicy.editAvailability(blocked,const [],wed,{sunday:null});
    expect(reset.adaptation!.unavailableDays,isEmpty);
    expect(ProgramAdaptationPolicy.isAvailableOn(reset,const [],sunday),isFalse);
    final available=ProgramAdaptationPolicy.editAvailability(reset,const [],wed,{sunday:true});
    expect(available.adaptation!.exceptionalAvailableDays,[sunday]);
    expect(ProgramAdaptationPolicy.isAvailableOn(available,const [],sunday),isTrue);
  });

  test('legacy postponed lower stays intact; cancel and choose position explicitly',(){
    final p=prepare(plan(),wed);
    final id=rows(p)[1].id;
    final postponed=ProgramAdaptationPolicy.postpone(p,const [],id,wed,thu);
    final blocked=ProgramAdaptationPolicy.editAvailability(postponed,const [],wed,{thu:false});
    final roundTrip=TrainingProgram.fromJson(blocked.toJson());
    expect(roundTrip.adaptation!.unavailableDays,contains(ProgramAdaptationPolicy.day(thu)));
    expect(()=>ProgramAdaptationPolicy.recover(roundTrip,const [],id,thu),throwsStateError);
    final cancelled=ProgramAdaptationPolicy.cancelPostponement(roundTrip,const [],id,thu,prioritize:true);
    expect(rows(cancelled).first.id,id);
    expect(rows(cancelled).first.notBefore,isNull);
    expect(cancelled.adaptation!.unavailableDays,roundTrip.adaptation!.unavailableDays);
    expect(cancelled.completions,roundTrip.completions);
    final reset=ProgramAdaptationPolicy.editAvailability(cancelled,const [],thu,{thu:null});
    expect(view(reset,thu).nextSuggestion!.occurrenceId,id);
    expect(rows(reset).map((o)=>o.id).toSet(),rows(p).map((o)=>o.id).toSet());
  });

  test('continuous requested date takes precedence over unassigned rows',(){
    final p=prepare(plan(),wed);
    final id=rows(p).last.id;
    final postponed=ProgramAdaptationPolicy.postpone(p,const [],id,wed,thu);
    expect(view(postponed,thu).nextSuggestion!.occurrenceId,id);
    expect(view(postponed,thu).slots.singleWhere((s)=>s.id==id).date,ProgramAdaptationPolicy.day(thu));
  });

  test('fixed date conflicts reject changes without touching prior plan',(){
    final p=prepare(plan(mode:ProgramScheduleMode.fixed),wed);
    final first=rows(p).first.id;
    expect(()=>ProgramAdaptationPolicy.postpone(p,const [],first,wed,fri),throwsStateError);
    final blocked=ProgramAdaptationPolicy.editAvailability(p,const [],wed,{sunday:false});
    expect(()=>ProgramAdaptationPolicy.postpone(blocked,const [],first,wed,sunday),throwsStateError);
    final moved=ProgramAdaptationPolicy.postpone(p,const [],first,wed,sunday);
    expect(view(moved,wed).slots.singleWhere((s)=>s.id==first).date,sunday);
    expect(moved.completions,isEmpty);
  });

  test('fixed recovery never schedules blocked or out-of-week days',(){
    final p=prepare(plan(mode:ProgramScheduleMode.fixed),thu);
    final blocked=ProgramAdaptationPolicy.editAvailability(p,const [],thu,{fri:false});
    final id=rows(blocked).first.id;
    final recovered=ProgramAdaptationPolicy.recover(blocked,const [],id,thu,shiftFollowing:true);
    final dates=view(recovered,thu).slots.map((s)=>s.date).whereType<DateTime>().toList();
    expect(dates.toSet().length,dates.length);
    expect(dates, isNot(contains(fri)));
    expect(dates.every((d)=>d.isBefore(nextMonday)),isTrue);
    expect(rows(recovered).where((o)=>o.status==PlanOccurrenceStatus.pending&&o.date==null),isNotEmpty);
    expect(recovered.completions,isEmpty);
  });

  test('journal survives backup, reverses one compatible exchange, never history',(){
    final p=prepare(plan(),wed);
    final original=rows(p).map((o)=>o.toJson()).toList();
    final after=ProgramAdaptationPolicy.exchange(p,const [],rows(p)[0].id,rows(p)[2].id,wed);
    final recorded=ProgramAdaptationPolicy.recordChange(p,after,wed,'Intercambiar sesiones');
    final reloaded=TrainingProgram.fromJson(recorded.toJson());
    final change=reloaded.adaptation!.changes.single;
    expect(ProgramAdaptationPolicy.canUndoChange(reloaded,thu,change),isTrue);
    final undone=ProgramAdaptationPolicy.undoChange(reloaded,const [],thu,change.at,change.label);
    expect(rows(undone).map((o)=>o.toJson()).toList(),original);
    expect(undone.adaptation!.changes.single.reverted,isTrue);
    expect(undone.completions,isEmpty);
    expect(()=>ProgramAdaptationPolicy.undoChange(undone,const [],thu,change.at,change.label),throwsStateError);
    final rolled=prepare(reloaded,nextMonday);
    expect(ProgramAdaptationPolicy.canUndoChange(rolled,nextMonday,rolled.adaptation!.changes.single),isFalse);
    final edited=ProgramAdaptationPolicy.editAvailability(reloaded,const [],thu,{thu:false});
    expect(ProgramAdaptationPolicy.canUndoChange(edited,thu,edited.adaptation!.changes.single),isFalse);
  });

  test('malformed optional journal does not prevent recovery of a saved plan',(){
    final p=prepare(plan(),wed);
    final json=p.toJson();
    final state=Map<String,dynamic>.from(json['adaptation'] as Map);
    state['changes']=[{'label':'incomplete','at':'invalid'}];
    json['adaptation']=state;
    final loaded=TrainingProgram.fromJson(json);
    expect(loaded.adaptation!.changes,isEmpty);
    expect(rows(loaded).map((o)=>o.id),rows(p).map((o)=>o.id));
  });

  test('journal refuses undo while a workout reservation exists',(){
    final p=prepare(plan(),thu);
    final changed=ProgramAdaptationPolicy.exchange(p,const [],rows(p)[0].id,rows(p)[1].id,thu);
    final journal=ProgramAdaptationPolicy.recordChange(p,changed,thu,'Intercambiar sesiones');
    final next=ProgramAdaptationPolicy.nextOccurrence(journal,const [],thu)!;
    final bound=ProgramAdaptationPolicy.bind(journal,const [],'draft',next.routineId,thu,slotId:next.id);
    final entry=bound.adaptation!.changes.single;
    expect(ProgramAdaptationPolicy.canUndoChange(bound,thu,entry),isFalse);
    expect(()=>ProgramAdaptationPolicy.undoChange(bound,const [],thu,entry.at,entry.label),throwsStateError);
  });

  test('structural edits preserve compatible omissions and reject incompatible changes',(){
    final p=prepare(plan(),wed);
    final id=rows(p).first.id;
    final omitted=ProgramAdaptationPolicy.omit(p,const [],id,wed);
    final changed=ProgramRoutineOrderPolicy.applyScheduleEdit(existing:omitted,
      edited:omitted.copyWith(sequencePolicy:ProgramSequencePolicy.weekly,
        weeklySequenceRoutineIds:['A','B','C','D','A']),now:wed);
    expect(rows(changed).singleWhere((o)=>o.id==id).status,PlanOccurrenceStatus.omitted);
    expect(changed.completions,isEmpty);
    expect(()=>ProgramRoutineOrderPolicy.applyScheduleEdit(existing:omitted,
      edited:omitted.copyWith(targetSessionsPerWeek:3,trainingWeekdays:{1,2,4}),now:wed),throwsStateError);
    final rolled=prepare(omitted,nextMonday);
    expect(rows(rolled).where((o)=>o.id==id),isEmpty);
  });

  test('unlink can undo a generated rest without deleting existing history',(){
    final p=prepare(plan(),thu);
    final row=rows(p).first;
    final workout=WorkoutSession(id:'recorded',routineId:row.routineId,routineNameSnapshot:'A',
      startedAt:wed,finishedAt:wed.add(const Duration(hours:1)),durationSeconds:3600,
      exercises:[WorkoutExercise(exerciseId:'e',exerciseNameSnapshot:'E',muscleGroupSnapshot:'Torso',
        sets:[WorkoutSet(weight:10,reps:5,completed:true)])]);
    final linked=ProgramAdaptationPolicy.linkRecorded(p,const [],row.id,workout,thu,[p],restDay:thu);
    final restored=TrainingProgram.fromJson(linked.toJson());
    expect(rows(restored).first.retrospectiveRestDay,ProgramAdaptationPolicy.day(thu));
    final undone=ProgramAdaptationPolicy.unlinkRecorded(restored,const [],row.id,thu,restoreGeneratedRest:true);
    expect(undone.adaptation!.unavailableDays,isEmpty);
    expect(undone.completions,isEmpty);
    expect(undone.adaptation!.bindings[workout.id],'');
    final reset=ProgramAdaptationPolicy.editAvailability(restored,const [],thu,{thu:null});
    final manual=ProgramAdaptationPolicy.editAvailability(reset,const [],thu,{thu:false});
    final preserved=ProgramAdaptationPolicy.unlinkRecorded(manual,const [],row.id,thu,restoreGeneratedRest:true);
    expect(preserved.adaptation!.unavailableDays,contains(ProgramAdaptationPolicy.day(thu)));
  });
}
