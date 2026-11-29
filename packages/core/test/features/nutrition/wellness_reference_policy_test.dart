import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/features/nutrition/application/wellness_reference_policy.dart';
import 'package:core/features/nutrition/application/hydration_day_context.dart';
import 'package:core/features/nutrition/application/stk_age_aware_nutrition_plans.dart';
import 'package:test/test.dart';

void main() {
  int? water(double weight, {int age=22,bool authorized=true,bool restriction=false}) =>
    WellnessReferencePolicy.hydrationMl(age:age,weightKg:weight,adultAuthorized:authorized,fluidRestriction:restriction);
  test('water is a rounded opt-in estimate with explicit bounds and age gates', () {
    expect(water(85),2600);
    expect(water(80),2400);
    expect(water(85,restriction:true),isNull);
    expect(water(85,age:17),isNull);
    expect(water(85,authorized:false),isNull);
    expect(water(85,age:65),isNull);
    expect(water(150),isNull);
    expect(water(double.nan),isNull);
  });
  int? steps(List<int> values, {int age=22,bool low=false,DailyActivityLevel? activity=DailyActivityLevel.mostlySeated}) =>
    WellnessReferencePolicy.steps(age:age,adultAuthorized:true,recordedSteps:values,dailyActivity:activity,lowRecovery:low);
  test('recorded baseline wins and missing days do not count as zero', () {
    expect(steps([]),3000);
    expect(steps([],activity:null),isNull);
    expect(steps([],low:true),isNull);
    expect(steps(List.filled(7,9000)),9000);
    expect(steps(List.filled(7,200)),isNull);
    expect(steps(List.filled(7,9000),age:16),isNull);
    expect(steps(List.filled(7,4000),low:true),4000);
    expect(WellnessReferencePolicy.activityContext(StkNutritionIntent.deficit,lowRecovery:false),contains('no uses pasos para compensar'));
  });
  test('observed sweat rate is not a target and uses the measured session only', () {
    double? rate(double before,double after,double consumed,double urine,int minutes) =>
      SweatLossReference.litersPerHour(beforeKg:before,afterKg:after,consumedMl:consumed,urineMl:urine,minutes:minutes);
    expect(rate(85,84.5,500,0,60),1.0);
    expect(rate(85,85,500,250,60),0.25);
    expect(rate(85,86,0,0,60),isNull);
    expect(rate(85,84.5,500,0,0),isNull);
  });
}
