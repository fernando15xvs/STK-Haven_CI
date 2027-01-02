import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'dart:async';
import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/activity_review_period.dart';
import 'package:core/features/profile/data/settings_repository.dart';
import 'package:core/core/utils/weight_converter.dart';
import 'package:core/core/services/daily_verse_settings_service.dart';
import 'package:core/core/services/workout_reminder_settings_service.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final box = Hive.box(HiveBoxes.metadata);
  return SettingsRepository(box);
});

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(
  SettingsNotifier.new,
);

final settingsPersistenceFailureProvider=NotifierProvider<SettingsPersistenceFailure,int>(SettingsPersistenceFailure.new);
class SettingsPersistenceFailure extends Notifier<int>{
  @override int build()=>0;
  void report()=>state++;
}

class SettingsNotifier extends Notifier<SettingsState> {
  SettingsRepository get _repository => ref.read(settingsRepositoryProvider);
  Future<void>? _pendingWrite;
  SettingsState? _lastSaved;

  @override
  SettingsState build() {
    final saved=ref.watch(settingsRepositoryProvider).getSettings();
    _lastSaved=saved;
    return saved;
  }

  Future<void> flushPendingWrites() async {
    final pending=_pendingWrite;
    if(pending!=null)await pending;
  }

  Future<void> updateSettings(SettingsState newSettings) async {
    WorkoutOperationGuard.requireStorageAvailable();
    final repository=_repository;
    state=newSettings;
    Future<void> write() async {
      await repository.saveSettings(newSettings);
      _lastSaved=newSettings;
    }
    // The repository admits the write immediately and owns the shared queue.
    // Do not postpone admission in a notifier-local queue during restore.
    final result=write();
    final tail=result.then<void>((_) {},onError:(Object _,StackTrace __){});
    _pendingWrite=tail;
    try {await result;}
    catch (_) {
      if(ref.mounted && identical(state,newSettings)&&_lastSaved!=null)state=_lastSaved!;
      rethrow;
    }finally{
      await tail;
      if(identical(_pendingWrite,tail))_pendingWrite=null;
    }
  }

  Future<void> updateTimerSound(bool isEnabled) async {
    final newState = state.copyWith(timerSoundEnabled: isEnabled);
    await updateSettings(newState);
  }

  Future<void> setVibrationEnabled(bool isEnabled) async {
    final newState = state.copyWith(vibrationEnabled: isEnabled);
    await updateSettings(newState);
  }

  Future<void> completeOnboarding() async {
    final newState = state.copyWith(hasCompletedOnboarding: true);
    await updateSettings(newState);
  }

  void _savePreference(SettingsState next) {
    unawaited(updateSettings(next).catchError((Object error,StackTrace stack) {
      if(ref.mounted)ref.read(settingsPersistenceFailureProvider.notifier).report();
    }));
  }

  void setRirEnabled(bool enabled) {
    _savePreference(state.copyWith(isRirEnabled: enabled));
  }

  void setAutoRestEnabled(bool enabled) {
    _savePreference(state.copyWith(autoRestEnabled: enabled));
  }

  void setRestTimingMode(RestTimingMode mode) {
    _savePreference(state.copyWith(restTimingMode: mode));
  }

  /// Updates a saved view rather than copying, mutating or deleting sessions.
  Future<void> saveActivityReviewPeriod(ActivityReviewPeriod period) async {
    final existing = state.activityReviewPeriods;
    await updateSettings(state.copyWith(activityReviewPeriods: [
      period,
      ...existing.where((item) => item.id != period.id),
    ]));
  }

  Future<void> removeActivityReviewPeriod(String id) async {
    await updateSettings(state.copyWith(activityReviewPeriods:
      state.activityReviewPeriods.where((item) => item.id != id).toList()));
  }

  Future<void> setAppearance(AppearanceSettings appearance) async {
    final next = state.copyWith(appearance: appearance);
    await updateSettings(next);
  }

  void setWeightUnit(WeightUnit unit) {
    _savePreference(state.copyWith(weightUnit: unit));
  }

  void setDefaultIncrement(
    double incrementInActiveUnit,
    WeightUnit activeUnit,
  ) {
    final incrementKg = WeightConverter.toCanonicalKg(
      incrementInActiveUnit,
      activeUnit,
    );
    if(!incrementKg.isFinite||incrementKg<=0||incrementKg>100)return;
    _savePreference(state.copyWith(defaultIncrement: incrementKg));
  }

