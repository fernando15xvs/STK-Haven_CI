import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main(){
  test('Home and both workout views use the same persisted hydration action',(){
    final home=File('lib/features/home/presentation/widgets/hydration_widget.dart').readAsStringSync();
    final workout=File('lib/features/workout/presentation/active_workout_page_content.dart').readAsStringSync();
    final action=File('lib/features/home/presentation/widgets/hydration_record_action.dart').readAsStringSync();
    final settings=File('lib/features/nutrition/presentation/widgets/nutrition_wellness_settings.dart').readAsStringSync();
    expect(home,contains('recordHydration(ref, ml)'));
    expect(workout,contains('recordHydration(ref, ml, duringWorkout: true)'));
    expect(workout.split("value: 'water'").length-1,1);
    expect(action,contains('registrationId: const Uuid().v4()'));
    expect(action.indexOf('await notifier.addWater('),lessThan(action.indexOf('await HydrationReminderService.syncNextReminder(')));
    expect(settings,contains('WellnessReferencePolicy.hydrationMl('));
    expect(settings,contains('WellnessReferencePolicy.steps('));
    expect(settings,contains('usesStkReference:usesReference'));
  });
}
