import 'appearance_settings.dart';
import 'package:core/domain/models/activity_review_period.dart';
export 'appearance_settings.dart';
import 'package:core/domain/models/active_program_state.dart';

enum RestTimingMode { completedSet, nextSet }

enum WeightUnit { kg, lb }

enum PreferredWorkoutSide { automatic, left, right }

enum PerformanceMode { automatic, quality, savings }

extension WeightUnitExtension on WeightUnit {
  String get label {
    switch (this) {
      case WeightUnit.kg:
        return 'kg';
      case WeightUnit.lb:
        return 'lb';
    }
  }
}

extension PreferredWorkoutSideX on PreferredWorkoutSide {
  String get label => switch (this) {
    PreferredWorkoutSide.automatic => 'Automático',
    PreferredWorkoutSide.left => 'Izquierda',
    PreferredWorkoutSide.right => 'Derecha',
  };
}

extension PerformanceModeX on PerformanceMode {
  String get label => switch (this) {
    PerformanceMode.automatic => 'Automático',
    PerformanceMode.quality => 'Calidad',
    PerformanceMode.savings => 'Ahorro',
  };
}

class SettingsState {
  final AppearanceSettings appearance;
  /// Saved historical views; actual activity remains in workout storage.
  final List<ActivityReviewPeriod> activityReviewPeriods;
  final bool isRirEnabled;
  final bool autoRestEnabled;
  final RestTimingMode restTimingMode;
  final double defaultIncrement;

  /// Per-exercise machine/plate step in canonical kilograms.
  final Map<String, double> exerciseIncrementsKg;
  final WeightUnit weightUnit;
  final bool vibrationEnabled;
  final bool timerSoundEnabled;
  final bool hasCompletedOnboarding;
  final ActiveProgramState? activeProgram;
  final bool showDailyVerse;
  final bool dailyVerseNotifications;
  final bool workoutRemindersEnabled;
  final bool unfinishedWorkoutRemindersEnabled;
  final int workoutReminderHour;
  final int workoutReminderMinute;
  /// Bits 0–6 represent Monday–Sunday. Legacy backups default to every day.
  final int workoutReminderDaysMask;
  final bool cloudSyncEnabled;
  final bool reduceMotion;
  final int unilateralSideRestSeconds;
  final bool unilateralSameWeightByDefault;
  final PreferredWorkoutSide preferredUnilateralStartSide;
  final bool prefillExerciseMemoryByDefault;
  final PerformanceMode performanceMode;

  const SettingsState({
    this.appearance = const AppearanceSettings(),
    this.activityReviewPeriods = const [],
    this.isRirEnabled = true,
    this.autoRestEnabled = true,
    this.restTimingMode = RestTimingMode.completedSet,
    this.defaultIncrement = 2.5,
    this.exerciseIncrementsKg = const {},
    this.weightUnit = WeightUnit.kg,
    this.vibrationEnabled = true,
    this.timerSoundEnabled = true,
    this.hasCompletedOnboarding = false,
    this.activeProgram,
    this.showDailyVerse = true,
    this.dailyVerseNotifications = true,
    this.workoutRemindersEnabled = false,
    this.unfinishedWorkoutRemindersEnabled = false,
    this.workoutReminderHour = 18,
    this.workoutReminderMinute = 0,
    this.workoutReminderDaysMask = 127,
    this.cloudSyncEnabled = false,
    this.reduceMotion = false,
    this.unilateralSideRestSeconds = 60,
    this.unilateralSameWeightByDefault = true,
    this.preferredUnilateralStartSide = PreferredWorkoutSide.automatic,
    this.prefillExerciseMemoryByDefault = false,
    this.performanceMode = PerformanceMode.automatic,
  });