  void setExerciseIncrement(
    String exerciseId,
    double? incrementInActiveUnit,
    WeightUnit activeUnit,
  ) {
    if (exerciseId.isEmpty) return;
    final values = Map<String, double>.from(state.exerciseIncrementsKg);
    if (incrementInActiveUnit == null) {
      values.remove(exerciseId);
    } else {
      final value = WeightConverter.toCanonicalKg(
        incrementInActiveUnit,
        activeUnit,
      );
      if (!value.isFinite || value <= 0 || value > 100) return;
      values[exerciseId] = value;
    }
    _savePreference(state.copyWith(exerciseIncrementsKg: values));
  }

  void setUnilateralSideRestSeconds(int seconds) {
    final safeSeconds = seconds.clamp(0, 600).toInt();
    _savePreference(state.copyWith(unilateralSideRestSeconds: safeSeconds));
  }

  void setUnilateralSameWeightByDefault(bool enabled) {
    _savePreference(state.copyWith(unilateralSameWeightByDefault: enabled));
  }

  void setPreferredUnilateralStartSide(PreferredWorkoutSide side) {
    _savePreference(state.copyWith(preferredUnilateralStartSide: side));
  }

  void setPrefillExerciseMemoryByDefault(bool enabled) {
    _savePreference(state.copyWith(prefillExerciseMemoryByDefault: enabled));
  }

  void setPerformanceMode(PerformanceMode mode) {
    _savePreference(state.copyWith(performanceMode: mode));
  }

  void setShowDailyVerse(bool show) {
    _savePreference(state.copyWith(showDailyVerse: show));
  }

  /// Await persistence for the unified profile editor.
  Future<void> persistProfileDailyVerseVisibility(bool show) async {
    final next = state.copyWith(showDailyVerse: show);
    await updateSettings(next);
  }

  Future<void> setDailyVerseNotifications(bool enable) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    await configureDailyVerseNotifications(enable, persist: (effectiveValue) async {
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      if (!ref.mounted) throw StateError('La preferencia ya no está activa.');
      final newState = state.copyWith(dailyVerseNotifications: effectiveValue);
      await updateSettings(newState);
    });
  }

  void setCloudSyncEnabled(bool enabled) {
    _savePreference(state.copyWith(cloudSyncEnabled: enabled));
  }

  void setUnfinishedWorkoutReminders(bool enabled) {
    _savePreference(state.copyWith(unfinishedWorkoutRemindersEnabled: enabled));
  }

  void setReduceMotion(bool enabled) {
    _savePreference(state.copyWith(reduceMotion: enabled,performanceMode:PerformanceMode.automatic));
  }

  Future<void> setWorkoutReminders(bool enabled) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final effectiveValue = await configureWorkoutReminder(
      enabled: enabled,
      hour: state.workoutReminderHour,
      minute: state.workoutReminderMinute,
      daysMask: state.workoutReminderDaysMask,
    );
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    final newState = state.copyWith(workoutRemindersEnabled: effectiveValue);
    await updateSettings(newState);
  }

  Future<bool> setWorkoutReminderDays(int daysMask) async {
    if (daysMask < 1 || daysMask > 127) return false;
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    if (state.workoutRemindersEnabled) {
      final scheduled = await configureWorkoutReminder(
        enabled: true, hour: state.workoutReminderHour,
        minute: state.workoutReminderMinute, daysMask: daysMask,
      );
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      if (!scheduled) {
        // A failed reschedule may have cancelled old platform requests.
        // Never report a reminder enabled without confirmed scheduling.
        await updateSettings(state.copyWith(workoutRemindersEnabled:false));
        return false;
      }
    }
    await updateSettings(state.copyWith(workoutReminderDaysMask: daysMask));
    return state.workoutReminderDaysMask == daysMask;
  }

  Future<void> setWorkoutReminderTime({
    required int hour,
    required int minute,
  }) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final safeHour = hour.clamp(0, 23).toInt();
    final safeMinute = minute.clamp(0, 59).toInt();
    var enabled = state.workoutRemindersEnabled;
    if (enabled) {
      enabled = await configureWorkoutReminder(
        enabled: true,
        hour: safeHour,
        minute: safeMinute,
        daysMask: state.workoutReminderDaysMask,
      );
    }
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    final newState = state.copyWith(
      workoutRemindersEnabled: enabled,
      workoutReminderHour: safeHour,
      workoutReminderMinute: safeMinute,
    );
    await updateSettings(newState);
  }
}
