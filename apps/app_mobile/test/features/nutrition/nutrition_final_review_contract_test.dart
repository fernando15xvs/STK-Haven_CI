import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main(){
  test('nutrition review is read-only, uses shared data, and keeps numeric access',(){
    final page=File('lib/features/nutrition/presentation/pages/nutrition_intelligence_page.dart').readAsStringSync();
    final overview=File('lib/features/nutrition/presentation/widgets/nutrition_overview_sections.dart').readAsStringSync();
    final policy=File('../../packages/core/lib/features/nutrition/application/nutrition_review_policy.dart').readAsStringSync();
    expect(page,contains('_showMobileReview && hasAdultAccess'));
    expect(page,contains('const ProgressIntelligencePage()'));
    expect(page,contains('showRecoveryHistorySheet(context'));
    expect(overview,contains('NutritionReview.evaluate('));
    expect(overview,contains('if(!authorized)return const SizedBox.shrink();'));
    expect(overview,isNot(contains('FitnessFormatter.formatMeasuredWeight(')));
    expect(overview,isNot(contains('Sueño registrado:')));
    expect(policy,contains('NutritionDailyContext.weightReview('));
    expect(policy,contains('AdultActivitySuggestionPolicy.suggest('));
    expect(policy,isNot(contains('.save(')));
  });
  test('shared keyboard and bounded diary list are integrated',(){
    final page=File('lib/features/nutrition/presentation/pages/nutrition_intelligence_page.dart').readAsStringSync();
    final editor=File('lib/features/nutrition/presentation/widgets/manual_meal_editor.dart').readAsStringSync();
    final sweat=File('lib/features/nutrition/presentation/widgets/sweat_loss_reference.dart').readAsStringSync();
    final diary=File('lib/features/nutrition/presentation/pages/nutrition_history_presentation.dart').readAsStringSync();
    expect(page,contains('KeyboardFieldNavigation(useActiveGroup:true,androidFallback:true)'));
    expect(editor,contains('KeyboardFieldGroup('));
    expect(editor,contains('KeyboardFieldNavigation.next('));
    expect(sweat,contains('KeyboardFieldNavigation(fields:nodes,androidFallback:true)'));
    expect(diary,contains('rows.take(_diaryVisibleCount)'));
    expect(diary,contains('Mostrar más registros'));
  });
  test('a late settings sheet checks original session and rechecks numeric permission',(){
    final settings=File('lib/features/nutrition/presentation/widgets/nutrition_wellness_settings.dart').readAsStringSync();
    final before=settings.indexOf('hasVerifiedAccess()');
    final write=settings.indexOf('hydrationPreferencesProvider.notifier).configure(');
    expect(before,greaterThanOrEqualTo(0));
    expect(write,greaterThan(before));
    expect(settings,contains('sessionIsCurrent'));
    expect(settings,contains('selectedNewReference&&usesReference'));
  });
}
