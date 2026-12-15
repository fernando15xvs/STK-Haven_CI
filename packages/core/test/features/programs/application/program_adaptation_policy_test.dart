import 'package:core/domain/models/program_adaptation.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/programs/application/program_adaptation_policy.dart';
import 'package:core/features/programs/application/program_rotation_coordinator.dart';
import 'package:core/features/programs/application/program_routine_order_policy.dart';
import 'package:core/features/programs/application/program_week_plan.dart';
import 'package:core/features/workout/application/unfinished_workout_reminder_policy.dart';
import 'package:core/features/workout/application/todays_workout_status.dart';
import 'package:test/test.dart';

void main() {
  final monday = DateTime(2026,11,23);
  final now = DateTime(2026,11,25,9);
  TrainingProgram plan({ProgramScheduleMode mode = ProgramScheduleMode.flexible,
      ProgramSequencePolicy sequence = ProgramSequencePolicy.rolling}) => TrainingProgram(
    id: 'p', name: 'STK', routineIds: ['A','B','C','D'], createdAt: monday, startedAt: monday,
    scheduleMode: mode, sequencePolicy: sequence, targetSessionsPerWeek: 5,
    weeklySequenceRoutineIds: ['A','B','C','D','A'], trainingWeekdays: {1,2,3,4,5},
    fixedWeekdayRoutineIds: {1:'A',2:'B',3:'C',4:'D',5:'A'});
  TrainingProgram prepared(TrainingProgram p) => ProgramAdaptationPolicy.prepare(p, const [], now);
  List<PlanOccurrence> slots(TrainingProgram p) => ProgramAdaptationPolicy.current(p);
  ProgramWeekPlan view(TrainingProgram p, DateTime time) =>
      ProgramWeekPlan.calculate(program: p, routines: const [], now: time);
  WorkoutSession workout(String id, String routine, {bool complete = true}) => WorkoutSession(
    id: id, routineId: routine, routineNameSnapshot: routine,
    startedAt: now, finishedAt: now.add(const Duration(hours: 1)), durationSeconds: 3600,
    exercises: [WorkoutExercise(exerciseId: 'e', exerciseNameSnapshot: 'E',
      muscleGroupSnapshot: 'Torso', sets: [WorkoutSet(weight: 10, reps: 8, completed: complete)])]);

  test('exchange rest day preserves order, weekly target and rollover',(){
    final mon=DateTime(2026,12,14,9);
    final base=plan(mode:ProgramScheduleMode.continuous).copyWith(startedAt:mon,trainingWeekdays:{1,2,4,5,6});
    final p=ProgramAdaptationPolicy.prepare(base,const [],mon);
    for(final d in [DateTime(2026,12,16),DateTime(2026,12,20)]){
      final changed=ProgramAdaptationPolicy.exchangeRestDay(p,const [],mon,mon,d);
      final restored=TrainingProgram.fromJson(changed.toJson());
      final projected=view(restored,mon);
      expect(projected.target,5);
      expect(projected.completed,0);
      expect(projected.slots.map((s)=>s.routineId),view(p,mon).slots.map((s)=>s.routineId));
      expect(projected.slots.where((s)=>s.date!=null).length,5);
      expect(projected.slots.map((s)=>s.date),contains(d));
      expect(projected.slots.map((s)=>s.date),isNot(contains(ProgramAdaptationPolicy.day(mon))));
      expect(restored.trainingWeekdays,p.trainingWeekdays);
      final rolled=ProgramAdaptationPolicy.prepare(restored,const [],DateTime(2026,12,21));
      expect(rolled.adaptation!.exceptionalAvailableDays,isEmpty);
      expect(rolled.adaptation!.unavailableDays,isEmpty);
    }
  });

  test('Friday activation with no prior activity does not allocate five positions',(){
    final friday=DateTime(2026,12,11,9), monday=DateTime(2026,12,14,9);
    final base=plan(mode:ProgramScheduleMode.continuous).copyWith(trainingWeekdays:{1,2,4,5,6});
    final p=ProgramAdaptationPolicy.startNew(base,const [],friday,const [],const [],const []);
    expect(view(p,friday).target,2);
    expect(view(p,friday).completed,0);
    expect(slots(p).map((o)=>o.routineId),['A','B']);
    final restored=TrainingProgram.fromJson(p.toJson());
    expect(view(restored,friday).target,2);
    final rolled=ProgramAdaptationPolicy.prepare(restored,const [],monday);
    expect(view(rolled,monday).target,5);
    expect(slots(rolled).map((o)=>o.routineId),['A','B','C','D','A']);
    expect(view(rolled,monday).completed,0);
  });

  test('declarations and actual prior record credit only planning, not history',(){
    final friday=DateTime(2026,12,11,9);
    final base=plan(mode:ProgramScheduleMode.continuous).copyWith(trainingWeekdays:{1,2,4,5,6});
    final prior=WorkoutSession(id:'prior',routineId:'B',routineNameSnapshot:'B',
      startedAt:DateTime(2026,12,8,9),finishedAt:DateTime(2026,12,8,10),
      durationSeconds:3600,exercises:[WorkoutExercise(exerciseId:'e',exerciseNameSnapshot:'E',
        muscleGroupSnapshot:'Torso',sets:[WorkoutSet(weight:10,reps:8,completed:true)])]);
    final credits=<ProgramStartCredit>[
      (date:DateTime(2026,12,7),routineId:'A',workoutId:null),
      (date:DateTime(2026,12,8),routineId:'B',workoutId:'prior'),
      (date:DateTime(2026,12,10),routineId:'C',workoutId:null),
    ];
    final p=ProgramAdaptationPolicy.startNew(base,const [],friday,credits,[prior],const []);
    expect(view(p,friday).target,5);
    expect(view(p,friday).completed,3);
    expect(view(p,friday).nextSuggestion!.routineId,'D');
    expect(view(p,friday).nextWeekRoutineIds,['B','C','D','A','B']);
    expect(p.completions.where((c)=>c.declared).length,2);
    expect(p.adaptation!.bindings.keys,['prior']);
    expect(TrainingProgram.fromJson(p.toJson()).completions.where((c)=>c.declared).length,2);
    expect(ProgramRotationCoordinator.reconcile(p,[prior]).completions.length,3);
    expect(()=>ProgramAdaptationPolicy.startNew(base,const [],friday,credits,[prior],[p]),throwsStateError);
    final empty=ProgramAdaptationPolicy.startNew(base,const [],friday,const [],[prior],const []);
    final configured=ProgramAdaptationPolicy.configureInitialCredits(empty,const [],friday,credits,[prior],const []);
    expect(view(configured,friday).completed,3);
    expect(ProgramAdaptationPolicy.canConfigureInitialCredits(configured,friday),isFalse);
  });

  test('Friday session saved Saturday keeps Friday credit and Saturday rotation opportunity',(){
    final monday=DateTime(2026,12,7,9), saturday=DateTime(2026,12,12,9);
    final base=plan(mode:ProgramScheduleMode.continuous).copyWith(
      startedAt:monday,trainingWeekdays:{1,2,4,5,6},nextRotationIndex:2);
    var p=ProgramAdaptationPolicy.prepare(base,const [],monday);
    final history=<WorkoutSession>[];
    for(final (id,routine,date) in [
      ('mon','C',DateTime(2026,12,7,9)),('tue','D',DateTime(2026,12,8,9)),
      ('thu','A',DateTime(2026,12,10,9)),('fri','B',DateTime(2026,12,11,18)),
    ]){
      p=ProgramAdaptationPolicy.bind(p,const [],id,routine,date);
      final finish=id=='fri'?UnfinishedWorkoutReminderPolicy.reviewedFinishAt(date,saturday,75)!:
        date.add(const Duration(hours:1));
      final session=WorkoutSession(id:id,routineId:routine,routineNameSnapshot:routine,
        startedAt:date,finishedAt:finish,durationSeconds:finish.difference(date).inSeconds,
        exercises:[WorkoutExercise(exerciseId:'e',exerciseNameSnapshot:'E',
          muscleGroupSnapshot:'Torso',sets:[WorkoutSet(weight:10,reps:8,completed:true)])]);
      history.add(session);
      p=ProgramRotationCoordinator.reconcile(p,[session]);
    }
    expect(TodaysWorkoutStatus.latestCompletedToday(history,saturday),isNull);
    final summary=view(p,saturday);
    expect(summary.completed,4);
    expect(summary.target,5);
    expect(summary.nextSuggestion!.routineId,'C');
    expect(summary.nextSuggestion!.date,DateTime(2026,12,12));
    expect(summary.nextWeekRoutineIds,['D','A','B','C','D']);
    final nextMonday=DateTime(2026,12,14,9);
    expect(p.weekAt(nextMonday),2);
    final rolled=ProgramAdaptationPolicy.prepare(p,const [],nextMonday);
    expect(view(rolled,nextMonday).target,5);
    expect(view(rolled,nextMonday).completed,0);
    expect(view(rolled,nextMonday).nextSuggestion!.routineId,'C');
  });

  test('complete cycle repair distinguishes next position from next week forecast',(){
    final saturday=DateTime(2026,12,12,9);
    final base=plan(mode:ProgramScheduleMode.continuous).copyWith(trainingWeekdays:{1,2,4,5,6});
    final p=ProgramAdaptationPolicy.startNew(base,const [],saturday,const [],const [],const []);
    final repaired=ProgramAdaptationPolicy.repairRotationOrder(p,const [],saturday,['A','B','D','C'],'D');
    expect(view(repaired,saturday).target,1);
    expect(view(repaired,saturday).nextSuggestion!.routineId,'D');
    expect(view(repaired,saturday).nextWeekRoutineIds,['C','A','B','D','C']);
    expect(repaired.completions,isEmpty);
    expect(repaired.routineIds,['A','B','D','C']);
  });

  test('Wednesday advance and retrospective link preserve Thursday rest and rotation',(){
    final mon=DateTime(2026,11,23,10),tue=DateTime(2026,11,24,10),wed=DateTime(2026,11,25,10),thu=DateTime(2026,11,26,12);
    final base=plan(mode:ProgramScheduleMode.continuous).copyWith(trainingWeekdays:{1,2,4,5,6});
    var p=ProgramAdaptationPolicy.prepare(base,const [],mon);
    WorkoutSession real(String id,String routine,DateTime start,{bool complete=true})=>WorkoutSession(
      id:id,routineId:routine,routineNameSnapshot:routine,startedAt:start,finishedAt:start.add(const Duration(hours:1)),
      durationSeconds:3600,exercises:[WorkoutExercise(exerciseId:'e',exerciseNameSnapshot:'E',muscleGroupSnapshot:'Torso',
        sets:[WorkoutSet(weight:10,reps:8,completed:complete)])]);
    for(final (id,routine,date) in [('mon','A',mon),('tue','B',tue)]){
      p=ProgramAdaptationPolicy.bind(p,const [],id,routine,date);
      p=ProgramRotationCoordinator.reconcile(p,[real(id,routine,date)]);
    }
    final third=slots(p)[2];
    final advanced=ProgramAdaptationPolicy.advance(p,const [],third.id,wed,DateTime(2026,11,26));
    expect(view(advanced,wed).nextSuggestion!.date,DateTime(2026,11,25));
    expect(advanced.adaptation!.unavailableDays,contains(DateTime(2026,11,26)));
    expect(advanced.completions.length,2);
    final reserved=ProgramAdaptationPolicy.bind(advanced,const [],'advanced','C',wed,slotId:third.id);
    expect(reserved.completions.length,2);
    final finished=ProgramRotationCoordinator.reconcile(reserved,[real('advanced','C',wed)]);
    expect(view(finished,thu).completed,3);
    expect(view(finished,thu).nextSuggestion!.routineId,'D');
    expect(view(finished,thu).nextSuggestion!.date,DateTime(2026,11,27));
    expect(()=>ProgramAdaptationPolicy.advance(p,const [],third.id,wed,DateTime(2026,11,27)),throwsStateError);
    final session=real('wed','C',wed);
    p=ProgramAdaptationPolicy.bind(p,const [],session.id,'C',wed,independent:true);
    expect(view(p,thu).completed,2);
    expect(ProgramAdaptationPolicy.canLinkRecorded(p,third,session,thu,[p]),isTrue);
    expect(ProgramAdaptationPolicy.canLinkRecorded(p,third,real('partial','C',wed,complete:false),thu,[p]),isFalse);
    final other=base.copyWith(completions:[ProgramCompletion(workoutSessionId:session.id,routineId:'C',completedAt:session.finishedAt,rotationIndex:2,programWeek:1)]);
    expect(ProgramAdaptationPolicy.canLinkRecorded(p,third,session,thu,[other]),isFalse);
    final dismissed=ProgramAdaptationPolicy.dismissRecorded(p,const [],session.id,thu);
    expect(TrainingProgram.fromJson(dismissed.toJson()).adaptation!.dismissedRecordedWorkoutIds,contains(session.id));
    expect(ProgramAdaptationPolicy.canLinkRecorded(dismissed,third,session,thu,[dismissed]),isTrue);
    final linked=ProgramAdaptationPolicy.linkRecorded(p,const [],third.id,session,thu,[p],restDay:DateTime(2026,11,26));
    expect(view(linked,thu).completed,3);
    expect(view(linked,thu).nextSuggestion!.routineId,'D');
    expect(view(linked,thu).nextSuggestion!.date,DateTime(2026,11,27));
    expect(linked.trainingWeekdays,base.trainingWeekdays);
    expect(linked.completions.last.completedAt,session.finishedAt);
    expect(ProgramAdaptationPolicy.linkRecorded(linked,const [],third.id,session,thu,[linked]).completions.length,3);
    final restored=TrainingProgram.fromJson(linked.toJson());
    expect(slots(restored)[2].retrospective,isTrue);
    final undone=ProgramAdaptationPolicy.unlinkRecorded(restored,const [],third.id,thu);
    expect(view(undone,thu).completed,2);
    expect(undone.adaptation!.bindings[session.id],'');
    expect(undone.adaptation!.dismissedRecordedWorkoutIds,contains(session.id));
    expect(undone.adaptation!.unavailableDays,contains(DateTime(2026,11,26)));
    expect(ProgramRotationCoordinator.reconcile(undone,[session]).completions.length,2);
  });

  test('rolling pending occurrence may move from next Monday to Sunday without duplicating identity',(){
    final sunday=DateTime(2026,11,29,9),nextMonday=DateTime(2026,11,30);
    final p=ProgramAdaptationPolicy.prepare(plan(mode:ProgramScheduleMode.continuous),const [],sunday);
    final slot=ProgramAdaptationPolicy.nextOccurrence(p,const [],sunday)!;
    expect(ProgramAdaptationPolicy.scheduledOpportunity(p,const [],slot,sunday),nextMonday);
    final moved=ProgramAdaptationPolicy.advance(p,const [],slot.id,sunday,nextMonday);
    expect(view(moved,sunday).nextSuggestion!.date,DateTime(2026,11,29));
    expect(view(moved,sunday).nextSuggestion!.occurrenceId,slot.id);
    expect(moved.completions,isEmpty);
    expect(moved.trainingWeekdays,p.trainingWeekdays);
    expect(moved.adaptation!.occurrences.map((o)=>o.id).toSet(),p.adaptation!.occurrences.map((o)=>o.id).toSet());
    final adjusted=ProgramAdaptationPolicy.setUnavailableDays(moved,const [],sunday,[]);
    expect(adjusted.adaptation!.unavailableDays,contains(nextMonday));
    final rolled=ProgramAdaptationPolicy.prepare(TrainingProgram.fromJson(adjusted.toJson()),const [],nextMonday);
    expect(rolled.adaptation!.unavailableDays,contains(nextMonday));
    expect(rolled.adaptation!.occurrences.where((o)=>o.id==slot.id).length,1);
  });

  test('advance rejects a paused occurrence and a stale original date',(){
    final sunday=DateTime(2026,11,29,9),monday=DateTime(2026,11,30);
    final p=ProgramAdaptationPolicy.prepare(plan(mode:ProgramScheduleMode.continuous),const [],sunday);
    final slot=ProgramAdaptationPolicy.nextOccurrence(p,const [],sunday)!;
    final paused=ProgramAdaptationPolicy.pause(p,const [],sunday,routineIds:{slot.routineId});
    expect(()=>ProgramAdaptationPolicy.advance(paused,const [],slot.id,sunday,monday),throwsStateError);
    expect(()=>ProgramAdaptationPolicy.advance(p,const [],slot.id,sunday,DateTime(2026,12,1)),throwsStateError);
  });

  test('editing remaining availability preserves prior adjustments',(){
    final p=prepared(plan(mode:ProgramScheduleMode.continuous));
    final earlier=ProgramAdaptationPolicy.setUnavailableDays(p,const [],now,[now]);
    final thursday=DateTime(2026,11,26,9);
    final later=ProgramAdaptationPolicy.setUnavailableDays(earlier,const [],thursday,[thursday]);
    expect(later.adaptation!.unavailableDays,containsAll([DateTime(2026,11,25),DateTime(2026,11,26)]));
  });

  test('omission does not create completion and repeated routines have distinct identities', () {
    final p = prepared(plan());
    expect(slots(p).map((o) => o.id).toSet().length, 5);
    final skipped = ProgramAdaptationPolicy.omit(p, const [], slots(p).first.id, now);
    expect(skipped.completions, isEmpty);
    expect(view(skipped, now).nextSuggestion!.routineId, 'B');
    final restored = ProgramAdaptationPolicy.restoreOmitted(skipped, const [], slots(p).first.id, now);
    expect(view(restored, now).nextSuggestion!.routineId, 'A');
  });

  test('postpone and exchange do not edit the routine template', () {
    final p = prepared(plan());
    final postponed = ProgramAdaptationPolicy.postpone(p, const [], slots(p)[0].id,
        now, DateTime(2026,11,26));
    expect(view(postponed, now).nextSuggestion!.routineId, 'B');
    final exchanged = ProgramAdaptationPolicy.exchange(p, const [], slots(p)[0].id, slots(p)[2].id, now);
    expect(view(exchanged, now).nextSuggestion!.routineId, 'C');
    expect(exchanged.routineIds, p.routineIds);
  });

  test('fixed missed session can be recovered without changing template', () {
    final p = prepared(plan(mode: ProgramScheduleMode.fixed));
    expect(view(p, now).nextSuggestion!.routineId, 'C');
    final missed = slots(p).firstWhere((o) => o.routineId == 'B');
    final recovered = ProgramAdaptationPolicy.recover(p, const [], missed.id, now, shiftFollowing: true);
    expect(view(recovered, now).nextSuggestion!.routineId, 'B');
    expect(recovered.fixedWeekdayRoutineIds, p.fixedWeekdayRoutineIds);
    expect(slots(recovered).firstWhere((o) => o.routineId == 'C').date, DateTime(2026,11,26));
  });

  test('pause lower routines and resume without deleting or inventing sessions', () {
    final p = prepared(plan());
    final paused = ProgramAdaptationPolicy.pause(p, const [], now, routineIds: {'A','C'});
    expect(view(paused, now).nextSuggestion!.routineId, 'B');
    expect(view(paused, now).slots.where((s) => s.isPaused).length, 3);
    final resumed = ProgramAdaptationPolicy.resume(paused, now.add(const Duration(hours: 1)),
        routineIds: {'A','C'});
    expect(view(resumed, now.add(const Duration(hours: 2))).nextSuggestion!.routineId, 'A');
    expect(resumed.routineIds, p.routineIds);
  });

  test('whole program pause freezes elapsed duration and resumes automatically at end', () {
    final p = ProgramAdaptationPolicy.pause(plan(), const [], monday,
        until: DateTime(2026,11,30));
    expect(view(p, now).isPaused, isTrue);
    expect(view(p, now).nextSuggestion, isNull);
    expect(p.weekAt(DateTime(2026,11,30)), 1);
    expect(p.weekAt(DateTime(2026,12,7)), 2);
    expect(view(p, DateTime(2026,11,30,9)).isPaused, isFalse);
    expect(view(p, DateTime(2026,11,30,9)).nextSuggestion, isNotNull);
  });

  test('bound workout advances only its occurrence; independent and partial do not count', () {
    var p = prepared(plan());
    final first = slots(p).first;
    p = ProgramAdaptationPolicy.bind(p, const [], 'free', 'A', now, independent: true);
    p = ProgramAdaptationPolicy.bind(p, const [], 'bound', 'A', now, slotId: first.id);
    final partial = ProgramRotationCoordinator.reconcile(p, [workout('free','A'), workout('bound','A',complete:false)]);
    expect(partial.completions, isEmpty);
    final completed = ProgramRotationCoordinator.reconcile(partial, [workout('free','A'),workout('bound','A')]);
    expect(completed.completions.single.workoutSessionId, 'bound');
    expect(slots(completed).first.status, PlanOccurrenceStatus.completed);
    expect(ProgramRotationCoordinator.reconcile(completed, [workout('bound','A')]).completions.length, 1);
    final restored = TrainingProgram.fromJson(completed.toJson());
    expect(restored.adaptation!.bindings['free'], '');
    expect(restored.adaptation!.occurrences.first.workoutId, 'bound');
    expect(restored.duplicate(newId:'copy',newName:'Copy',now:now).adaptation,isNull);
  });

  test('change mode during pause preserves restrictions and archives future slots', () {
    final paused = ProgramAdaptationPolicy.pause(plan(), const [], now, routineIds: {'A'});
    final edited = ProgramRoutineOrderPolicy.applyScheduleEdit(existing: paused,
      edited: paused.copyWith(sequencePolicy: ProgramSequencePolicy.weekly), now: now);
    expect(edited.adaptation!.routinePausedAt('A', now), isTrue);
    expect(slots(edited).length, 5);
    expect(slots(edited).map((o) => o.id).toSet().intersection(slots(paused).map((o) => o.id).toSet()), isEmpty);
    expect(view(edited, now).nextSuggestion!.routineId, 'B');
    expect(edited.adaptation!.occurrences.where((o) => o.archived).length, 5);
  });

  test('template preview repeats positions or rolls and normalizes removed routines', () {
    const catalog = ['A','B','C','D'];
    expect(ProgramRoutineOrderPolicy.previewWeeks(catalog, ['A','B','C','D','A'], 5, ProgramSequencePolicy.weekly),
      [['A','B','C','D','A'],['A','B','C','D','A']]);
    expect(ProgramRoutineOrderPolicy.previewWeeks(catalog, [], 5, ProgramSequencePolicy.rolling),
      [['A','B','C','D','A'],['B','C','D','A','B']]);
    expect(ProgramRoutineOrderPolicy.normalizeWeeklySlots(['A','B'], ['A','deleted','A'], 4), ['A','A','A','B']);
  });

  test('explicit previous-week recovery replaces a pending slot without fake completion', () {
    final first = prepared(plan(sequence: ProgramSequencePolicy.weekly));
    final nextMonday = DateTime(2026,11,30,9);
    final second = ProgramAdaptationPolicy.prepare(first, const [], nextMonday);
    final old = slots(first)[1];
    final replace = slots(second).first;
    final recovered = ProgramAdaptationPolicy.recoverPrevious(second, const [], old.id, replace.id, nextMonday);
    expect(recovered.completions, isEmpty);
    expect(slots(recovered).first.id, old.id);
    expect(slots(recovered).first.routineId, 'B');
    expect(slots(recovered).firstWhere((o) => o.id == replace.id).status, PlanOccurrenceStatus.omitted);
    expect(recovered.adaptation!.occurrences.map((o) => o.id).toSet().length,
        recovered.adaptation!.occurrences.length);
  });

  test('allocation cursor remains separate from next pending occurrence', () {
    var p = prepared(plan());
    expect(p.nextRoutineId, 'A');
    expect(p.adaptation!.nextUnallocatedRotationIndex, 1);
    final first = slots(p).first;
    p = ProgramAdaptationPolicy.bind(p, const [], 'real', 'A', now, slotId: first.id);
    p = ProgramRotationCoordinator.reconcile(p, [workout('real','A')]);
    expect(p.nextRoutineId, 'B');
    expect(p.adaptation!.nextUnallocatedRotationIndex, 1);
    p = TrainingProgram.fromJson(p.toJson());
    final next = ProgramAdaptationPolicy.prepare(p, const [], DateTime(2026,11,30,9));
    expect(slots(next).map((o) => o.routineId), ['B','C','D','A','B']);
    expect(next.nextRoutineId, 'B');
  });

  test('continuous forecast uses distinct remaining opportunity days', () {
    final thursday = DateTime(2026,11,26,9);
    final p = ProgramAdaptationPolicy.prepare(plan(mode: ProgramScheduleMode.continuous)
      .copyWith(trainingWeekdays: {1,2,4,5,6}), const [], thursday);
    final dates = ProgramAdaptationPolicy.projectedDates(p, const [], thursday);
    expect(dates.values.toList(), [DateTime(2026,11,26),DateTime(2026,11,27),DateTime(2026,11,28)]);
    expect(view(p,thursday).nextWeekRoutineIds, ['D','A','B','C','D']);
  });

  test('legacy cursor repairs from trusted completion without rewriting history', () {
    final p = plan().recordCompletion(workoutSessionId:'old',routineId:'A',completedAt:now)
      .copyWith(nextRotationIndex:0);
    final repaired = ProgramRotationCoordinator.reconcile(p, const []);
    expect(repaired.nextRoutineId,'B');
    expect(repaired.completions,p.completions);
  });

  test('explicit repair preserves Tuesday workout and fixes pending cycle', () {
    var p = plan().recordCompletion(workoutSessionId:'tuesday',routineId:'A',completedAt:DateTime(2026,11,24,9));
    p = prepared(p);
    final repaired = ProgramAdaptationPolicy.repairRolling(p,const [],now,'C');
    expect(slots(repaired).map((o)=>o.routineId), ['A','C','D','A','B']);
    expect(repaired.completions,p.completions);
    expect(repaired.adaptation!.occurrences.where((o)=>o.archived).length,4);
    expect(view(repaired,now).nextSuggestion!.routineId,'C');
  });

  test('temporary absence keeps slots and expires on Monday', () {
    final thursday = DateTime(2026,11,26,9);
    final p = ProgramAdaptationPolicy.prepare(plan(mode:ProgramScheduleMode.continuous)
      .copyWith(trainingWeekdays:{1,2,4,5,6}), const [], thursday);
    final absent = ProgramAdaptationPolicy.setUnavailableDays(p,const [],thursday,[thursday]);
    expect(view(absent,thursday).nextSuggestion!.date,DateTime(2026,11,27));
    expect(absent.completions,isEmpty);
    expect(slots(absent).map((o)=>o.id),slots(p).map((o)=>o.id));
    final restored = TrainingProgram.fromJson(absent.toJson());
    final rolled = ProgramAdaptationPolicy.prepare(restored,const [],DateTime(2026,11,30,9));
    expect(rolled.adaptation!.unavailableDays,isEmpty);
    expect(slots(rolled).first.id,slots(p).first.id);
  });

  test('orphan cleanup preserves live draft and releases abandoned reservation', () {
    var p = prepared(plan());
    p = ProgramAdaptationPolicy.bind(p,const [],'orphan','A',now,slotId:slots(p)[0].id);
    p = ProgramAdaptationPolicy.bind(p,const [],'live','B',now,slotId:slots(p)[1].id);
    final clean = ProgramAdaptationPolicy.releaseOrphanedBindings(p,{'live'});
    expect(clean.adaptation!.bindings.keys,['live']);
    expect(view(clean,now).nextSuggestion!.routineId,'A');
  });

  test('bound Sunday workout keeps original planning week after Monday rollover', () {
    final sunday = DateTime(2026,11,29,23,30);
    final monday = DateTime(2026,11,30,0,30);
    var p = ProgramAdaptationPolicy.prepare(plan(),const [],sunday);
    final id = slots(p).first.id;
    p = ProgramAdaptationPolicy.bind(p,const [],'night','A',sunday,slotId:id);
    p = ProgramAdaptationPolicy.prepare(p,const [],monday);
    final actual = WorkoutSession(id:'night',routineId:'A',routineNameSnapshot:'A',
      startedAt:sunday,finishedAt:monday,durationSeconds:3600,
      exercises:[WorkoutExercise(exerciseId:'e',exerciseNameSnapshot:'E',muscleGroupSnapshot:'Torso',
        sets:[WorkoutSet(weight:10,reps:8,completed:true)])]);
    p = ProgramRotationCoordinator.reconcile(p,[actual]);
    expect(p.completionsInLocalWeek(sunday).single.workoutSessionId,'night');
    expect(p.completionsInLocalWeek(monday),isEmpty);
    expect(p.completions.single.completedAt,monday);
    expect(slots(p).length,5);
    expect(p.adaptation!.occurrences.firstWhere((o)=>o.id==id).status,PlanOccurrenceStatus.completed);
  });

  test('injury scenario: Tuesday A, Friday C, Saturday B, Monday D', () {
    final tue=DateTime(2026,11,24,9), fri=DateTime(2026,11,27,9), sat=DateTime(2026,11,28,9);
    var p=plan(mode:ProgramScheduleMode.continuous).copyWith(trainingWeekdays:{1,2,4,5,6});
    p=ProgramAdaptationPolicy.prepare(p,const [],tue);
    TrainingProgram finish(TrainingProgram p,String id,String routine,DateTime time) {
      final occurrence=slots(p).firstWhere((o)=>o.status==PlanOccurrenceStatus.pending&&o.routineId==routine);
      p=ProgramAdaptationPolicy.bind(p,const [],id,routine,time,slotId:occurrence.id);
      return ProgramRotationCoordinator.reconcile(p,[WorkoutSession(id:id,routineId:routine,
        routineNameSnapshot:routine,startedAt:time,finishedAt:time.add(const Duration(hours:1)),durationSeconds:3600,
        exercises:[WorkoutExercise(exerciseId:'e',exerciseNameSnapshot:'E',muscleGroupSnapshot:'Torso',
          sets:[WorkoutSet(weight:10,reps:8,completed:true)])])]);
    }
    p=finish(p,'tue','A',tue);
    final thursday=DateTime(2026,11,26,9);
    p=ProgramAdaptationPolicy.setUnavailableDays(p,const [],thursday,[thursday]);
    p=ProgramAdaptationPolicy.exchange(p,const [],slots(p)[1].id,slots(p)[2].id,fri);
    p=finish(p,'fri','C',fri);
    p=finish(p,'sat','B',sat);
    expect(view(p,sat.add(const Duration(hours:2))).completed,3);
    expect(view(p,sat.add(const Duration(hours:2))).nextWeekRoutineIds,['D','A','B','C','D']);
    p=TrainingProgram.fromJson(p.toJson());
    p=ProgramAdaptationPolicy.prepare(p,const [],DateTime(2026,11,30,9));
    expect(slots(p).map((o)=>o.routineId),['D','A','B','C','D']);
    expect(p.completions.length,3);
  });

  test('52 weeks of rolling sessions preserve order and unique occurrence ids', () {
    var p=plan();
    var cursor=0;
    const ids=['A','B','C','D'];
    for(var w=0;w<52;w++){
      final date=TrainingProgram.shiftCalendarDays(monday,w*7);
      p=ProgramAdaptationPolicy.prepare(p,const [],date);
      expect(slots(p).map((o)=>o.routineId),List.generate(5,(i)=>ids[(cursor+i)%4]));
      for(var i=0;i<5;i++){
        final time=TrainingProgram.shiftCalendarDays(date,i).add(const Duration(hours:9));
        final row=slots(p)[i];final id='w${w}_${i}';
        p=ProgramAdaptationPolicy.bind(p,const [],id,row.routineId,time,slotId:row.id);
        p=ProgramRotationCoordinator.reconcile(p,[WorkoutSession(id:id,routineId:row.routineId,
          routineNameSnapshot:row.routineId,startedAt:time,finishedAt:time.add(const Duration(hours:1)),
          durationSeconds:3600,exercises:[WorkoutExercise(exerciseId:'e',exerciseNameSnapshot:'E',
            muscleGroupSnapshot:'Torso',sets:[WorkoutSet(weight:10,reps:8,completed:true)])])]);
      }
      p=TrainingProgram.fromJson(p.toJson());
      cursor=(cursor+5)%4;
    }
    expect(p.completions.length,260);
    expect(p.adaptation!.occurrences.map((o)=>o.id).toSet().length,p.adaptation!.occurrences.length);
  });

  test('calendar-only edit retains omitted, deferred and swapped slot identities', () {
    var p=prepared(plan());
    p=ProgramAdaptationPolicy.exchange(p,const [],slots(p)[0].id,slots(p)[2].id,now);
    p=ProgramAdaptationPolicy.omit(p,const [],slots(p)[1].id,now);
    p=ProgramAdaptationPolicy.postpone(p,const [],slots(p)[2].id,now,DateTime(2026,11,26));
    final edited=ProgramRoutineOrderPolicy.applyScheduleEdit(existing:p,
      edited:p.copyWith(scheduleMode:ProgramScheduleMode.continuous),now:now);
    expect(slots(edited).map((o)=>o.toJson()).toList(),slots(p).map((o)=>o.toJson()).toList());
    expect(edited.adaptation!.nextUnallocatedRotationIndex,p.adaptation!.nextUnallocatedRotationIndex);
  });

  test('rollover retains only bounded rolling debt and weekly starts again', () {
    final nextMonday = DateTime(2026,11,30,9);
    final rolling = prepared(plan());
    final next = ProgramAdaptationPolicy.prepare(rolling, const [], nextMonday);
    expect(slots(next).length, 5);
    expect(slots(next).first.id, slots(rolling).first.id);
    final weekly = prepared(plan(sequence: ProgramSequencePolicy.weekly));
    final nextWeekly = ProgramAdaptationPolicy.prepare(weekly, const [], nextMonday);
    expect(slots(nextWeekly).map((o) => o.routineId), ['A','B','C','D','A']);
    expect(slots(nextWeekly).first.id, isNot(slots(weekly).first.id));
  });

  test('completed day is excluded from calendar, suggestion and explicit binding', () {
    final day = DateTime(2026,11,23,18);
    final p = ProgramAdaptationPolicy.prepare(plan(mode: ProgramScheduleMode.continuous)
      .recordCompletion(workoutSessionId:'done', routineId:'A', completedAt: day),
      const [], day);
    final week = view(p, day);
    final next = week.nextSuggestion!;
    expect(next.date, DateTime(2026,11,24));
    expect(week.slots.singleWhere((s) => s.id == next.occurrenceId).date, next.date);
    expect(() => ProgramAdaptationPolicy.bind(p, const [], 'second', next.routineId,
      day, slotId: next.occurrenceId), throwsStateError);
    final independent = ProgramAdaptationPolicy.bind(p, const [], 'free', next.routineId,
      day, independent: true);
    expect(independent.adaptation!.bindings['free'], '');
    expect(independent.completions, p.completions);
  });

  test('exchanges recalculate retained positions in next-week forecast', () {
    final thursday = DateTime(2026,11,26,9);
    final p = ProgramAdaptationPolicy.prepare(plan(mode: ProgramScheduleMode.continuous)
      .copyWith(trainingWeekdays:{1,2,4,5,6}), const [], thursday);
    final rows = slots(p);
    final before = view(p, thursday).nextWeekRoutineIds;
    final exchanged = ProgramAdaptationPolicy.exchange(p, const [], rows[0].id, rows[3].id, thursday);
    final after = view(exchanged, thursday).nextWeekRoutineIds;
    expect(before.first, 'D');
    expect(after.first, 'A');
    expect(exchanged.routineIds, p.routineIds);
    expect(exchanged.completions, p.completions);
    expect(TrainingProgram.fromJson(exchanged.toJson()).adaptation!.nextUnallocatedRotationIndex,
      p.adaptation!.nextUnallocatedRotationIndex);
  });
}
