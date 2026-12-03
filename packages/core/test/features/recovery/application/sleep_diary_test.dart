import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:test/test.dart';
void main(){
  test('manual nights distinguish missing and zero, replace by wake date and preserve history',(){
    final today=DateTime(2026,11,25);
    final yesterday=DateTime(2026,11,24);
    final empty=SleepDiary.empty();
    expect(empty.minutesFor(today),isNull);
    expect(empty.goalMinutes,isNull);
    final saved=empty.withEntry(today,0).withEntry(yesterday,420).withGoal(480);
    expect(saved.minutesFor(today),0);
    final edited=saved.withEntry(today,450);
    expect(edited.entries.length,2);
    expect(edited.recent().first.value,450);
    expect(SleepDiary.fromJson(edited.toJson()).toJson(),edited.toJson());
    expect(edited.withoutEntry(today).minutesFor(yesterday),420);
    expect(edited.withGoal(null).goalMinutes,isNull);
    expect(()=>edited.withEntry(today,1441),throwsArgumentError);
    expect(()=>edited.withGoal(0),throwsArgumentError);
  });
  test('setup migration respects history, dismissal and removed goals',(){
    final day=DateTime(2026,12,3);
    final fresh=SleepDiary.empty();
    expect(fresh.shouldSuggestSetup,isTrue);
    expect(SleepDiary.fromJson(fresh.withEntry(day,0).toJson()).shouldSuggestSetup,isTrue);
    expect(SleepDiary.fromJson(fresh.resolveSetup().toJson()).shouldSuggestSetup,isFalse);
    expect(SleepDiary.fromJson(fresh.withGoal(480).withGoal(null).toJson()).shouldSuggestSetup,isFalse);
    expect(SleepDiary.fromJson({'entries':{'2026-12-02':0}}).shouldSuggestSetup,isFalse);
    expect(SleepDiary.fromJson({'qualities':{'2026-12-02':4}}).shouldSuggestSetup,isFalse);
    final configured=fresh.withGoal(480);
    expect(identical(configured,configured.withGoal(480)),isTrue);
    final saved=fresh.withEntry(day,420);
    expect(identical(saved,saved.withEntry(day,420)),isTrue);
    expect(identical(saved,saved.withoutEntry(DateTime(2026,12,2))),isTrue);
  });
  test('draft distinguishes missing and zero, validates bounds and safe steps',(){
    expect(SleepDurationDraft.parse('',''),isNull);
    expect(SleepDurationDraft.parse('0',''),0);
    expect(SleepDurationDraft.parse('0','',goal:true),isNull);
    expect(SleepDurationDraft.parse('24','0'),1440);
    expect(SleepDurationDraft.parse('24','1'),isNull);
    expect(SleepDurationDraft.parse('7','60'),isNull);
    expect(SleepDurationDraft.parse('-1',''),isNull);
    expect(SleepDurationDraft.step('','',-5),isNull);
    expect(SleepDurationDraft.step('','',5),5);
    expect(SleepDurationDraft.step('24','0',5),1440);
    expect(SleepDurationDraft.step('7','58',5),483);
    expect(SleepDurationDraft.step('0','5',-5,goal:true),1);
  });
  test('malformed legacy data is ignored without inventing sleep',(){
    final restored=SleepDiary.fromJson({'entries':{'2026-11-25':450,'bad':500,'2026-11-24':-1},'goalMinutes':-1});
    expect(restored.entries,{'2026-11-25':450});
    expect(restored.goalMinutes,isNull);
  });
}
