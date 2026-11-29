import 'package:core/domain/models/nutrition_history_entry.dart';
import 'food_vision_daily_summary.dart';

/// A view over the existing account history, not a second ledger.
abstract final class NutritionFoodDiary {
  static List<NutritionHistoryEntry> mealsForDay(Iterable<NutritionHistoryEntry> entries,DateTime day,{required DateTime now}) {
    final local=day.toLocal();
    final seen=<String>{};
    final rows=entries.where((e){
      final at=e.consumedAt?.toLocal();
      return at!=null&&!at.isAfter(now)&&at.year==local.year&&at.month==local.month&&at.day==local.day&&
        e.id.trim().isNotEmpty&&seen.add(e.id);
    }).toList()..sort((a,b)=>a.consumedAt!.compareTo(b.consumedAt!));
    return rows;
  }
  static FoodVisionDailySummary numericSummary(Iterable<NutritionHistoryEntry> entries,DateTime day,{required DateTime now,required bool adultAuthorized}) {
    final local=day.toLocal();
    final end=DateTime(local.year,local.month,local.day+1).subtract(const Duration(microseconds:1));
    return FoodVisionDailySummary.forDay(mealsForDay(entries,day,now:now),end.isAfter(now)?now:end,adultAuthorized:adultAuthorized);
  }
}
