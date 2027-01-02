import 'package:gym_tracker/core/theme/app_palette.dart';
import 'package:core/domain/models/appearance_settings.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/progress/application/calendar_heatmap_calculator.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/components/metric_tile.dart';
import 'package:gym_tracker/features/progress/presentation/pages/progress_page.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/calendar_heatmap_card.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/progress_consistency_metrics.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/progress_insights_panel.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/progress_volume_headline.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/volume_chart.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _History extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build() => const [];
}

class _RecordedHistory extends WorkoutHistoryNotifier {
  _RecordedHistory(this.record);
  final WorkoutSession record;

  @override
  List<WorkoutSession> build() => [record];
}

class _Exercises extends ExerciseListNotifier {
  @override
  List<Exercise> build() => const [];
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => const SettingsState();
}

DashboardMetrics _demoMetrics() {
  final today = DateTime.now();
  final first = DateTime(today.year, today.month, today.day);
  return DashboardMetrics(
    totalVolume: 15912,
    volumePercentChange: 14.5,
    volumeChartData: [
      VolumeDataPoint(first.subtract(const Duration(days: 12)), 3000),
      VolumeDataPoint(first.subtract(const Duration(days: 2)), 15912),
    ],
    workoutCount: 2,
    totalSets: 7,
    totalDurationSeconds: 9100,
    prCount: 1,
    activeDays: 2,
    workoutsPerWeek: 1.4,
    averageSessionMinutes: 75.8,
    workoutFrequencyPercentChange: 5,
    calendarHeatmap: CalendarHeatmapSnapshot.fromSessions(
      const [],
      startDate: first.subtract(const Duration(days: 29)),
      endDate: first,
    ),
  );
}

