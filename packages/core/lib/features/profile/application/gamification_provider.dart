import 'package:core/domain/models/habit_task.dart';
import 'package:core/domain/models/personal_reading_document.dart';
import 'package:core/features/habits/application/habit_schedule_service.dart';
import 'package:core/features/habits/data/habit_task_repository.dart';
import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/gamification_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/profile/data/gamification_repository.dart';

final gamificationRepositoryProvider = Provider<GamificationRepository>((ref) {
  final box = Hive.box(HiveBoxes.gamification);
  return GamificationRepository(box);
});

class GamificationNotifier extends Notifier<GamificationState> {
  GamificationRepository get _repository=>ref.read(gamificationRepositoryProvider);
  Future<void>? _pending;
  Future<T> _serialize<T>(Future<T> Function() operation)async{
    final previous=_pending;
    final result=previous==null?Future<T>.sync(operation):previous.then((_)=>operation());
    final tail=result.then<void>((_) {},onError:(Object _,StackTrace __){});
    _pending=tail;
    try{return await result;}finally{await tail;if(identical(_pending,tail))_pending=null;}
  }

  @override
  GamificationState build() {
    final saved=ref.watch(gamificationRepositoryProvider).getGamificationState();
    // Historical medals are derived from dated evidence; XP is never replayed.
    final now=DateTime.now();
    final workout=recognizeHistory(saved,Hive.isBoxOpen(HiveBoxes.history)?ref.read(workoutHistoryProvider):const [],now);
    if(!Hive.isBoxOpen(HiveBoxes.habitTasks))return workout;
    final habits=HabitTaskRepository(Hive.box<dynamic>(HiveBoxes.habitTasks));
    return recognizeGrowth(workout,habits.getTasks(includeArchived:true),habits.getCompletions(),null,now);
  }

  static bool eligibleSet(WorkoutSet set)=>set.completed&&!set.warmup&&set.recordedOutcome==null&&
      set.performanceReps>0&&set.performedVolume.isFinite&&set.performedVolume>=0&&set.performanceWeight.isFinite&&set.performanceWeight>=0;

  /// The new series reward valid activity and distinct weeks, not heavier
  /// loads, daily streak pressure or additional XP. Dates come from evidence.
  static GamificationState recognizeHistory(GamificationState current,Iterable<WorkoutSession> history,DateTime now){
    final sessions=history.where((s)=>!s.finishedAt.isAfter(now)&&!s.finishedAt.isBefore(s.startedAt)&&s.exercises.any((e)=>e.sets.any(eligibleSet))&&s.exercises.expand((e)=>e.sets).where((set)=>set.setType==WorkoutSetType.working).every((set)=>set.completed)).toList()..sort((a,b)=>a.finishedAt.compareTo(b.finishedAt));
    final seen=<String>{};
    final valid=sessions.where((s)=>seen.add(s.id)).toList();
    final weeks=<DateTime,DateTime>{};
    for(final s in valid){final local=s.finishedAt.toLocal();final monday=DateTime(local.year,local.month,local.day-local.weekday+1);weeks.putIfAbsent(monday,()=>s.finishedAt);}
    final known={for(final a in current.achievements)a.id:a};
    void milestone(String id,String title,String description,int target,List<DateTime> dates){
      final old=known[id];if(old?.isUnlocked==true)return;
      known[id]=Achievement(id:id,title:title,description:description,progress:(dates.length/target).clamp(0.0,1.0).toDouble(),unlockedAt:dates.length>=target?dates[target-1]:null);
    }
    final dates=valid.map((s)=>s.finishedAt).toList();
    for(final n in [10,25,100,250]){milestone('sessions_$n','Trayectoria · $n sesiones','Completa $n entrenamientos con trabajo válido.',n,dates);}
    for(final n in [4,12,26,52]){milestone('weeks_$n','Constancia · $n semanas','Registra actividad válida en $n semanas distintas; no tienen que ser consecutivas.',n,weeks.values.toList());}
    return current.copyWith(achievements:List.unmodifiable(known.values));
  }

