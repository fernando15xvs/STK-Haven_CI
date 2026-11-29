import 'dart:io';
import 'package:core/domain/models/nutrition_history_entry.dart';
import 'package:core/features/nutrition/application/manual_meal_catalog.dart';
import 'package:core/features/nutrition/application/nutrition_food_diary.dart';
import 'package:core/features/nutrition/data/nutrition_history_repository.dart';
import 'package:hive/hive.dart';
import 'package:test/test.dart';

void main(){
  final now=DateTime(2026,11,29,18);
  final day=DateTime(2026,11,28);
  final rice=ManualMealCatalog.foods.first;
  NutritionHistoryEntry entry(String id,{DateTime? consumed,bool numeric=true,bool favorite=false})=>
    NutritionHistoryEntry(id:id,source:NutritionEntrySource.manual,analyzedAt:now,dishHint:'',
      isFavorite:favorite,consumedAt:consumed,estimate:ManualMealCatalog.meal('Comida',
        [ManualMealCatalog.item(rice,100,adultAuthorized:numeric)],adultAuthorized:numeric));
  test('diary shares original IDs and groups by consumption date, not analysis date',(){
    final a=entry('a',consumed:DateTime(2026,11,28,12));
    final rows=[a,a,entry('b',consumed:DateTime(2026,11,28,13),numeric:false),
      entry('c',consumed:DateTime(2026,11,29,19)),entry('d')];
    expect(NutritionFoodDiary.mealsForDay(rows,day,now:now).map((e)=>e.id),['a','b']);
    final totals=NutritionFoodDiary.numericSummary(rows,day,now:now,adultAuthorized:true);
    expect(totals.confirmedCount,1);
    expect(totals.energy!.low,115);
    expect(NutritionFoodDiary.numericSummary(rows,day,now:now,adultAuthorized:false).energy,isNull);
    expect(NutritionHistoryEntry.fromJson(a.toJson()).source,NutritionEntrySource.manual);
    expect(NutritionHistoryEntry.fromJson(a.toJson()..remove('source')).source,NutritionEntrySource.photo);
  });
  test('retention never deletes confirmed meals or favorites and account isolation remains',()async{
    final dir=await Directory.systemTemp.createTemp('stk_diary');
    Hive.init(dir.path);
    final box=await Hive.openBox<dynamic>('diary');
    try{
      final a=NutritionHistoryRepository(box,ownerId:'a');
      final b=NutritionHistoryRepository(box,ownerId:'b');
      await a.save(entry('confirmed',consumed:day));
      await a.save(entry('favorite',favorite:true));
      for(var i=0;i<101;i++)await a.save(entry('draft_$i'));
      expect(a.getEntries().length,102);
      expect(a.getEntries().any((e)=>e.id=='confirmed'),isTrue);
      expect(a.getEntries().any((e)=>e.id=='favorite'),isTrue);
      expect(b.getEntries(),isEmpty);
      await a.setConsumption('confirmed',day,fraction:0.5);
      final saved=a.getEntries().firstWhere((e)=>e.id=='confirmed');
      expect(saved.source,NutritionEntrySource.manual);
      expect(saved.consumedFraction,0.5);
      expect(a.getEntries().where((e)=>e.id=='confirmed').length,1);
    }finally{await Hive.close();await dir.delete(recursive:true);}
  });
}
