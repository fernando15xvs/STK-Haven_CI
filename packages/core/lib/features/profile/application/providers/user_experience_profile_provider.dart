import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/features/habits/application/habit_tasks_provider.dart';
import 'package:core/features/habits/application/habit_study_timer_provider.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/features/profile/application/profile_edit_policy.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/features/profile/data/user_experience_profile_repository.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';

final userExperienceProfileRepositoryProvider =
    Provider<UserExperienceProfileRepository>((ref) {
  return UserExperienceProfileRepository(
    Hive.box<dynamic>(HiveBoxes.metadata),
  );
});

final userExperienceProfileProvider = AsyncNotifierProvider<
    UserExperienceProfileNotifier,
    UserExperienceProfile>(UserExperienceProfileNotifier.new);

class UserExperienceProfileNotifier
    extends AsyncNotifier<UserExperienceProfile> {
  UserExperienceProfileRepository get _repository =>
      ref.read(userExperienceProfileRepositoryProvider);

  @override
  Future<UserExperienceProfile> build() async {
    final repository = ref.watch(userExperienceProfileRepositoryProvider);

    // Legacy settings are needed only to seed a profile when none exists yet.
    // Watching SettingsState here rebuilds this AsyncNotifier after every
    // settings change. The previous late-final repository assignment then ran
    // a second time on Web and raised LateInitializationError.
    final legacySettings = ref.read(settingsProvider);
    return repository.getOrMigrate(legacySettings);
  }

  Future<void> updateProfile(UserExperienceProfile profile) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final previousFaith=state.value?.faithEnabled;
    await _repository.saveProfile(profile);
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    if (!ref.mounted) return;
    state = AsyncValue.data(profile);
    if(previousFaith!=profile.faithEnabled&&Hive.isBoxOpen(HiveBoxes.habitTasks)){
      final tasks=ref.read(habitTasksProvider);
      final active=ref.read(habitStudyTimerProvider);
      if(!profile.faithEnabled&&active!=null&&tasks.tasks.any((t)=>t.id==active.taskId&&t.faithSpecific)){try{await ref.read(habitStudyTimerProvider.notifier).pause();}catch(_){}}
      await ref.read(habitTasksProvider.notifier).reconcileAllReminders(faithEnabled:profile.faithEnabled);
    }
  }

  /// Single editor save. Merge only changed editor-owned fields; do not
  /// overwrite settings, eligibility or concurrent unrelated updates.
  Future<UserExperienceProfile> saveProfileEdit({required UserExperienceProfile original,
      required UserExperienceProfile draft, bool? showDailyVerse}) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final current = state.value ?? await future;
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    final updated = ProfileEditPolicy.merge(original: original, draft: draft,
        current: current, now: DateTime.now());
    final changedFaith = current.faithEnabled != updated.faithEnabled;
    if (changedFaith && !updated.faithEnabled) {
      final settings = ref.read(settingsProvider.notifier);
      await settings.setDailyVerseNotifications(false);
    }
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    await updateProfile(updated);
    // The master Faith opt-in gates rendering, but never erases the user's
    // independent Home preference. Explicit editor changes are persisted.
    if (showDailyVerse != null) {
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      await ref.read(settingsProvider.notifier).persistProfileDailyVerseVisibility(showDailyVerse);
    }
    return updated;
  }

  Future<UserExperienceProfile> setOptionalDemographicConsent(bool enabled) async {
    final current = state.value ?? await future;
    return saveProfileEdit(original: current,
      draft: ProfileEditPolicy.withDemographicConsent(current, enabled, DateTime.now()));
  }

  Future<void> setFaithPreference(FaithContentPreference preference) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final current = state.value;
    if (current == null) return;
    if (preference != FaithContentPreference.enabled) {
      await ref
          .read(settingsProvider.notifier)
          .setDailyVerseNotifications(false);
    }
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    await updateProfile(current.copyWith(faithPreference: preference));
  }

  Future<void> setCapabilities(Set<UserCapability> capabilities) async {
    final current = state.value;
    if (current == null) return;
    final safeCapabilities = capabilities.isEmpty
        ? const <UserCapability>{UserCapability.athlete}
        : capabilities;
    await updateProfile(current.copyWith(capabilities: safeCapabilities));
  }

  Future<void> setHabitsEnabled(bool enabled) async {
    final current = state.value;
    if (current == null) return;
    await updateProfile(current.copyWith(habitsEnabled: enabled));
  }
}
