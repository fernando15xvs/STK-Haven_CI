import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/domain/models/habit_study_timer.dart';
import 'package:core/features/habits/application/habit_tasks_provider.dart';
import 'package:core/features/habits/application/focus_timer_notification_service.dart';
import 'package:riverpod/riverpod.dart';
import 'package:uuid/uuid.dart';

/// Reader leases and persistent habit timers are mutually exclusive.
final externalStudySessionProvider=NotifierProvider<ExternalStudySessionNotifier,String?>(ExternalStudySessionNotifier.new);
class ExternalStudySessionNotifier extends Notifier<String?>{
  @override String? build()=>null;
  bool acquire(String id){
    if(id.isEmpty||ref.read(habitStudyTimerProvider)!=null||ref.read(habitStudyTimerProvider.notifier).isStarting||(state!=null&&state!=id))return false;
    state=id;return true;
  }
  void release(String id){if(state==id)state=null;}
}
final habitStudyTimerProvider = NotifierProvider<HabitStudyTimerNotifier, HabitStudyTimerState?>(HabitStudyTimerNotifier.new);

class HabitStudyTimerNotifier extends Notifier<HabitStudyTimerState?> {
  bool _starting=false;
  bool get isStarting=>_starting;
  Future<void> _tail=Future.value();
  Future<void> _enqueue(Future<void> Function(int epoch) action) async {
    final epoch=WorkoutOperationGuard.captureStorageEpoch();
    final next=_tail.then((_){
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      return action(epoch);
    });
    _tail=next.then<void>((_) {},onError:(Object _,StackTrace __){});
    return next;
  }
  @override
  HabitStudyTimerState? build()=>ref.watch(habitTaskRepositoryProvider).getActiveStudyTimer();

  Future<void> _notify(HabitStudyTimerState timer) async {
    await FocusTimerNotificationService.reconcile(() {
      final now = DateTime.now();
      final remaining = timer.remainingSecondsAt(now);
      return timer.notifyOnEnd && timer.isRunning && remaining > 0
          ? now.add(Duration(seconds: remaining)) : null;
    });
  }
  Future<void> start({required String taskId,required int targetMinutes,bool focusMode=false,bool notifyOnEnd=false,int? focusMinutes,int breakMinutes=5,int cycle=1,int totalCycles=1,String? focusTaskId,bool isBreak=false,bool omitReflection=false})=>_enqueue((epoch)async{
    if(state!=null){if(state!.taskId==taskId)return;throw StateError('Ya hay una sesión activa');}
    if(ref.read(externalStudySessionProvider)!=null)throw StateError('Finaliza la sesión de lectura primero');
    final now=DateTime.now();
    final next=HabitStudyTimerState(taskId:taskId,sessionId:const Uuid().v4(),focusMode:focusMode,
      notifyOnEnd:notifyOnEnd,focusMinutes:(focusMinutes??targetMinutes).clamp(0,180).toInt(),breakMinutes:breakMinutes.clamp(1,60).toInt(),cycle:cycle.clamp(1,12).toInt(),totalCycles:totalCycles.clamp(1,12).toInt(),focusTaskId:focusTaskId??taskId,isBreak:isBreak,omitReflection:omitReflection,targetSeconds:targetMinutes.clamp(0,1440).toInt()*60,runningSince:now,updatedAt:now);
    _starting=true;
    try{await ref.read(habitTaskRepositoryProvider).saveActiveStudyTimer(next);
    WorkoutOperationGuard.requireStorageEpoch(epoch);state=next;await _notify(next);}finally{_starting=false;}
  });
  Future<void> pause()=>_enqueue((epoch)async{
    final current=state;if(current==null||!current.isRunning)return;
    final next=current.pause(DateTime.now());
    await ref.read(habitTaskRepositoryProvider).saveActiveStudyTimer(next);
    WorkoutOperationGuard.requireStorageEpoch(epoch);state=next;try{await FocusTimerNotificationService.cancel();}catch(_){}
  });
  Future<void> resume()=>_enqueue((epoch)async{
    final current=state;if(current==null||current.isRunning)return;
    if(current.focusMode&&current.isCompleteAt(DateTime.now()))return;
    final next=current.resume(DateTime.now());
    await ref.read(habitTaskRepositoryProvider).saveActiveStudyTimer(next);
    WorkoutOperationGuard.requireStorageEpoch(epoch);state=next;await _notify(next);
  });
  Future<void> skipGuidedSeconds(int seconds)=>_enqueue((epoch)async{
    final current=state;if(current==null||current.focusMode||current.targetSeconds<=0)return;
    final next=current.skipGuidedSeconds(seconds,DateTime.now());
    await ref.read(habitTaskRepositoryProvider).saveActiveStudyTimer(next);WorkoutOperationGuard.requireStorageEpoch(epoch);state=next;await _notify(next);
  });
  Future<void> clear()=>_enqueue((epoch)async{
    await ref.read(habitTaskRepositoryProvider).clearActiveStudyTimer();
    WorkoutOperationGuard.requireStorageEpoch(epoch);state=null;try{await FocusTimerNotificationService.cancel();}catch(_){}
  });
}