  SettingsState copyWith({
    AppearanceSettings? appearance,
    List<ActivityReviewPeriod>? activityReviewPeriods,
    bool? isRirEnabled,
    bool? autoRestEnabled,
    RestTimingMode? restTimingMode,
    double? defaultIncrement,
    Map<String, double>? exerciseIncrementsKg,
    WeightUnit? weightUnit,
    bool? vibrationEnabled,
    bool? timerSoundEnabled,
    bool? hasCompletedOnboarding,
    ActiveProgramState? activeProgram,
    bool clearActiveProgram = false,
    bool? showDailyVerse,
    bool? dailyVerseNotifications,
    bool? workoutRemindersEnabled,
    bool? unfinishedWorkoutRemindersEnabled,
    int? workoutReminderHour,
    int? workoutReminderMinute,
    int? workoutReminderDaysMask,
    bool? cloudSyncEnabled,
    bool? reduceMotion,
    int? unilateralSideRestSeconds,
    bool? unilateralSameWeightByDefault,
    PreferredWorkoutSide? preferredUnilateralStartSide,
    bool? prefillExerciseMemoryByDefault,
    PerformanceMode? performanceMode,
  }) {
    return SettingsState(
      appearance: appearance ?? this.appearance,
      activityReviewPeriods: List.unmodifiable(activityReviewPeriods ?? this.activityReviewPeriods),
      isRirEnabled: isRirEnabled ?? this.isRirEnabled,
      autoRestEnabled: autoRestEnabled ?? this.autoRestEnabled,
      restTimingMode: restTimingMode ?? this.restTimingMode,
      defaultIncrement: defaultIncrement ?? this.defaultIncrement,
      exerciseIncrementsKg: Map.unmodifiable(
        exerciseIncrementsKg ?? this.exerciseIncrementsKg,
      ),
      weightUnit: weightUnit ?? this.weightUnit,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      timerSoundEnabled: timerSoundEnabled ?? this.timerSoundEnabled,
      hasCompletedOnboarding:
          hasCompletedOnboarding ?? this.hasCompletedOnboarding,
      activeProgram: clearActiveProgram
          ? null
          : (activeProgram ?? this.activeProgram),
      showDailyVerse: showDailyVerse ?? this.showDailyVerse,
      dailyVerseNotifications:
          dailyVerseNotifications ?? this.dailyVerseNotifications,
      workoutRemindersEnabled:
          workoutRemindersEnabled ?? this.workoutRemindersEnabled,
      unfinishedWorkoutRemindersEnabled:
          unfinishedWorkoutRemindersEnabled ??
          this.unfinishedWorkoutRemindersEnabled,
      workoutReminderHour: workoutReminderHour ?? this.workoutReminderHour,
      workoutReminderMinute:
          workoutReminderMinute ?? this.workoutReminderMinute,
      workoutReminderDaysMask: workoutReminderDaysMask ?? this.workoutReminderDaysMask,
      cloudSyncEnabled: cloudSyncEnabled ?? this.cloudSyncEnabled,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      unilateralSideRestSeconds:
          unilateralSideRestSeconds ?? this.unilateralSideRestSeconds,
      unilateralSameWeightByDefault:
          unilateralSameWeightByDefault ?? this.unilateralSameWeightByDefault,
      preferredUnilateralStartSide:
          preferredUnilateralStartSide ?? this.preferredUnilateralStartSide,
      prefillExerciseMemoryByDefault:
          prefillExerciseMemoryByDefault ?? this.prefillExerciseMemoryByDefault,
      performanceMode: performanceMode ?? this.performanceMode,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'appearance': appearance.toJson(),
      'activityReviewPeriods': activityReviewPeriods.map((p) => p.toJson()).toList(),
      'isRirEnabled': isRirEnabled,
      'autoRestEnabled': autoRestEnabled,
      'restTimingMode': restTimingMode.name,
      'defaultIncrement': defaultIncrement,
      'exerciseIncrementsKg': exerciseIncrementsKg,
      'weightUnit': weightUnit.name,
      'vibrationEnabled': vibrationEnabled,
      'timerSoundEnabled': timerSoundEnabled,
      'hasCompletedOnboarding': hasCompletedOnboarding,
      'activeProgram': activeProgram?.toJson(),
      'showDailyVerse': showDailyVerse,
      'dailyVerseNotifications': dailyVerseNotifications,
      'workoutRemindersEnabled': workoutRemindersEnabled,
      'unfinishedWorkoutRemindersEnabled': unfinishedWorkoutRemindersEnabled,
      'workoutReminderHour': workoutReminderHour,
      'workoutReminderMinute': workoutReminderMinute,
      'workoutReminderDaysMask': workoutReminderDaysMask,
      'cloudSyncEnabled': cloudSyncEnabled,
      'reduceMotion': reduceMotion,
      'unilateralSideRestSeconds': unilateralSideRestSeconds,
      'unilateralSameWeightByDefault': unilateralSameWeightByDefault,
      'preferredUnilateralStartSide': preferredUnilateralStartSide.name,
      'prefillExerciseMemoryByDefault': prefillExerciseMemoryByDefault,
      'performanceMode': performanceMode.name,
    };
  }

