class HabitStudyTimerState {
  final String taskId;
  final String sessionId;
  final bool focusMode;
  final bool notifyOnEnd;
  final int focusMinutes,breakMinutes,cycle,totalCycles;
  final String focusTaskId;
  final bool isBreak;
  final int targetSeconds;
  final int accumulatedSeconds;
  final int skippedSeconds;
  final bool omitReflection;
  final DateTime? runningSince;
  final DateTime updatedAt;

  const HabitStudyTimerState({
    required this.taskId,
    this.sessionId = '',
    this.focusMode = false,
    this.notifyOnEnd=false,
    this.focusMinutes=25,this.breakMinutes=5,this.cycle=1,this.totalCycles=1,this.focusTaskId='',this.isBreak=false,
    required this.targetSeconds,
    this.accumulatedSeconds = 0,
    this.skippedSeconds=0,this.omitReflection=false,
    this.runningSince,
    required this.updatedAt,
  });

  bool get isRunning => runningSince != null;

  int elapsedSecondsAt(DateTime now) {
    final base = accumulatedSeconds < 0 ? 0 : accumulatedSeconds;
    final started = runningSince;
    if (started == null) return base;
    final delta = now.difference(started).inSeconds;
    return base + (delta < 0 ? 0 : delta);
  }

  int timelineSecondsAt(DateTime now)=>elapsedSecondsAt(now)+skippedSeconds;

  int remainingSecondsAt(DateTime now) {
    if (targetSeconds <= 0) return 0;
    final remaining = targetSeconds - timelineSecondsAt(now);
    return remaining < 0 ? 0 : remaining;
  }

  bool isCompleteAt(DateTime now) =>
      targetSeconds > 0 && timelineSecondsAt(now) >= targetSeconds;

  HabitStudyTimerState pause(DateTime now) {
    return HabitStudyTimerState(
      taskId: taskId,
      sessionId: sessionId,
      focusMode:focusMode,
      notifyOnEnd:notifyOnEnd,
      focusMinutes:focusMinutes,breakMinutes:breakMinutes,cycle:cycle,totalCycles:totalCycles,focusTaskId:focusTaskId,isBreak:isBreak,
      targetSeconds: targetSeconds,
      skippedSeconds:skippedSeconds,omitReflection:omitReflection,
      accumulatedSeconds: elapsedSecondsAt(now),
      runningSince: null,
      updatedAt: now,
    );
  }

  HabitStudyTimerState resume(DateTime now) {
    if (isRunning) return this;
    return HabitStudyTimerState(
      taskId: taskId,
      sessionId: sessionId,
      focusMode:focusMode,
      notifyOnEnd:notifyOnEnd,
      focusMinutes:focusMinutes,breakMinutes:breakMinutes,cycle:cycle,totalCycles:totalCycles,focusTaskId:focusTaskId,isBreak:isBreak,
      targetSeconds: targetSeconds,
      skippedSeconds:skippedSeconds,omitReflection:omitReflection,
      accumulatedSeconds: accumulatedSeconds,
      runningSince: now,
      updatedAt: now,
    );
  }

  HabitStudyTimerState skipGuidedSeconds(int seconds,DateTime now){
    final paused=pause(now);
    final skipped=seconds.clamp(0,paused.remainingSecondsAt(now)).toInt();
    return HabitStudyTimerState(taskId:taskId,sessionId:sessionId,focusMode:focusMode,notifyOnEnd:notifyOnEnd,focusMinutes:focusMinutes,breakMinutes:breakMinutes,cycle:cycle,totalCycles:totalCycles,focusTaskId:focusTaskId,isBreak:isBreak,targetSeconds:targetSeconds,accumulatedSeconds:paused.accumulatedSeconds,skippedSeconds:skippedSeconds+skipped,omitReflection:omitReflection,runningSince:isRunning?now:null,updatedAt:now);
  }
  Map<String, dynamic> toJson() => <String, dynamic>{
        'taskId': taskId,
        'sessionId': sessionId,
        'focusMode':focusMode,
        'notifyOnEnd':notifyOnEnd,
        'focusMinutes':focusMinutes,'breakMinutes':breakMinutes,'cycle':cycle,'totalCycles':totalCycles,'focusTaskId':focusTaskId,'isBreak':isBreak,
        'targetSeconds': targetSeconds,
        'accumulatedSeconds': accumulatedSeconds,
        'skippedSeconds':skippedSeconds,'omitReflection':omitReflection,
        'runningSince': runningSince?.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory HabitStudyTimerState.fromJson(Map<String, dynamic> json) {
    final target = (json['targetSeconds'] as num?)?.toInt() ?? 0;
    final accumulated =
        (json['accumulatedSeconds'] as num?)?.toInt() ?? 0;
    return HabitStudyTimerState(
      taskId: '${json['taskId'] ?? ''}'.trim(),
      sessionId: '${json['sessionId'] ?? ''}',
      focusMode:json['focusMode']==true,
      notifyOnEnd:json['notifyOnEnd']==true,
      focusMinutes:((json['focusMinutes'] as num?)?.toInt()??25).clamp(0,180).toInt(),breakMinutes:((json['breakMinutes'] as num?)?.toInt()??5).clamp(1,60).toInt(),cycle:((json['cycle'] as num?)?.toInt()??1).clamp(1,12).toInt(),totalCycles:((json['totalCycles'] as num?)?.toInt()??1).clamp(1,12).toInt(),focusTaskId:'${json['focusTaskId']??''}',isBreak:json['isBreak']==true,
      targetSeconds: target.clamp(0, 86400).toInt(),
      accumulatedSeconds: accumulated < 0 ? 0 : accumulated,
      skippedSeconds:((json['skippedSeconds'] as num?)?.toInt()??0).clamp(0,target.clamp(0,86400)).toInt(),omitReflection:json['omitReflection']==true,
      runningSince: json['runningSince'] == null
          ? null
          : DateTime.tryParse('${json['runningSince']}'),
      updatedAt:
          DateTime.tryParse('${json['updatedAt']}') ?? DateTime.now(),
    );
  }
}