void main() {
  setUpAll(() async => initializeDateFormatting('es'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Cardio history remains reachable without strength sessions', (tester) async {
    final observed = DateTime(2026,11,28,12);
    await tester.pumpWidget(ProviderScope(overrides: [
      progressObservationClockProvider.overrideWith((ref) => observed),
      progressMetricsProvider.overrideWith((ref) => calculateDashboardMetrics(
        const [], filter: TimeFilter.month, now: observed)),
      workoutHistoryProvider.overrideWith(_History.new),
      exerciseListProvider.overrideWith(_Exercises.new),
      settingsProvider.overrideWith(_Settings.new),
    ], child: const MaterialApp(home: Scaffold(body: ProgressSummaryTab()))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('progress_summary_empty')), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('progress_open_cardio_history')), 150,
      scrollable: find.byType(Scrollable).first);
    expect(find.text('Historial de cardio'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Resumen does not present missing mass information as zero volume',(tester)async{
    tester.view.physicalSize=const Size(390,850);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final observed=DateTime(2026,11,28,12);
    final machine=EquipmentIdentity.nonMass(EquipmentIdentity.create(
      Exercise(id:'qa-movement',name:'Movimiento QA',muscleGroup:''),
      'Local QA','Equipo QA'),levels:true);
    final record=WorkoutSession(id:'qa-level-record',routineNameSnapshot:'Registro QA',
      gymNameSnapshot:'Local QA',startedAt:observed.subtract(const Duration(minutes:5)),
      finishedAt:observed.subtract(const Duration(minutes:1)),durationSeconds:240,
      exercises:[WorkoutExercise(exerciseId:machine.id,exerciseNameSnapshot:machine.name,
        muscleGroupSnapshot:'',sets:const [
          WorkoutSet(weight:0,reps:2,completed:true,resistanceLabel:'Nivel A'),
        ])]);
    final metrics=calculateDashboardMetrics([record],filter:TimeFilter.month,now:observed);
    expect(metrics.workoutCount,1);
    expect(metrics.hasRecordedMassVolume,isFalse);
    expect(metrics.volumeChartData,isEmpty);
    await tester.pumpWidget(ProviderScope(overrides:[
      progressObservationClockProvider.overrideWith((ref)=>observed),
      progressMetricsProvider.overrideWith((ref)=>calculateDashboardMetrics(
        ref.watch(workoutHistoryProvider),filter:ref.watch(timeFilterProvider),now:observed)),
      workoutHistoryProvider.overrideWith(()=>_RecordedHistory(record)),
      exerciseListProvider.overrideWith(_Exercises.new),
      settingsProvider.overrideWith(_Settings.new),
    ],child:MaterialApp(home:Scaffold(body:const ProgressSummaryTab()))));
    await tester.pumpAndSettle();
    expect(find.text('Volumen registrado'),findsOneWidget);
    expect(find.text('Sin datos de carga registrada'),findsOneWidget);
    expect(find.byType(ProgressVolumeHeadline),findsNothing);
    expect(find.byType(VolumeChart),findsOneWidget);
    expect(find.byKey(const ValueKey('progress_summary_empty')),findsNothing);
    expect(tester.takeException(),isNull);
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('Resumen 320px ${brightness.name} text=$scale has one role per section',
          (tester) async {
        tester.view.physicalSize = const Size(320, 850);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final colors = AppColors.from(
          AppearanceSettings(
            accent: AppAccent.emerald,
            oledBlack: brightness == Brightness.dark,
          ),
          brightness,
        );
        await tester.pumpWidget(ProviderScope(
          overrides: [
            progressMetricsProvider.overrideWith((ref) => _demoMetrics()),
            workoutHistoryProvider.overrideWith(_History.new),
            exerciseListProvider.overrideWith(_Exercises.new),
            settingsProvider.overrideWith(_Settings.new),
          ],
          child: MaterialApp(
            theme: ThemeData(
              brightness: brightness,
              fontFamily: 'Outfit',
              extensions: [colors],
            ),
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  size: const Size(320, 850),
                  textScaler: TextScaler.linear(scale),
                ),
                child: const ProgressSummaryTab(),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull,
            reason: 'initial summary layout must fit 320px');

        // These sections are the only owners of summary overview data.
        // The original chart-screenshot percentages must use Spanish
        // formatting, keep all digits visible and meet text contrast even
        // in OLED mode with accessibility text scaled to 160%.
        expect(find.text('+14,5%'), findsOneWidget);
        final trend = tester.widget<Text>(find.text('+14,5%'));
        expect(trend.style?.fontFamily, isNull, reason: 'Widget text inherits font from Material theme');
        expect(trend.style?.color, colors.textPrimary);
        expect(trend.style?.fontFeatures,
            contains(const FontFeature.tabularFigures()));
        expect(
          AppColors.contrast(trend.style!.color!, colors.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(find.text('+14.5%'), findsNothing);

        expect(find.text('Volumen registrado'), findsOneWidget);
        expect(find.text('Tendencia de volumen'), findsOneWidget);
        expect(find.byType(ProgressVolumeHeadline), findsOneWidget);
        expect(find.byType(VolumeChart), findsOneWidget);
        await tester.scrollUntilVisible(find.byType(ProgressConsistencyMetrics),180,
          scrollable:find.byType(Scrollable).first);
        expect(find.byType(ProgressConsistencyMetrics), findsOneWidget);
        expect(find.text('Consistencia'), findsOneWidget);

        // Summary no longer duplicates History and independent KPI cards.
        expect(find.text('ENTRENAMIENTOS RECIENTES'), findsNothing);
        expect(find.textContaining('ESTE PERIODO ('), findsNothing);
        expect(find.byType(MetricTile), findsNothing);
        expect(find.text('Récords'), findsNothing);

        // Calendar and verifiable observations remain reachable by scrolling.
        await tester.scrollUntilVisible(
          find.byType(CalendarHeatmapCard),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byType(CalendarHeatmapCard), findsOneWidget);
        expect(tester.takeException(), isNull,
            reason: 'calendar section must not overflow at 320px');
        await tester.scrollUntilVisible(
          find.byType(ProgressInsightsPanel),
          180,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byType(ProgressInsightsPanel), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
