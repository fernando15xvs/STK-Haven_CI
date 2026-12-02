import 'dart:io';
import 'package:core/domain/models/habit_task.dart';
import 'package:core/domain/models/habit_study_timer.dart';
import 'package:core/domain/models/personal_reading_document.dart';
import 'package:core/features/habits/application/habit_schedule_service.dart';
import 'package:core/features/habits/application/habit_integrity_policy.dart';
import 'package:core/features/habits/application/guided_habit_plan.dart';
import 'package:core/features/habits/application/study_plan_catalog.dart';
import 'package:core/features/habits/data/study_plan_repository.dart';
import 'package:core/features/faith/application/study_passage_provider.dart';
import 'package:core/features/faith/data/bible_study_guide_catalog.dart';
import 'package:hive/hive.dart';
import 'package:test/test.dart';

void main(){
  final now=DateTime(2026,12,1,10);
  test('a skipped night step changes the timeline but never the measured activity',(){
    final timer=HabitStudyTimerState(taskId:'night',targetSeconds:600,updatedAt:now,runningSince:now);
    final next=timer.skipGuidedSeconds(120,now.add(const Duration(seconds:30)));
    final restored=HabitStudyTimerState.fromJson(next.toJson());
    expect(restored.elapsedSecondsAt(now.add(const Duration(seconds:30))),30);
    expect(restored.timelineSecondsAt(now.add(const Duration(seconds:30))),150);
    expect(restored.remainingSecondsAt(now.add(const Duration(seconds:30))),450);
    final steps=GuidedHabitPlan.steps(GuidedHabitKind.night,600,omitReflection:true);
    expect(steps.any((s)=>s.stage==GuidedHabitStage.reflect),isFalse);
    expect(steps.fold<int>(0,(sum,s)=>sum+s.seconds),600);
  });
  test('changing a time goal to quantity does not reinterpret a registered day',(){
    final t=HabitTask(id:'t',title:'Leer',createdAt:now,updatedAt:now,recurrence:HabitRecurrenceType.daily,targetMinutes:10,type:HabitTaskType.readingTimer);
    final row=HabitTaskCompletion(id:'1',taskId:'t',completedAt:now,minutesSpent:10,targetMinutesAtRecord:10);
    final changed=t.copyWith(type:HabitTaskType.custom,targetMinutes:0,targetQuantity:20,quantityUnit:'páginas').preservingScheduleOf(t,now.add(const Duration(days:1)));
    expect(changed.atDate(now).type,HabitTaskType.readingTimer);
    expect(HabitScheduleService.isCompletedOn(changed,[row],now),isTrue);
    expect(HabitScheduleService.isCompletedOn(changed,[row],now.add(const Duration(days:1))),isFalse);
    expect(HabitIntegrityPolicy.pending(t,[row],now.subtract(const Duration(minutes:1))),isTrue);
  });
  test('saved reading session can resume with the same identity',(){
    final session=ReadingSession(id:'read',startedAt:now,seconds:125,pagesAdvanced:3,open:true);
    final decoded=ReadingSession.fromJson(session.toJson());
    expect(decoded.id,'read');expect(decoded.open,isTrue);expect(decoded.seconds,125);
  });
  test('custom plans round trip stable book and chapter references',(){
    final id=StudyPlanCatalog.customId('Génesis',2,5);
    final plan=StudyPlanCatalog.byId(id)!;
    expect(plan.steps.map((s)=>s.reference),['Génesis 2','Génesis 3','Génesis 4','Génesis 5']);
    expect(StudyPlanCatalog.byId('custom:foo:4:2'),isNull);
  });
  test('study and guide references parse, including single verses and numbered books',(){
    final books=BibleStudyGuideCatalog.books.values.expand((v)=>v).toList();
    expect(books.length,66);expect(books.map((b)=>b.title).toSet().length,66);
    for(final reference in [...StudyPlanCatalog.plans.expand((p)=>p.steps.map((s)=>s.reference)),...books.map((b)=>b.reference),...BibleStudyGuideCatalog.dictionary.map((e)=>e.reference)]){
      expect(StudyPassageReference.parse(reference).chapter,greaterThan(0));
    }
    expect(StudyPassageReference.normalize('I Samuel'),StudyPassageReference.normalize('1 Samuel'));
    expect(StudyPassageReference.normalize('1a. Crónicas'),'1 cronicas');
    expect(StudyPassageReference.parse('Juan 3:16-18').last,18);
    expect(()=>StudyPassageReference.parse('Juan 3:18-16'),throwsFormatException);
  });
  test('runtime study checkpoints survive storage but are excluded from general copies',()async{
    final temp=await Directory.systemTemp.createTemp('stk_study_draft_');
    Hive.init(temp.path);
    final box=await Hive.openBox<dynamic>('study_growth_draft');
    try{
      final repository=StudyPlanRepository(box);
      await repository.saveDraft('plan',2,seconds:91,read:true,habitId:'read');
      final restored=StudyPlanRepository(box).loadDraft('plan',2);
      expect(restored.seconds,91);expect(restored.read,isTrue);
      expect(HabitIntegrityPolicy.backupWithoutPrivateNotes(box.toMap()),isEmpty);
      await repository.clearDraft('plan',2);
      expect(repository.loadDraft('plan',2).seconds,0);
    }finally{await Hive.close();await temp.delete(recursive:true);}
  });
}
