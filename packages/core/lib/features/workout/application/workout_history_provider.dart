import 'dart:async';
import 'package:riverpod/riverpod.dart';
import 'package:core/core/services/backup_service.dart';
import 'package:core/features/profile/application/gamification_provider.dart';
import 'package:core/features/coach/application/coach_progress_provider.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:hive/hive.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/database/hive/models/hive_workout_session.dart';
import 'package:core/features/workout/data/workout_repository.dart';
import 'package:core/domain/models/workout_session.dart';

final workoutRepositoryProvider = Provider<WorkoutRepository>((ref) {
  final box = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
  return WorkoutRepository(box);
});

final workoutHistoryProvider = NotifierProvider<WorkoutHistoryNotifier, List<WorkoutSession>>(
  WorkoutHistoryNotifier.new,
);

class WorkoutHistoryNotifier extends Notifier<List<WorkoutSession>> {
  @override
  List<WorkoutSession> build() {
    final sub = Hive.box<HiveWorkoutSession>(HiveBoxes.history).watch().listen((_) {
      state = _fetch();
    });
    ref.onDispose(sub.cancel);
    return _fetch();
  }

  void refresh() => state = _fetch();

  Future<WorkoutSession> correctTiming(WorkoutSession expected,DateTime start,int minutes) async {
    if(BackupService.isRestoreInProgress)throw StateError('Hay una restauración en curso.');
    final saved=await WorkoutTimingJournal.correct(expected,start,minutes,DateTime.now());
    if(!ref.mounted)return saved;
    refresh();
    ref.read(trainingProgramListProvider.notifier).refresh();
    ref.invalidate(nextProgramSessionProvider);
    try{
      await ref.read(gamificationProvider.notifier).reconcileCorrectedHistory();
    }catch(_){/* Date correction committed; do not replay XP. */}
    if(ref.mounted){
      try{unawaited(ref.read(coachProgressProvider.notifier).syncOwnProgress(state,silent:true));}
      catch(_){/* Optional sharing must not invalidate the local save. */}
    }
    return saved;
  }

  List<WorkoutSession> _fetch() {
    final sessions = ref.read(workoutRepositoryProvider).getAllSessions();
    sessions.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return sessions;
  }
}

/// Same authoritative Hive history, separate view; no extra data store.
final cardioHistoryProvider = StreamProvider<List<WorkoutSession>>((ref) {
  final box = Hive.box<HiveWorkoutSession>(HiveBoxes.history);
  final repository = ref.watch(workoutRepositoryProvider);
  final controller = StreamController<List<WorkoutSession>>();
  void publish() {
    try {
      controller.add(repository.getCardioSessions()
        ..sort((a, b) => b.finishedAt.compareTo(a.finishedAt)));
    } catch (error, stack) {
      controller.addError(error, stack);
    }
  }
  final sub = box.watch().listen((_) => publish(), onError: controller.addError);
  ref.onDispose(() {
    unawaited(sub.cancel());
    unawaited(controller.close());
  });
  publish();
  return controller.stream;
});