  double incrementForExercise(String exerciseId) {
    final value = exerciseIncrementsKg[exerciseId];
    return value != null && value.isFinite && value > 0
        ? value
        : defaultIncrement;
  }

  static Map<String, double> _readExerciseIncrements(Object? raw) {
    if (raw is! Map || raw.length > 500) return const {};
    final parsed = <String, double>{};
    for (final entry in raw.entries) {
      if (entry.key is! String || entry.value is! num) continue;
      final value = (entry.value as num).toDouble();
      if ((entry.key as String).isNotEmpty &&
          value.isFinite &&
          value > 0 &&
          value <= 100) {
        parsed[entry.key as String] = value;
      }
    }
    return Map.unmodifiable(parsed);
  }

  factory SettingsState.fromJson(Map<String, dynamic> json) {
    final hour = (json['workoutReminderHour'] as num?)?.toInt() ?? 18;
    final minute = (json['workoutReminderMinute'] as num?)?.toInt() ?? 0;
    final rawDays = json['workoutReminderDaysMask'];
    final days = rawDays is int && rawDays >= 1 && rawDays <= 127 ? rawDays : 127;
    final sideRest = (json['unilateralSideRestSeconds'] as num?)?.toInt() ?? 60;
    return SettingsState(
      appearance: AppearanceSettings.fromJson(json['appearance']),
      activityReviewPeriods: ActivityReviewPeriod.readList(json['activityReviewPeriods']),
      isRirEnabled: json['isRirEnabled'] as bool? ?? true,
      autoRestEnabled: json['autoRestEnabled'] as bool? ?? true,
      restTimingMode: RestTimingMode.values.firstWhere(
        (v) => v.name == json['restTimingMode'],
        orElse: () => RestTimingMode.completedSet,
      ),
      defaultIncrement: (json['defaultIncrement'] as num?)?.toDouble() ?? 2.5,
      exerciseIncrementsKg: _readExerciseIncrements(
        json['exerciseIncrementsKg'],
      ),
      weightUnit: WeightUnit.values.firstWhere(
        (e) => e.name == json['weightUnit'],
        orElse: () => WeightUnit.kg,
      ),
      vibrationEnabled: json['vibrationEnabled'] as bool? ?? true,
      timerSoundEnabled: json['timerSoundEnabled'] as bool? ?? true,
      hasCompletedOnboarding: json['hasCompletedOnboarding'] as bool? ?? false,
      activeProgram: json['activeProgram'] != null
          ? ActiveProgramState.fromJson(
              Map<String, dynamic>.from(json['activeProgram']),
            )
          : null,
      showDailyVerse: json['showDailyVerse'] as bool? ?? true,
      dailyVerseNotifications: json['dailyVerseNotifications'] as bool? ?? true,
      workoutRemindersEnabled:
          json['workoutRemindersEnabled'] as bool? ?? false,
      unfinishedWorkoutRemindersEnabled:
          json['unfinishedWorkoutRemindersEnabled'] as bool? ?? false,
      workoutReminderHour: hour.clamp(0, 23).toInt(),
      workoutReminderMinute: minute.clamp(0, 59).toInt(),
      workoutReminderDaysMask: days,
      cloudSyncEnabled: json['cloudSyncEnabled'] as bool? ?? false,
      reduceMotion: json['reduceMotion'] as bool? ?? false,
      unilateralSideRestSeconds: sideRest.clamp(0, 600).toInt(),
      unilateralSameWeightByDefault:
          json['unilateralSameWeightByDefault'] as bool? ?? true,
      preferredUnilateralStartSide: PreferredWorkoutSide.values.firstWhere(
        (value) => value.name == json['preferredUnilateralStartSide'],
        orElse: () => PreferredWorkoutSide.automatic,
      ),
      prefillExerciseMemoryByDefault:
          json['prefillExerciseMemoryByDefault'] as bool? ?? false,
      performanceMode: PerformanceMode.values.firstWhere(
        (value) => value.name == json['performanceMode'],
        orElse: () => PerformanceMode.automatic,
      ),
    );
  }
}
