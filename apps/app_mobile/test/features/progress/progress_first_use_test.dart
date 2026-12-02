import 'package:core/domain/models/body_measurement.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/progress/application/body_measurement_provider.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'package:gym_tracker/features/progress/presentation/pages/progress_page.dart';
import 'package:gym_tracker/features/progress/presentation/pages/body_measurement_page.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/volume_chart.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _History extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build()=>const [];
}
class _Exercises extends ExerciseListNotifier {
  @override
  List<Exercise> build()=>const [];
}
class _Settings extends SettingsNotifier {
  @override
  SettingsState build()=>const SettingsState();
}
class _PartialMeasurements extends BodyMeasurementNotifier {
  @override
  List<BodyMeasurement> build()=>[BodyMeasurement(id:'onboarding',date:DateTime.now().subtract(const Duration(days:1)),weightKg:85,heightCm:175)];
}
class _Measurements extends BodyMeasurementNotifier {
  @override
  List<BodyMeasurement> build()=>const [];
}

void main(){
  setUpAll(()=>initializeDateFormatting('es'));
  setUp(()=>SharedPreferences.setMockInitialValues({}));
  test('display dates stay Spanish independently of Material locale',(){
    final date=DateTime(2026,12,1);
    expect(AppDateText.monthYear(date),'diciembre 2026');
    expect(AppDateText.medium(date),'martes, 1 dic');
    expect(AppDateText.full(date),'martes, 1 de diciembre de 2026');
    final september=DateTime(2026,9,2);
    expect(AppDateText.short(september),'2 sept');
    expect(AppDateText.medium(september),'miércoles, 2 sept');
    expect(AppDateText.shortMonths[8],'sept');
  });
  testWidgets('onboarding weight and height are not replaced by a blank state',(tester)async{
    await tester.pumpWidget(ProviderScope(overrides:[
      settingsProvider.overrideWith(_Settings.new),
      bodyMeasurementProvider.overrideWith(_PartialMeasurements.new),
    ],child:const MaterialApp(home:BodyMeasurementPage())));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('progress_measurements_empty')),findsNothing);
    await tester.scrollUntilVisible(find.byKey(const Key('summary_weight')),150);
    expect(find.text('85,0 kg'),findsOneWidget);
    expect(find.text('175,0 cm'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  for(final brightness in [Brightness.light,Brightness.dark]){
    testWidgets('four first-use tabs share one state at 320px ${brightness.name}',(tester)async{
      tester.view.physicalSize=const Size(320,850);
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var opens=0;
      await tester.pumpWidget(ProviderScope(overrides:[
        workoutHistoryProvider.overrideWith(_History.new),
        exerciseListProvider.overrideWith(_Exercises.new),
        settingsProvider.overrideWith(_Settings.new),
        bodyMeasurementProvider.overrideWith(_Measurements.new),
        progressMetricsProvider.overrideWith((ref)=>calculateDashboardMetrics(const [],filter:TimeFilter.month,now:DateTime(2026,12,1))),
      ],child:MaterialApp(theme:ThemeData(brightness:brightness),home:ProgressPage(onOpenTraining:()=>opens++))));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('progress_summary_empty')),findsOneWidget);
      expect(find.byType(VolumeChart),findsNothing);
      await tester.tap(find.text('Ir a Entrenar'));
      expect(opens,1);
      for(final pair in [('Ejercicios','progress_exercises_empty'),('Músculos','progress_muscles_empty'),('Medidas','progress_measurements_empty')]){
        await tester.ensureVisible(find.text(pair.$1));
        await tester.pumpAndSettle();
        await tester.tap(find.text(pair.$1));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(pair.$2)),findsOneWidget);
        expect(find.byType(AppEmptyState),findsOneWidget);
        expect(tester.takeException(),isNull);
      }
      expect(find.byKey(const Key('measurement_add_button')),findsOneWidget);
    });
  }
}
