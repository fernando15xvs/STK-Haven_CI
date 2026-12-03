import 'dart:io';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:core/features/recovery/application/recovery_history_range.dart';
import 'package:core/features/recovery/application/recovery_history.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:hive/hive.dart';
import 'package:riverpod/riverpod.dart';
import 'package:test/test.dart';

void main(){
  final today=DateTime(2026,11,30);
  final older=DateTime(2026,11,29);
  RecoveryCheckIn check(DateTime day,int quality)=>RecoveryCheckIn(date:day,energy:4,sleep:quality,stress:2,soreness:2,updatedAt:day);
  test('range includes quality-only, duration-only and a measured zero; check-in wins over legacy quality',(){
    final diary=SleepDiary.empty().withEntry(today,0).withQuality(today,2)
      .withEntry(older,480).withQuality(DateTime(2026,11,28),3)
      .withEntry(DateTime(2026,10,1),540);
    final view=SleepHistorySnapshot.from(diary,[check(today,5)],RecoveryHistoryRange.last(today,7));
    expect(view.nights.map((e)=>e.day),['2026-11-30','2026-11-29','2026-11-28']);
    expect(view.durationCount,2);
    expect(view.averageMinutes,240);
    expect(view.qualityCount,2);
    expect(view.averageQuality,4);
    expect(view.nights.first.hasCheckIn,isTrue);
    expect(view.nights.last.minutes,isNull);
    expect(diary.withoutEntry(today).qualityFor(today),2);
    expect(SleepHistorySnapshot.from(diary,[],RecoveryHistoryRange.between(older,older)).averageMinutes,480);
  });
  test('full history no longer discards access after 90 days',(){
    final entries=[for(var i=0;i<400;i++)check(DateTime(today.year,today.month,today.day-i),4)];
    expect(RecoveryHistorySnapshot.fromEntries(entries,limit:null).completedDays,400);
    expect(RecoveryHistorySnapshot.fromEntries(entries).completedDays,14);
    expect(entries.where((e)=>RecoveryHistoryRange.last(today,7).contains(e.date)).length,7);
  });
  test('historical save uses the selected date and quality needs only the recovery write',()async{
    final dir=await Directory.systemTemp.createTemp('stk_recovery_sleep');
    Hive.init(dir.path);
    final box=await Hive.openBox<dynamic>(HiveBoxes.recovery);
    await Hive.openBox<dynamic>(HiveBoxes.metadata);
    final container=ProviderContainer();
    try{
      final now=DateTime.now();
      final previous=DateTime(now.year,now.month,now.day-1);
      final recovery=container.read(recoveryProvider.notifier);
      final sleep=container.read(sleepDiaryProvider.notifier);
      await Future.wait([sleep.saveNight(previous,450),sleep.setGoal(480),sleep.saveNight(now,0)]);
      expect(container.read(sleepDiaryProvider).minutesFor(previous),450);
      expect(container.read(sleepDiaryProvider).minutesFor(now),0);
      expect(container.read(sleepDiaryProvider).goalMinutes,480);
      final lease=recovery.storageIdentity;
      // Subscribe before saving so the regression covers live consumers even
      // while today's provider remains null for historical edits.
      final historyEvents=<List<RecoveryCheckIn>>[];
      final subscription=container.listen(recoveryHistoryProvider,(_,next)=>historyEvents.add(next),fireImmediately:true);
      expect(historyEvents.single,isEmpty);
      await recovery.save(date:previous,energy:4,sleep:5,stress:2,soreness:2,expectedStorage:lease);
      expect(container.read(recoveryProvider),isNull);
      expect(container.read(recoveryHistoryProvider).single.date,previous);
      await container.pump();
      expect(historyEvents.last.single.sleep,5);
      expect(container.read(sleepDiaryProvider).qualityFor(previous),isNull);
      expect(SleepHistorySnapshot.from(container.read(sleepDiaryProvider),container.read(recoveryHistoryProvider),
        RecoveryHistoryRange.last(now,7)).averageQuality,5);
      await recovery.save(date:previous,energy:3,sleep:4,stress:2,soreness:2,expectedStorage:lease);
      expect(box.length,1);
      expect(container.read(recoveryHistoryProvider).single.sleep,4);
      await container.pump();
      expect(historyEvents.last.single.sleep,4);
      subscription.close();
      await recovery.save(date:previous,energy:3,sleep:4,stress:2,soreness:2,expectedStorage:lease,
        replacePrivateNote:true,privateNoteId:'opaque-reference');
      expect(container.read(recoveryHistoryProvider).single.privateNoteId,'opaque-reference');
      await recovery.save(date:previous,energy:3,sleep:4,stress:2,soreness:2,expectedStorage:lease);
      expect(container.read(recoveryHistoryProvider).single.privateNoteId,'opaque-reference');
      await recovery.save(date:previous,energy:3,sleep:4,stress:2,soreness:2,expectedStorage:lease,replacePrivateNote:true);
      expect(container.read(recoveryHistoryProvider).single.privateNoteId,isNull);
      await sleep.deleteNight(previous);
      expect(container.read(recoveryHistoryProvider).single.sleep,4);
      await expectLater(recovery.save(date:now,energy:3,sleep:3,stress:3,soreness:3,expectedStorage:Object()),throwsStateError);
      await expectLater(sleep.setGoal(420,expectedStorage:Object()),throwsStateError);
      expect(container.read(sleepDiaryProvider).goalMinutes,480);
    }finally{container.dispose();await Hive.close();await dir.delete(recursive:true);}
  });
}