  /// Recognition is based on activity only. No XP, faith, private text,
  /// emotional ratings, wellbeing interventions or coach data are evaluated.
  static GamificationState recognizeGrowth(GamificationState current,Iterable<HabitTask> tasks,Iterable<HabitTaskCompletion> rows,Iterable<PersonalReadingDocument>? books,DateTime now){
    final known={for(final a in current.achievements)a.id:a};
    final eligible={for(final t in tasks.where((t)=>!t.faithSpecific&&t.source!=HabitTaskSource.coach&&t.type!=HabitTaskType.reflection&&!t.sourceReference.startsWith('template:focus:')&&t.category!='Sueño'&&t.category!='Recuperación'&&t.category!='Enfoque'&&t.category!='Fe'))t.id:t};
    final actual=rows.where((r)=>r.status==HabitTaskCompletionStatus.completed&&!r.completedAt.isAfter(now)).toList()..sort((a,b)=>a.completedAt.compareTo(b.completedAt));
    final days=<DateTime,DateTime>{};
    for(final r in actual){
      final task=eligible[r.taskId];if(task==null)continue;
      final local=r.completedAt.toLocal(),day=DateTime(local.year,local.month,local.day);
      final evidence=actual.where((c)=>!c.completedAt.isAfter(r.completedAt));
      if(HabitScheduleService.isCompletedOn(task,evidence,r.completedAt))days.putIfAbsent(day,()=>r.completedAt);
    }
    void milestone(String id,String title,String description,int target,List<DateTime> evidence){
      if(known[id]?.isUnlocked==true)return;
      known[id]=Achievement(id:id,title:title,description:description,progress:(evidence.length/target).clamp(0.0,1.0).toDouble(),unlockedAt:evidence.length>=target?evidence[target-1]:null);
    }
    for(final n in [7,30])milestone('habit_days_$n','Hábitos · $n días','Completa al menos un hábito personal en $n días distintos, no necesariamente consecutivos.',n,days.values.toList());
    if(books!=null){
      final dates=<DateTime,DateTime>{},seen=<String>{};
      final sessions=books.expand((d)=>d.sessions).where((s)=>s.seconds>=60&&!s.startedAt.isAfter(now)&&s.id.isNotEmpty).toList()..sort((a,b)=>a.startedAt.compareTo(b.startedAt));
      void add(DateTime date){final local=date.toLocal();dates.putIfAbsent(DateTime(local.year,local.month,local.day),()=>date);}
      for(final s in sessions){if(seen.add(s.id))add(s.startedAt);}
      for(final r in actual){final t=eligible[r.taskId];if(t?.type==HabitTaskType.readingTimer&&r.minutesSpent>0&&!(r.id.startsWith('reading:')&&seen.contains(r.id.substring(8))))add(r.completedAt);}
      final sorted=dates.values.toList()..sort();
      for(final n in [7,30])milestone('reading_days_$n','Lectura · $n días','Registra lectura real en $n días distintos.',n,sorted);
    }
    return current.copyWith(achievements:List.unmodifiable(known.values));
  }
  Future<void> reconcileGrowth({Iterable<PersonalReadingDocument>? books})=>_serialize(()async{
    if(!Hive.isBoxOpen(HiveBoxes.habitTasks))return;
    final habits=HabitTaskRepository(Hive.box<dynamic>(HiveBoxes.habitTasks));
    final next=recognizeGrowth(state,habits.getTasks(includeArchived:true),habits.getCompletions(),books,DateTime.now());
    await _repository.saveGamificationState(next);state=next;
  });

  /// Recalculate date-derived evidence without re-awarding XP or medals.
  Future<void> reconcileCorrectedHistory()=>_serialize(()async{
    final history=ref.read(workoutHistoryProvider);
    final next=recognizeHistory(state.copyWith(workoutStreak:longestStreak(history)),history,DateTime.now());
    await _repository.saveGamificationState(next);
    state=next;
  });

  Future<void> setFavoriteAchievement(String? id) => _serialize(() async {
    if(id!=null&&!state.achievements.any((a)=>a.id==id&&a.isUnlocked))throw ArgumentError('Medalla no desbloqueada');
    final next=state.copyWith(favoriteAchievementId:id,clearFavoriteAchievement:id==null);
    await _repository.saveGamificationState(next);
    state=next;
  });

