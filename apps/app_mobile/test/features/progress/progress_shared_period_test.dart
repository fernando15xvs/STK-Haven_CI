import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/core/theme/app_palette.dart';
import 'package:core/domain/models/body_measurement.dart';
import 'package:core/features/progress/application/body_measurement_provider.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:gym_tracker/features/progress/presentation/pages/progress_page.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/compact_progress_period_selector.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart';
import 'package:gym_tracker/features/progress/presentation/pages/progress_intelligence_page.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Exercises extends ExerciseListNotifier {
  @override
  List<Exercise> build() => [
        Exercise(
          id: 'recent',
          name: 'Prensa reciente',
          muscleGroup: 'Piernas',
        ),
        Exercise(
          id: 'older',
          name: 'Remo antiguo',
          muscleGroup: 'Espalda',
        ),
      ];
}

class _History extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build() {
    final now = DateTime.now();
    return [
      for (final item in [(id: 'recent', age: 3), (id: 'older', age: 45)])
        WorkoutSession(
          id: 'session-${item.id}',
          routineNameSnapshot: 'Rutina',
          startedAt: now.subtract(Duration(days: item.age)),
          finishedAt: now.subtract(Duration(days: item.age)).add(
                const Duration(minutes: 35),
              ),
          durationSeconds: 2100,
          exercises: [
            WorkoutExercise(
              exerciseId: item.id,
              exerciseNameSnapshot: item.id,
              muscleGroupSnapshot: 'Registrado',
              sets: const [
                WorkoutSet(
                  weight: 20,
                  reps: 8,
                  completed: true,
                  setType: WorkoutSetType.working,
                ),
              ],
            ),
          ],
        ),
    ];
  }
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => const SettingsState();
}

class _Measurements extends BodyMeasurementNotifier {
  @override
  List<BodyMeasurement> build() => [
    BodyMeasurement(id: 'partial', date: DateTime.now().subtract(const Duration(days: 2)), heightCm: 178),
  ];
}

void main() {
  setUpAll(() async => initializeDateFormatting('es'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final mode in ['light', 'dark', 'oled']) {
    testWidgets('root tabs keep directory search and isolate analytical period / $mode', (tester) async {
      tester.view.physicalSize = const Size(390, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final brightness = mode == 'light' ? Brightness.light : Brightness.dark;
      final theme = AppearanceTheme.build(
        AppearanceSettings(accent: AppAccent.emerald, oledBlack: mode == 'oled'),
        brightness,
      );
      await tester.pumpWidget(ProviderScope(overrides: [
        exerciseListProvider.overrideWith(_Exercises.new),
        workoutHistoryProvider.overrideWith(_History.new),
        settingsProvider.overrideWith(_Settings.new),
        bodyMeasurementProvider.overrideWith(_Measurements.new),
        progressMetricsProvider.overrideWith((ref) => calculateDashboardMetrics(
          ref.watch(workoutHistoryProvider),
          filter: ref.watch(timeFilterProvider),
          now: ref.watch(progressObservationClockProvider),
        )),
      ], child: MaterialApp(theme: theme, home: const ProgressPage())));
      await tester.pumpAndSettle();
      final scope = ProviderScope.containerOf(tester.element(find.byType(ProgressPage)));
      final tabs = find.byType(TabBar);
      Future<void> open(String name) async {
        final tab = find.descendant(of: tabs, matching: find.text(name));
        await tester.ensureVisible(tab);
        await tester.pumpAndSettle();
        await tester.tap(tab);
        await tester.pumpAndSettle();
      }
      expect(find.byType(CompactProgressPeriodSelector).hitTestable(), findsOneWidget);
      scope.read(timeFilterProvider.notifier).setFilter(TimeFilter.week);
      await tester.pumpAndSettle();
      await open('Ejercicios');
      final search = find.descendant(
        of: find.byKey(const ValueKey('progress_exercises_search')),
        matching: find.byType(TextField),
      );
      expect(search.hitTestable(), findsOneWidget);
      await tester.enterText(search, 'Remo');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('progress_exercise_older')).hitTestable(), findsOneWidget);
      expect(find.byType(CompactProgressPeriodSelector).hitTestable(), findsNothing);
      await open('Músculos');
      expect(find.byType(CompactProgressPeriodSelector).hitTestable(), findsOneWidget);
      expect(scope.read(timeFilterProvider), TimeFilter.week);
      await open('Medidas');
      expect(find.byType(CompactProgressPeriodSelector).hitTestable(), findsNothing);
      final viewSwitch = find.byKey(const Key('measurement_view_switch'));
      await tester.ensureVisible(viewSwitch);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: viewSwitch, matching: find.text('Espalda')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('silhouette_back')), findsOneWidget);
      await open('Ejercicios');
      expect(tester.widget<TextField>(search).controller!.text, 'Remo');
      expect(find.byKey(const ValueKey('progress_exercise_older')).hitTestable(), findsOneWidget);
      await open('Medidas');
      expect(find.byKey(const Key('silhouette_back')), findsOneWidget);
      expect(scope.read(timeFilterProvider), TimeFilter.week);
      expect(tester.takeException(), isNull);
    });
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('Ejercicios lists all history regardless of shared period at 320px',
        (tester) async {
      tester.view.physicalSize = const Size(320, 790);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final colors = AppColors.from(
        const AppearanceSettings(), brightness);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            exerciseListProvider.overrideWith(_Exercises.new),
            workoutHistoryProvider.overrideWith(_History.new),
            settingsProvider.overrideWith(_Settings.new),
          ],
          child: MaterialApp(
            theme: ThemeData(brightness: brightness, extensions: [colors]),
            home: const Scaffold(
              body: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(1.6)),
                child: ProgressExercisesPanel(useSharedPeriod: true),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('progress_shared_period')), findsNothing);
      expect(find.byType(AppSelectMenu<ProgressPeriod>), findsNothing);
      expect(find.text('Prensa reciente'), findsOneWidget);
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(ProgressExercisesPanel)));
      scope.read(timeFilterProvider.notifier).setFilter(TimeFilter.week);
      await tester.pumpAndSettle();
      expect(scope.read(timeFilterProvider), TimeFilter.week);
      await tester.scrollUntilVisible(
        find.text('Remo antiguo'), 130,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ).first,
      );
      expect(find.text('Remo antiguo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('focused exercise still uses its own Todo selector',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          exerciseListProvider.overrideWith(_Exercises.new),
          workoutHistoryProvider.overrideWith(_History.new),
          settingsProvider.overrideWith(_Settings.new),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: ProgressExercisesPanel(initialExerciseId: 'older'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppSelectMenu<ProgressPeriod>), findsOneWidget);
    expect(find.text('Remo antiguo'), findsOneWidget);
    expect(find.text('Prensa reciente'), findsNothing);
    expect(find.byKey(const ValueKey('progress_shared_period')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
