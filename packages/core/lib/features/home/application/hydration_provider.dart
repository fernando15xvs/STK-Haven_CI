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

  Future<void> addWater(int amountMl, {bool duringWorkout = false, String? registrationId}) async {
    await _mutate(_getTodayString(),(previous)=>previous.register(amountMl,duringWorkout:duringWorkout,registrationId:registrationId));
  }

  Future<bool> undoLast(String date,String id) =>
    _mutate(date,(previous)=>date==_getTodayString()?previous.undoLast(id):previous);

  Future<bool> _mutate(String date,HydrationState Function(HydrationState) change) {
    final repository = _repository;
    final task = _pending.then((_) async {
      if(!ref.mounted||!identical(_repository,repository))return false;
      final previous = repository.getHydrationForDate(date);
      final updated = change(previous);
      if (identical(updated, previous)) return false;
      await repository.saveHydration(updated);
      if (ref.mounted && _getTodayString() == date && identical(_repository, repository)) state = updated;
      return true;
    });
    _pending = task.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return task;
  }
}

final hydrationProvider = NotifierProvider<HydrationNotifier, HydrationState>(
  HydrationNotifier.new,
);
