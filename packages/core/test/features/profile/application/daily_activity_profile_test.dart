import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/features/profile/application/profile_edit_policy.dart';
import 'package:test/test.dart';

void main() {
  test('daily activity is optional in legacy profiles and round trips', () {
    final legacy = UserExperienceProfile.fromJson({'onboardingVersion': 3});
    expect(legacy.dailyActivityLevel, isNull);
    final updated = legacy.copyWith(dailyActivityLevel: DailyActivityLevel.light);
    expect(UserExperienceProfile.fromJson(updated.toJson()).dailyActivityLevel, DailyActivityLevel.light);
    expect(updated.copyWith(clearDailyActivityLevel: true).dailyActivityLevel, isNull);
  });
  test('profile editor merges activity without discarding concurrent unrelated data', () {
    const original = UserExperienceProfile(displayName: 'A');
    final draft = original.copyWith(dailyActivityLevel: DailyActivityLevel.high);
    final merged = ProfileEditPolicy.merge(original: original, draft: draft,
      current: original.copyWith(habitsEnabled: true), now: DateTime(2026, 11, 29));
    expect(merged.dailyActivityLevel, DailyActivityLevel.high);
    expect(merged.habitsEnabled, isTrue);
  });
}