  static int longestStreak(Iterable<WorkoutSession> history){
    final days=<int>{};
    for(final session in history){
      if(!session.exercises.any((e)=>e.sets.any(eligibleSet)))continue;
      final local=session.finishedAt.toLocal();
      days.add(DateTime.utc(local.year,local.month,local.day).millisecondsSinceEpoch~/86400000);
    }
    final sorted=days.toList()..sort();
    var best=0,current=0;
    int? previous;
    for(final day in sorted){
      current=previous!=null&&day==previous+1?current+1:1;
      if(current>best)best=current;
      previous=day;
    }
    return best;
  }

  Future<bool> addWorkoutSession(WorkoutSession session) => _serialize(() async {
    // Finishing a workout can be retried after an app/process failure. Never
    // award XP or volume twice for the same persisted workout session.
    if (state.hasProcessedWorkout(session.id)) {
      return false;
    }

    int completedSets = 0;
    double volume = 0.0;

    for (final exercise in session.exercises) {
      for (final set in exercise.sets) {
        if (eligibleSet(set)) {
          completedSets++;
          volume += set.performedVolume;
        }
      }
    }

    if(completedSets==0)return false;
    final durationMin = session.durationSeconds.clamp(0,8*3600).toInt() ~/ 60;
    final earnedXp =
        (completedSets * 25) + (durationMin * 5) + (volume / 200).floor();
    final newXp = state.xp + earnedXp;
    final newLevel = GamificationState.levelForXp(newXp);
    final newTotalVolume = state.totalVolumeLifted + volume;

    var next = state.copyWith(
      xp: newXp,
      level: newLevel,
      totalVolumeLifted: newTotalVolume,
      processedWorkoutIds: [
        ...state.processedWorkoutIds,
        session.id,
      ],
    );

    final history=ref.read(workoutHistoryProvider);
    final streak=longestStreak([...history,session]);
    next=next.copyWith(workoutStreak:streak);
    next=_evaluateAchievements(next,newTotalVolume);
    next=recognizeHistory(next,[...history,session],DateTime.now());
    await _repository.saveGamificationState(next);
    state=next;
    return true;
  });

  GamificationState _evaluateAchievements(GamificationState current,double totalVolume) {
    final updatedAchievements = <Achievement>[];
    bool stateChanged = false;

    for (final achievement in current.achievements) {
      if (achievement.isUnlocked) {
        updatedAchievements.add(achievement);
        continue;
      }

      double progress = achievement.progress;
      bool unlocked = false;

      switch (achievement.id) {
        case 'first_workout':
          unlocked = true;
          progress = 1.0;
          break;
        case 'volume_1000':
          progress = (totalVolume / 1000).clamp(0.0, 1.0);
          if (progress >= 1.0) unlocked = true;
          break;
        case 'streak_3':
          progress=(current.workoutStreak/3).clamp(0.0,1.0);
          unlocked=progress>=1.0;
          break;
      }

      if (unlocked || progress != achievement.progress) {
        stateChanged = true;
        updatedAchievements.add(
          achievement.copyWith(
            progress: progress,
            unlockedAt: unlocked ? DateTime.now() : null,
          ),
        );
      } else {
        updatedAchievements.add(achievement);
      }
    }

    return stateChanged?current.copyWith(achievements:updatedAchievements):current;
  }

  Future<void> checkFirstPr() => _serialize(() async {
    final updatedAchievements = <Achievement>[];
    bool stateChanged = false;

    for (final achievement in state.achievements) {
      if (achievement.isUnlocked) {
        updatedAchievements.add(achievement);
        continue;
      }
      if (achievement.id == 'first_pr') {
        updatedAchievements.add(
          achievement.copyWith(
            progress: 1.0,
            unlockedAt: DateTime.now(),
          ),
        );
        stateChanged = true;
      } else {
        updatedAchievements.add(achievement);
      }
    }

    if (stateChanged) {
      final next=state.copyWith(achievements:updatedAchievements);
      await _repository.saveGamificationState(next);
      state=next;
    }
  });
}

final gamificationProvider =
    NotifierProvider<GamificationNotifier, GamificationState>(
  GamificationNotifier.new,
);
