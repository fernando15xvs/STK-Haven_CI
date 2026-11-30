import 'package:core/core/services/hydration_reminder_service.dart';
import 'package:core/features/home/application/hydration_provider.dart';
import 'package:core/features/home/application/wellness_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

/// Shared action for Home and the active workout. A successful write is
/// never retried just because the optional notification service failed.
Future<void> recordHydration(WidgetRef ref, int ml, {bool duringWorkout = false}) async {
  final context = ref.context;
  final notifier = ref.read(hydrationProvider.notifier);
  await notifier.addWater(ml, duringWorkout: duringWorkout, registrationId: const Uuid().v4());
  if (!context.mounted) return;
  await _syncHydrationReminder(ref);
}

Future<bool> undoHydration(WidgetRef ref,String date,String id) async {
  final context=ref.context;
  final changed=await ref.read(hydrationProvider.notifier).undoLast(date,id);
  if(changed&&context.mounted)await _syncHydrationReminder(ref);
  return changed;
}

Future<void> _syncHydrationReminder(WidgetRef ref) async {
  final water = ref.read(hydrationProvider);
  final preferences = ref.read(hydrationPreferencesProvider);
  try {
    await HydrationReminderService.syncNextReminder(enabled: preferences.reminderEnabled,
      currentMl: water.waterMl, targetMl: preferences.targetMl, reminderHour: preferences.reminderHour);
  } catch (_) {
    // Intake is already saved. Do not encourage a second registration.
  }
}
