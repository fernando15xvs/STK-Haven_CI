import 'package:core/domain/models/habit_task.dart';
import 'package:core/features/habits/application/focus_timer_notification_service.dart';
import 'package:core/features/habits/application/habit_integrity_policy.dart';
import 'package:core/features/habits/application/habit_task_notification_service.dart';
import 'package:core/features/habits/data/habit_task_repository.dart';

/// Rebuild only the habit and study timer alerts from committed local state.
/// No permissions are requested and no persisted preference is modified.
abstract final class HabitNotificationReconciliation {
  static Future<void> reconcile(
    HabitTaskRepository repository, {
    required bool faithEnabled,
    Set<String> previousTaskIds = const {},
    bool committedRestore = false,
  }) async {
    // Start both queues synchronously so neither can capture a new epoch
    // partway through an asynchronous reconciliation.
    await Future.wait<void>([
      HabitTaskNotificationService.reconcile(
        previousTaskIds: previousTaskIds,
        committedRestore: committedRestore,
        readTaskIds: () => repository.getTasks(includeArchived: true)
            .where((task) => task.source != HabitTaskSource.coach)
            .map((task) => task.id).toSet(),
        readScheduled: () {
          final now = DateTime.now();
          final scheduled = <HabitTask, DateTime>{};
          for (final task in repository.getTasks(includeArchived: true)) {
            if (task.source == HabitTaskSource.coach ||
                task.archived || !task.reminderEnabled ||
                (task.faithSpecific && !faithEnabled)) continue;
            final from = HabitIntegrityPolicy.nextReminderDate(
              task, repository.getCompletions(taskId: task.id), now,
            );
            if (from != null) scheduled[task] = from;
          }
          return scheduled;
        },
      ),
      FocusTimerNotificationService.reconcile(() {
        final timer = repository.getActiveStudyTimer();
        if (timer == null || !timer.notifyOnEnd || !timer.isRunning) return null;
        final now = DateTime.now();
        final remaining = timer.remainingSecondsAt(now);
        return remaining > 0 ? now.add(Duration(seconds: remaining)) : null;
      }, committedRestore: committedRestore),
    ]);
  }
}
