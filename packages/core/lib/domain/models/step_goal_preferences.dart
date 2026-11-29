import 'wellness_goal_change.dart';

enum StepReminderCadence {
  gentle,
  balanced,
}

class StepGoalPreferences {
  final int targetSteps;
  final bool usesStkReference;
  final bool reminderEnabled;
  final StepReminderCadence reminderCadence;
  final List<WellnessGoalChange> goalChanges;

  const StepGoalPreferences({
    this.targetSteps = 10000,
    this.usesStkReference = false,
    this.reminderEnabled = false,
    this.reminderCadence = StepReminderCadence.balanced,
    this.goalChanges = const <WellnessGoalChange>[],
  });

  StepGoalPreferences copyWith({
    int? targetSteps,
    bool? usesStkReference,
    bool? reminderEnabled,
    StepReminderCadence? reminderCadence,
    List<WellnessGoalChange>? goalChanges,
  }) {
    return StepGoalPreferences(
      targetSteps: targetSteps ?? this.targetSteps,
      usesStkReference: usesStkReference ?? this.usesStkReference,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderCadence: reminderCadence ?? this.reminderCadence,
      goalChanges: goalChanges ?? this.goalChanges,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'targetSteps': targetSteps,
        'usesStkReference': usesStkReference,
        'reminderEnabled': reminderEnabled,
        'reminderCadence': reminderCadence.name,
        'goalChanges': goalChanges.map((e)=>e.toJson()).toList(),
      };

  factory StepGoalPreferences.fromJson(Map<String, dynamic> json) {
    final rawTarget = (json['targetSteps'] as num?)?.toInt() ?? 10000;
    final cadence = switch (json['reminderCadence']?.toString()) {
      'gentle' => StepReminderCadence.gentle,
      'balanced' => StepReminderCadence.balanced,
      _ => StepReminderCadence.balanced,
    };

    return StepGoalPreferences(
      targetSteps: rawTarget.clamp(1000, 50000).toInt(),
      usesStkReference: json['usesStkReference'] == true,
      reminderEnabled: json['reminderEnabled'] as bool? ?? false,
      reminderCadence: cadence,
      goalChanges: WellnessGoalChange.restore(json['goalChanges']),
    );
  }
}
