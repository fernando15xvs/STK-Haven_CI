import 'package:riverpod/riverpod.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';

/// Ephemeral context only; never stores a medical restriction or weight.
typedef HydrationDayContext = ({String day, bool prolonged, bool hot, bool sweat});
class HydrationDayContextNotifier extends Notifier<HydrationDayContext> {
  @override
  HydrationDayContext build() => (day: SleepDiary.dayKey(DateTime.now()), prolonged: false, hot: false, sweat: false);

  void apply({required bool prolonged, required bool hot, required bool sweat}) {
    state = (day: SleepDiary.dayKey(DateTime.now()), prolonged: prolonged, hot: hot, sweat: sweat);
  }
}
final hydrationDayContextProvider = NotifierProvider<HydrationDayContextNotifier, HydrationDayContext>(HydrationDayContextNotifier.new);

/// An observational sweat-loss estimate, not a drinking target. The user
/// enters measurements from the same session; these never modify Medidas.
abstract final class SweatLossReference {
  static double? litersPerHour({required double beforeKg, required double afterKg,
      required double consumedMl, required double urineMl, required int minutes}) {
    if (![beforeKg, afterKg, consumedMl, urineMl].every((v) => v.isFinite) ||
        beforeKg < 35 || beforeKg > 300 || afterKg < 35 || afterKg > 300 ||
        consumedMl < 0 || consumedMl > 10000 || urineMl < 0 || urineMl > 5000 ||
        minutes < 30 || minutes > 360) return null;
    final loss = beforeKg - afterKg + (consumedMl - urineMl) / 1000;
    final rate = loss * 60 / minutes;
    return rate >= 0 && rate <= 4 ? rate : null;
  }
}
