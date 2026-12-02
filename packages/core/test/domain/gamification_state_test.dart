import 'package:test/test.dart';
import 'package:core/domain/models/gamification_state.dart';

void main() {
  test('level formula, rank and favorite survive backup without changing XP',(){
    final medal=Achievement(id:'sessions_10',title:'Trayectoria',description:'10 sesiones',unlockedAt:DateTime(2026,1,1),progress:1);
    final state=GamificationState(xp:86053,level:GamificationState.levelForXp(86053),achievements:[medal],favoriteAchievementId:medal.id);
    expect(state.level,24);expect(state.xpRemaining,347);expect(state.rank,'Disciplinado');
    final restored=GamificationState.fromJson(state.toJson());
    expect(restored.favoriteAchievement?.id,medal.id);expect(restored.xp,86053);
    expect(restored.copyWith(clearFavoriteAchievement:true).favoriteAchievement,isNull);
  });
  test('processed workout ids survive serialization', () {
    const state = GamificationState(
      xp: 120,
      level: 2,
      processedWorkoutIds: ['workout-1', 'workout-2'],
    );

    final restored = GamificationState.fromJson(state.toJson());

    expect(restored.xp, 120);
    expect(restored.level, 2);
    expect(restored.hasProcessedWorkout('workout-1'), isTrue);
    expect(restored.hasProcessedWorkout('workout-2'), isTrue);
    expect(restored.hasProcessedWorkout('workout-3'), isFalse);
  });

  test('older state without processed ids remains compatible', () {
    final restored = GamificationState.fromJson({
      'xp': 50,
      'level': 1,
      'totalVolumeLifted': 250.0,
      'workoutStreak': 0,
      'achievements': <Map<String, dynamic>>[],
    });

    expect(restored.processedWorkoutIds, isEmpty);
  });
}
