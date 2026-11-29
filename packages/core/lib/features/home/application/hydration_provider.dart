import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/hydration_state.dart';
import 'package:core/features/home/data/hydration_repository.dart';

final hydrationRepositoryProvider = Provider<HydrationRepository>((ref) {
  final box = Hive.box(HiveBoxes.hydration);
  return HydrationRepository(box);
});

class HydrationNotifier extends Notifier<HydrationState> {
  HydrationRepository get _repository => ref.read(hydrationRepositoryProvider);
  Future<void> _pending = Future<void>.value();

  @override
  HydrationState build() {
    ref.watch(hydrationRepositoryProvider);
    return _repository.getHydrationForDate(_getTodayString());
  }

  static String _getTodayString() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  void checkDateAndRefresh() {
    final today = _getTodayString();
    if (state.dateString != today) {
      state = _repository.getHydrationForDate(today);
    }
  }

  Future<void> addWater(int amountMl, {bool duringWorkout = false, String? registrationId}) {
    final date = _getTodayString();
    final repository = _repository;
    final task = _pending.then((_) async {
      final previous = repository.getHydrationForDate(date);
      final updated = previous.register(amountMl, duringWorkout: duringWorkout, registrationId: registrationId);
      if (identical(updated, previous)) return;
      await repository.saveHydration(updated);
      if (ref.mounted && _getTodayString() == date && identical(_repository, repository)) state = updated;
    });
    _pending = task.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return task;
  }
}

final hydrationProvider = NotifierProvider<HydrationNotifier, HydrationState>(
  HydrationNotifier.new,
);
