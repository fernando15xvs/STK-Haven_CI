import 'dart:math';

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

  @override
  GamificationState build() {
    return ref.watch(gamificationRepositoryProvider).getGamificationState();
  }

  static bool eligibleSet(WorkoutSet set)=>set.completed&&!set.warmup&&set.recordedOutcome==null&&
      set.performanceReps>0&&set.performedVolume.isFinite&&set.performedVolume>=0&&set.performanceWeight.isFinite&&set.performanceWeight>=0;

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

  Future<bool> addWorkoutSession(WorkoutSession session) async {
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
    final newLevel = sqrt(newXp / 150).floor() + 1;
    final newTotalVolume = state.totalVolumeLifted + volume;

    state = state.copyWith(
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
    state=state.copyWith(workoutStreak:streak);
    _evaluateAchievements(newTotalVolume);
    await _repository.saveGamificationState(state);
    return true;
  }

  void _evaluateAchievements(double totalVolume) {
    final updatedAchievements = <Achievement>[];
    bool stateChanged = false;

    for (final achievement in state.achievements) {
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
          progress=(state.workoutStreak/3).clamp(0.0,1.0);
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

    if (stateChanged) {
      state = state.copyWith(achievements: updatedAchievements);
    }
  }

  Future<void> checkFirstPr() async {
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
      state = state.copyWith(achievements: updatedAchievements);
      await _repository.saveGamificationState(state);
    }
  }
}

final gamificationProvider =
    NotifierProvider<GamificationNotifier, GamificationState>(
  GamificationNotifier.new,
);
