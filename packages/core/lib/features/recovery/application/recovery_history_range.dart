import 'recovery_history.dart';
import 'recovery_provider.dart';
import 'sleep_diary.dart';

/// Calendar-day filters shared by summaries, charts and lists. No missing
/// observation is synthesized; the bounds are inclusive local dates.
class RecoveryHistoryRange {
  const RecoveryHistoryRange({this.startKey,required this.endKey});
  final String? startKey;
  final String endKey;
  factory RecoveryHistoryRange.last(DateTime now,int? days) {
    final local=now.toLocal();
    return RecoveryHistoryRange(startKey:days==null?null:SleepDiary.dayKey(DateTime(local.year,local.month,local.day-days+1)),endKey:SleepDiary.dayKey(local));
  }
  factory RecoveryHistoryRange.between(DateTime start,DateTime end) =>
    RecoveryHistoryRange(startKey:SleepDiary.dayKey(start),endKey:SleepDiary.dayKey(end));
  bool containsKey(String key)=>(startKey==null||key.compareTo(startKey!)>=0)&&key.compareTo(endKey)<=0;
  bool contains(DateTime date)=>containsKey(SleepDiary.dayKey(date));
  @override
  bool operator ==(Object other)=>other is RecoveryHistoryRange&&other.startKey==startKey&&other.endKey==endKey;
  @override
  int get hashCode=>Object.hash(startKey,endKey);
}
class SleepHistoryNight {
  const SleepHistoryNight(this.day,this.minutes,this.quality,{required this.hasCheckIn});
  final String day;
  final int? minutes,quality;
  final bool hasCheckIn;
}
class SleepHistorySnapshot {
  const SleepHistorySnapshot(this.nights);
  final List<SleepHistoryNight> nights;
  factory SleepHistorySnapshot.from(SleepDiary diary,Iterable<RecoveryCheckIn> checkIns,RecoveryHistoryRange range){
    final entries=RecoveryHistorySnapshot.fromEntries(checkIns,limit:null).entries;
    final ratings={for(final entry in entries)SleepDiary.dayKey(entry.date):entry.sleep};
    final keys={...diary.entries.keys,...diary.qualities.keys,...ratings.keys}.where(range.containsKey).toList()..sort((a,b)=>b.compareTo(a));
    return SleepHistorySnapshot(List.unmodifiable(keys.map((key)=>SleepHistoryNight(key,diary.entries[key],ratings[key]??diary.qualities[key],hasCheckIn:ratings.containsKey(key)))));
  }
  int get durationCount=>nights.where((n)=>n.minutes!=null).length;
  int get qualityCount=>nights.where((n)=>n.quality!=null).length;
  double? get averageMinutes=>durationCount==0?null:nights.fold<int>(0,(sum,n)=>sum+(n.minutes??0))/durationCount;
  double? get averageQuality=>qualityCount==0?null:nights.fold<int>(0,(sum,n)=>sum+(n.quality??0))/qualityCount;
}
