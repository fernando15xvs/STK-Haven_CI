import 'dart:math' as math;

class Achievement {
  final String id;
  final String title;
  final String description;
  final DateTime? unlockedAt;
  final double progress;

  const Achievement({
    required this.id,
    required this.title,
    required this.description,
    this.unlockedAt,
    this.progress = 0.0,
  });

  bool get isUnlocked => unlockedAt != null;
  String get category=>id.startsWith('habit_days_')?'Hábitos':id.startsWith('reading_days_')?'Lectura':id.startsWith('sessions_')?'Entrenamiento':id.startsWith('weeks_')||id=='streak_3'?'Constancia':id=='first_pr'?'Superación':'Trayectoria';
  String? get tier=>switch(id){'sessions_10'||'weeks_4'=>'Bronce','sessions_25'||'weeks_12'=>'Plata','sessions_100'||'weeks_26'=>'Oro','sessions_250'||'weeks_52'=>'Platino',_=>null};

  Achievement copyWith({
    String? title,
    String? description,
    DateTime? unlockedAt,
    double? progress,
  }) {
    return Achievement(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      unlockedAt: unlockedAt ?? this.unlockedAt,
      progress: progress ?? this.progress,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'unlockedAt': unlockedAt?.toIso8601String(),
      'progress': progress,
    };
  }

  factory Achievement.fromJson(Map<String, dynamic> json) {
    return Achievement(
      id: json['id'] as String,
      title: json['title'] as String,
      description: json['description'] as String,
      unlockedAt: json['unlockedAt'] != null
          ? DateTime.parse(json['unlockedAt'] as String)
          : null,
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class GamificationState {
  final int xp;
  final int level;
  final double totalVolumeLifted;
  final int workoutStreak;
  final List<Achievement> achievements;
  final List<String> processedWorkoutIds;
  final String? favoriteAchievementId;

  const GamificationState({
    this.xp = 0,
    this.level = 1,
    this.totalVolumeLifted = 0.0,
    this.workoutStreak = 0,
    this.achievements = const [],
    this.processedWorkoutIds = const [],
    this.favoriteAchievementId,
  });

  static int levelForXp(int xp)=>math.sqrt(math.max(0,xp)/150).floor()+1;
  int get xpAtLevel=>150*math.pow(math.max(1,level)-1,2).toInt();
  int get xpAtNextLevel=>150*math.pow(math.max(1,level),2).toInt();
  int get xpRemaining=>math.max(0,xpAtNextLevel-xp);
  double get levelProgress=>((xp-xpAtLevel)/(xpAtNextLevel-xpAtLevel)).clamp(0.0,1.0).toDouble();
  static const ranks=[(1,'Iniciando'),(5,'En camino'),(15,'Disciplinado'),(30,'Veterano'),(50,'Ejemplo de constancia')];
  String get rank=>ranks.lastWhere((r)=>r.$1<=math.max(1,level)).$2;
  (int,String)? get nextRank {for(final r in ranks){if(r.$1>level)return r;}return null;}
  Achievement? get favoriteAchievement {for(final a in achievements){if(a.id==favoriteAchievementId&&a.isUnlocked)return a;}return null;}
  List<Achievement> get unlockedNewestFirst=>achievements.where((a)=>a.isUnlocked).toList()..sort((a,b){final date=b.unlockedAt!.compareTo(a.unlockedAt!);return date==0?a.id.compareTo(b.id):date;});
  List<Achievement> get upcoming=>achievements.where((a)=>!a.isUnlocked).toList()..sort((a,b){final progress=b.progress.compareTo(a.progress);return progress==0?achievements.indexOf(a).compareTo(achievements.indexOf(b)):progress;});

  bool hasProcessedWorkout(String workoutId) =>
      processedWorkoutIds.contains(workoutId);

  GamificationState copyWith({
    int? xp,
    int? level,
    double? totalVolumeLifted,
    int? workoutStreak,
    List<Achievement>? achievements,
    List<String>? processedWorkoutIds,
    String? favoriteAchievementId,
    bool clearFavoriteAchievement=false,
  }) {
    return GamificationState(
      xp: xp ?? this.xp,
      level: level ?? this.level,
      totalVolumeLifted: totalVolumeLifted ?? this.totalVolumeLifted,
      workoutStreak: workoutStreak ?? this.workoutStreak,
      achievements: achievements ?? this.achievements,
      processedWorkoutIds: processedWorkoutIds ?? this.processedWorkoutIds,
      favoriteAchievementId:clearFavoriteAchievement?null:favoriteAchievementId??this.favoriteAchievementId,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'xp': xp,
      'level': level,
      'totalVolumeLifted': totalVolumeLifted,
      'workoutStreak': workoutStreak,
      'achievements': achievements.map((a) => a.toJson()).toList(),
      'processedWorkoutIds': processedWorkoutIds,
      'favoriteAchievementId':favoriteAchievementId,
    };
  }

  factory GamificationState.fromJson(Map<String, dynamic> json) {
    return GamificationState(
      xp: json['xp'] as int? ?? 0,
      level: json['level'] as int? ?? 1,
      totalVolumeLifted:
          (json['totalVolumeLifted'] as num?)?.toDouble() ?? 0.0,
      workoutStreak: json['workoutStreak'] as int? ?? 0,
      achievements: (json['achievements'] as List<dynamic>?)
              ?.map((e) => Achievement.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          [],
      favoriteAchievementId:json['favoriteAchievementId'] as String?,
      processedWorkoutIds: (json['processedWorkoutIds'] as List<dynamic>?)
              ?.map((id) => id.toString())
              .toList() ??
          [],
    );
  }
}
