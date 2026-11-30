import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main(){
  test('Bienestar contains both histories independent of numeric access',(){
    final page=File('lib/features/nutrition/presentation/pages/nutrition_intelligence_page.dart').readAsStringSync();
    final links=File('lib/features/nutrition/presentation/widgets/nutrition_overview_sections.dart').readAsStringSync();
    final home=File('lib/features/home/presentation/pages/dashboard_page.dart').readAsStringSync();
    final menu=File('lib/features/home/presentation/pages/home_screen.dart').readAsStringSync();
    expect(page,contains(" 'Bienestar'),"));
    expect(page,contains('const WellbeingRecoveryLinks()'));
    final block=links.substring(links.indexOf('class WellbeingRecoveryLinks'),links.indexOf('class NutritionWellnessOverview'));
    expect(block,contains('const RecoveryHistoryPage()'));
    expect(block,contains('showSleepHistoryPage(context)'));
    expect(block,isNot(contains('adultAuthorized')));
    expect(home,contains("label:const Text('Bienestar')"));
    expect(menu,contains("label: 'Bienestar'"));
    expect(home,contains('HomeDashboardSessionPolicy.isRecentNews('));
  });
  test('Home uses bottle preference, undo identity and missing step state',(){
    final water=File('lib/features/home/presentation/widgets/hydration_widget.dart').readAsStringSync();
    final steps=File('lib/features/home/presentation/widgets/daily_steps_widget.dart').readAsStringSync();
    final action=File('lib/features/home/presentation/widgets/hydration_record_action.dart').readAsStringSync();
    expect(water,contains('_addWater(preferences.bottleMl)'));
    expect(water,contains('undoHydration(ref,date,id)'));
    expect(action,contains('undoLast(date,id)'));
    expect(steps,contains('state.hasReading'));
    expect(steps,contains("hasReading?format.format(state.steps):'—'"));
    expect(steps,contains('Última lectura guardada'));
  });
}
