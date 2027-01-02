import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/features/exercises/application/custom_exercise_service.dart';
import 'package:gym_tracker/features/progress/presentation/pages/focused_exercise_progress_page.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/progress/application/exercise_progress_sort.dart';
import 'package:gym_tracker/features/progress/presentation/pages/progress_intelligence_page.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _Exercises extends ExerciseListNotifier {
  @override
  List<Exercise> build() => [
    Exercise(id: 'curl', name: 'Curl de bíceps', muscleGroup: 'Bíceps'),
    Exercise(id: 'extensions', name: 'Extensiones', muscleGroup: 'Tríceps'),
  ];
}

final _baseMovement=Exercise(id:'movement',name:'Movimiento',muscleGroup:'Espalda');
final _machineA=EquipmentIdentity.create(_baseMovement,'Local A','A');
final _machineB=EquipmentIdentity.create(_baseMovement,'Local B','B');
class _EquipmentDirectory extends ExerciseListNotifier {
  @override List<Exercise> build()=>[_baseMovement,_machineA,_machineB];
}
class _EquipmentHistory extends WorkoutHistoryNotifier {
  @override List<WorkoutSession> build(){
    final date=DateTime.now().subtract(const Duration(days:4));
    return [
      for(final (i,machine) in [_machineA,_machineB].indexed)
        WorkoutSession(id:'equipment-$i',routineNameSnapshot:'Registro',
          gymNameSnapshot:i==0?'Local A':'Local B',startedAt:date.add(Duration(days:i)),
          finishedAt:date.add(Duration(days:i,minutes:30)),durationSeconds:1800,
          exercises:[WorkoutExercise(exerciseId:machine.id,exerciseNameSnapshot:machine.name,
            muscleGroupSnapshot:'Espalda',sets:[
              WorkoutSet(weight:(i+1).toDouble(),reps:2,completed:true),
            ])]),
    ];
  }
}

class _Aliases extends ExerciseListNotifier {
  @override
  List<Exercise> build()=>[
    Exercise(id:'curl',name:'Prensa A',muscleGroup:'Cuádriceps'),
    Exercise(id:'extensions',name:'Prensa B',muscleGroup:'cuádriceps'),
  ];
}
class _History extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build() {
    final now = DateTime.now().subtract(const Duration(days: 3));
    return [
      WorkoutSession(
        id: 'workout-1',
        routineId: 'arms',
        routineNameSnapshot: 'Brazos',
        startedAt: now,
        finishedAt: now.add(const Duration(minutes: 30)),
        durationSeconds: 1800,
        exercises: [
          for (final id in ['curl', 'extensions'])
            WorkoutExercise(
              exerciseId: id,
              exerciseNameSnapshot: id,
              muscleGroupSnapshot: 'Arms',
              sets: const [
                WorkoutSet(weight: 10, reps: 12, completed: true,
                    setType: WorkoutSetType.warmup),
                WorkoutSet(weight: 20, reps: 8, completed: true,
                    setType: WorkoutSetType.working),
              ],
            ),
        ],
      ),
    ];
  }
}

class _HistoryWithOlderPeak extends _History {
  @override
  List<WorkoutSession> build() => [
    WorkoutSession(
      id: 'historical-peak',
      routineNameSnapshot: 'Brazos',
      startedAt: DateTime.now().subtract(const Duration(days: 60)),
      finishedAt: DateTime.now().subtract(const Duration(days: 60))
          .add(const Duration(minutes: 30)),
      durationSeconds: 1800,
      exercises: [
        WorkoutExercise(
          exerciseId: 'curl',
          exerciseNameSnapshot: 'Curl de bíceps',
          muscleGroupSnapshot: 'Bíceps',
          sets: const [
            WorkoutSet(weight: 60, reps: 8, completed: true),
          ],
        ),
      ],
    ),
    ...super.build(),
  ];
}

class _LongNamedExercises extends ExerciseListNotifier {
  @override
  List<Exercise> build() => [
    Exercise(
      id: 'curl',
      name: 'Curl unilateral de bíceps con mancuerna en banco inclinado — variante personalizada',
      muscleGroup: 'Bíceps',
    ),
  ];
}


class _ThreeDates extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build() {
    final dates = [
      DateTime(2026, 11, 4, 8, 0),
      DateTime(2026, 11, 6, 9, 30),
      DateTime(2026, 11, 9, 10, 15),
    ];
    return [
      for (var i = 0; i < dates.length; i++)
        WorkoutSession(
          id: ['session-first', 'session-middle', 'session-last'][i],
          routineNameSnapshot: i == 1 ? 'Brazos B' : 'Brazos A',
          startedAt: dates[i],
          finishedAt: dates[i].add(const Duration(minutes: 35)),
          durationSeconds: 2100,
          exercises: [
            WorkoutExercise(
              exerciseId: 'curl',
              exerciseNameSnapshot: 'Curl de bíceps',
              muscleGroupSnapshot: 'Bíceps',
              sets: [
                WorkoutSet(
                  weight: [35.0, 60.0, 70.0][i],
                  reps: [4, 3, 8][i],
                  rir: i == 1 ? null : [1, 0, 2][i],
                  completed: true,
                ),
              ],
            ),
          ],
        ),
    ];
  }
}

class _ManyDates extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build() {
    final today = DateTime.now();
    return [
      for (var index = 0; index < 12; index++)
        WorkoutSession(
          id: 'long-$index',
          routineNameSnapshot: 'Rutina extensa',
          startedAt: today.subtract(Duration(days: 13 - index)),
          finishedAt: today.subtract(Duration(days: 13 - index))
              .add(const Duration(minutes: 40)),
          durationSeconds: 2400,
          exercises: [
            WorkoutExercise(
              exerciseId: 'curl',
              exerciseNameSnapshot: 'Curl de bíceps',
              muscleGroupSnapshot: 'Bíceps',
              sets: [
                WorkoutSet(
                  weight: 20.0 + index,
                  reps: 8,
                  rir: 2,
                  completed: true,
                ),
              ],
            ),
          ],
        ),
    ];
  }
}

class _SideHistory extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build()=>[
    for(var i=0;i<3;i++)
      WorkoutSession(id:'side-$i',routineNameSnapshot:'Brazos',
        startedAt:DateTime(2026,11,1+i,9),finishedAt:DateTime(2026,11,1+i,10),
        durationSeconds:3600,exercises:[
          WorkoutExercise(exerciseId:'curl',exerciseNameSnapshot:'Curl de bíceps',
            muscleGroupSnapshot:'Bíceps',unilateral:true,sets:[
              WorkoutSet(weight:20,reps:8,completed:true,leftCompleted:true,rightCompleted:true,
                leftWeight:20,leftReps:8+i,rightWeight:22,rightReps:6+i),
            ]),
        ]),
  ];
}

class _MixedModeHistory extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build(){
    final date=DateTime.now().subtract(const Duration(days:3));
    return [
      for(var i=0;i<2;i++)
        WorkoutSession(id:'mixed-$i',routineNameSnapshot:i==0?'Upper A':'Upper B',
          startedAt:date.add(Duration(days:i)),finishedAt:date.add(Duration(days:i,minutes:30)),
          durationSeconds:1800,exercises:[
            WorkoutExercise(exerciseId:'curl',exerciseNameSnapshot:'Curl de bíceps',
              muscleGroupSnapshot:'Bíceps',unilateral:true,sets:[
                const WorkoutSet(weight:24,reps:8,completed:true,recordingMode:SeriesRecordingMode.bilateral),
                if(i==1)const WorkoutSet(weight:0,reps:0,completed:false,
                  recordingMode:SeriesRecordingMode.unilateral,leftCompleted:true,leftWeight:12,leftReps:8,
                  rightOmitted:true,rightWeight:99,rightReps:99),
              ]),
          ]),
    ];
  }
}

class _MixedGymHistory extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build() {
    final date=DateTime.now().subtract(const Duration(days:3));
    return [
      for(var i=0;i<2;i++)
        WorkoutSession(id:'gym-mode-$i',routineNameSnapshot:'Registro',
          gymNameSnapshot:i==0?'Local A':'Local B',
          startedAt:date.add(Duration(days:i)),
          finishedAt:date.add(Duration(days:i,minutes:30)),durationSeconds:1800,
          exercises:[
            WorkoutExercise(exerciseId:'curl',exerciseNameSnapshot:'Curl de bíceps',
              muscleGroupSnapshot:'Bíceps',unilateral:true,sets:[
                if(i==0)const WorkoutSet(weight:24,reps:8,completed:true,
                  recordingMode:SeriesRecordingMode.bilateral)
                else const WorkoutSet(weight:0,reps:0,completed:true,
                  recordingMode:SeriesRecordingMode.unilateral,
                  leftCompleted:true,leftWeight:12,leftReps:8,
                  rightCompleted:true,rightWeight:13,rightReps:7),
              ]),
          ]),
    ];
  }
}

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => const SettingsState();
}

Future<void> _selectRecordedSession(WidgetTester tester,String id,{String? query}) async {
  final selector=find.byKey(const ValueKey('progress_exercise_session_selector'));
  await tester.ensureVisible(selector);
  await tester.pumpAndSettle();
  expect(selector.hitTestable(),findsOneWidget);
  await tester.tap(selector.hitTestable());
  await tester.pumpAndSettle();
  expect(find.text('Seleccionar sesión'),findsOneWidget);
  if(query!=null){
    await tester.enterText(find.byType(TextField),query);
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }
  final row=find.byKey(ValueKey('history_pick_$id'));
  final list=find.byKey(const ValueKey('app_history_picker_list'));
  if(row.evaluate().isEmpty){
    final scrollable=find.descendant(of:list,matching:find.byWidgetPredicate((widget)=>
      widget is Scrollable && widget.axisDirection==AxisDirection.down));
    expect(scrollable,findsOneWidget);
    await tester.scrollUntilVisible(row,120,scrollable:scrollable);
  }
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  expect(row.hitTestable(),findsOneWidget);
  await tester.tap(row.hitTestable());
  await tester.pumpAndSettle();
  expect(find.text('Seleccionar sesión'),findsNothing);
  expect(find.byKey(ValueKey('progress_selected_$id')),findsOneWidget);
}

void main() {
  setUpAll(()=>initializeDateFormatting('es'));
  testWidgets('compact filters merge canonical aliases without rewriting exercises',(tester) async {
    await tester.pumpWidget(ProviderScope(overrides:[
      exerciseListProvider.overrideWith(_Aliases.new),
      workoutHistoryProvider.overrideWith(_History.new),
      settingsProvider.overrideWith(_Settings.new),
    ],child:const MaterialApp(home:Scaffold(body:ProgressExercisesPanel(useSharedPeriod:true)))));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('progress_exercises_toggle_filters')));
    await tester.pumpAndSettle();
    final field=find.byType(AppSelectMenu<String?>);
    final dropdown=tester.widget<AppSelectMenu<String?>>(field);
    expect(dropdown.items.where((item)=>item.value=='Cuádriceps'),hasLength(1));
    expect(dropdown.items.where((item)=>item.value=='cuádriceps'),isEmpty);
    dropdown.onChanged!('Cuádriceps');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aplicar filtros'));
    await tester.pumpAndSettle();
    expect(find.text('Prensa A'),findsOneWidget);
    expect(find.text('Prensa B'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  testWidgets(
    'unified mobile exercise panel filters, expands and opens technical detail',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Exercise? opened;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            exerciseListProvider.overrideWith(_Exercises.new),
            workoutHistoryProvider.overrideWith(_History.new),
            settingsProvider.overrideWith(_Settings.new),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ProgressExercisesPanel(
                onOpenExercise: (exercise) => opened = exercise,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Curl de bíceps'), findsOneWidget);
      expect(find.text('Extensiones'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('progress_exercises_search')), 'CuRL',
      );
      await tester.pumpAndSettle();
      expect(find.text('Curl de bíceps'), findsOneWidget);
      expect(find.text('Extensiones'), findsNothing);
      expect(find.textContaining('Última sesión:'), findsOneWidget);
      expect(find.text('Sin comparación'), findsOneWidget);
      expect(find.textContaining('· Brazos'), findsOneWidget);
      await tester.tap(find.text('Curl de bíceps'));
      await tester.pumpAndSettle();
      expect(find.text('Mayor carga registrada'), findsOneWidget);
      // The mobile route opens the same history from its existing ficha;
      // the expanded panel must not duplicate five recent sessions.
      expect(find.text('SESIONES RECIENTES'), findsNothing);
      // New historical-peak metrics can make the expanded card taller than
      // a 320x800 viewport. Scroll the real exercise list like a user, then
      // verify that the navigation control is on-screen and actionable.
      final technicalLink = find.text('Técnica y ficha del ejercicio');
      await tester.dragUntilVisible(
        technicalLink,
        find.byType(ListView),
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
      final linkRect = tester.getRect(technicalLink);
      expect(linkRect.center.dy, inInclusiveRange(0, 800));
      await tester.tap(technicalLink);
      expect(opened?.id, 'curl');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('focused card separates recorded last load from lifetime estimate',
      (tester) async {
    tester.view.physicalSize = const Size(320, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        exerciseListProvider.overrideWith(_Exercises.new),
        workoutHistoryProvider.overrideWith(_HistoryWithOlderPeak.new),
        settingsProvider.overrideWith(_Settings.new),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: ProgressExercisesPanel(initialExerciseId: 'curl'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.descendant(of:find.byKey(const ValueKey('progress_exercise_curl')),matching:find.text('20 kg × 8 reps')),findsOneWidget);
    expect(find.text('Último e1RM'),findsNothing);
    expect(find.textContaining('Carga vs. anterior:'),findsOneWidget);
    final recordsScope=find.byKey(const ValueKey('progress_records_scope'));
    await tester.ensureVisible(recordsScope);
    await tester.pumpAndSettle();
    expect(find.text('Mayor carga registrada'),findsOneWidget);
    await tester.tap(find.text('Históricos'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('progress_best_recorded_pair'))).data,'60 kg × 8 reps');
    final record=find.text('Mejor e1RM histórico');
    await tester.ensureVisible(record);
    await tester.pumpAndSettle();
    expect(record.hitTestable(),findsOneWidget);
    expect(find.text('Sin comparación'), findsOneWidget); // RIR was not recorded.
    expect(tester.takeException(), isNull);
  });

  testWidgets('lifetime directory compares sessions outside shared period',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        exerciseListProvider.overrideWith(_Exercises.new),
        workoutHistoryProvider.overrideWith(_HistoryWithOlderPeak.new),
        settingsProvider.overrideWith(_Settings.new),
      ],
      child: const MaterialApp(
        home: Scaffold(body: ProgressExercisesPanel(useSharedPeriod: true)),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Curl de bíceps'), findsOneWidget);
    await tester.tap(find.text('Curl de bíceps'));
    await tester.pumpAndSettle();
    expect(find.text('Último e1RM'), findsNothing);
    final scope=find.byKey(const ValueKey('progress_records_scope'));
    await tester.ensureVisible(scope);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Históricos'));
    await tester.pumpAndSettle();
    expect(find.text('Mejor e1RM histórico'), findsOneWidget);
    // Main Ejercicios now uses all genuine sessions. The previous session
    // remains eligible for a real comparison, even when Resumen uses 1M.
    expect(find.textContaining('Carga vs. anterior:'),findsOneWidget);
    expect(find.text('Sin comparación'),findsOneWidget); // RIR is absent.
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('long custom exercise at ${width.toInt()}px keeps complete summary',
        (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          exerciseListProvider.overrideWith(_LongNamedExercises.new),
          workoutHistoryProvider.overrideWith(_History.new),
          settingsProvider.overrideWith(_Settings.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                textScaler: TextScaler.linear(1.6),
              ),
              child: const ProgressExercisesPanel(),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('variante personalizada'), findsOneWidget);
      expect(find.textContaining('· Brazos'), findsOneWidget);
      expect(find.textContaining('Última sesión:'), findsOneWidget);
      expect(find.text('Sin comparación'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('legacy panel without a ficha route still exposes session history',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          exerciseListProvider.overrideWith(_Exercises.new),
          workoutHistoryProvider.overrideWith(_History.new),
          settingsProvider.overrideWith(_Settings.new),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ProgressExercisesPanel()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Curl de bíceps'));
    await tester.pumpAndSettle();
    final recent=find.text('SESIONES RECIENTES');
    await tester.ensureVisible(recent);
    await tester.pumpAndSettle();
    expect(recent.hitTestable(),findsOneWidget);
    expect(find.text('Técnica y ficha del ejercicio'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('exercise sorting, muscle filtering and single selectable trend',
      (tester) async {
    tester.view.physicalSize = const Size(390, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          exerciseListProvider.overrideWith(_Exercises.new),
          workoutHistoryProvider.overrideWith(_History.new),
          settingsProvider.overrideWith(_Settings.new),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ProgressExercisesPanel()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sortFinder = find.byKey(const ValueKey('progress_exercises_sort'));
    final muscleFinder =
        find.byKey(const ValueKey('progress_exercises_muscle'));
    expect(sortFinder, findsOneWidget);
    expect(muscleFinder, findsOneWidget);

    tester.widget<AppSelectMenu<ExerciseProgressOrder>>(sortFinder)
        .onChanged!(ExerciseProgressOrder.inactive);
    await tester.pumpAndSettle();
    expect(
      tester.widget<AppSelectMenu<ExerciseProgressOrder>>(sortFinder).value,
      ExerciseProgressOrder.inactive,
    );
    tester.widget<AppSelectMenu<String?>>(muscleFinder)
        .onChanged!('Tríceps');
    await tester.pumpAndSettle();
    expect(find.text('Extensiones'), findsOneWidget);
    expect(find.text('Curl de bíceps'), findsNothing);

    tester.widget<AppSelectMenu<String?>>(muscleFinder)
        .onChanged!(null);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Curl de bíceps'));
    await tester.tap(find.text('Curl de bíceps'));
    await tester.pumpAndSettle();

    final trendFinder =
        find.byKey(const ValueKey('progress_exercise_trend_selector'));
    await tester.ensureVisible(trendFinder.first);
    await tester.pumpAndSettle();
    expect(trendFinder, findsOneWidget);
    expect(tester.widget<AppSelectMenu<ExerciseTrendMetric>>(trendFinder).value,ExerciseTrendMetric.weight);
    expect(
      find.byKey(const ValueKey('progress_exercise_trend_plot')),
      findsOneWidget,
    );
    tester.widget<AppSelectMenu<ExerciseTrendMetric>>(trendFinder)
        .onChanged!(ExerciseTrendMetric.rir);
    await tester.pumpAndSettle();
    expect(find.text('Sin datos de RIR registrados'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('progress_exercise_trend_plot')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('focused performance opens exact exercise and full history',
      (tester) async {
    Exercise? openedHistory;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          exerciseListProvider.overrideWith(_Exercises.new),
          workoutHistoryProvider.overrideWith(_History.new),
          settingsProvider.overrideWith(_Settings.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ProgressExercisesPanel(
              initialExerciseId: 'curl',
              onOpenHistory: (exercise) => openedHistory = exercise,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Curl de bíceps'), findsOneWidget);
    expect(find.text('Extensiones'), findsNothing);
    expect(find.byKey(const ValueKey('progress_exercises_search')), findsNothing);
    expect(find.byKey(const ValueKey('progress_exercise_curl')), findsOneWidget);
    expect(find.byType(ExpansionTile), findsNothing,
      reason: 'The only focused performance card must never collapse');
    expect(find.text('SESIONES RECIENTES'), findsNothing);
    expect(find.text('Técnica y ficha del ejercicio'), findsNothing);
    final action = find.byKey(const ValueKey('progress_open_history_curl'));
    await tester.ensureVisible(action);
    await tester.tap(action);
    expect(openedHistory?.id, 'curl');
    expect(tester.takeException(), isNull);
  });
  testWidgets('focused title, scrollable period and selected series route',(tester)async{
    tester.view.physicalSize=const Size(390,844);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides:[
      exerciseListProvider.overrideWith(_Exercises.new),
      workoutHistoryProvider.overrideWith(_ThreeDates.new),
      settingsProvider.overrideWith(_Settings.new),
    ],child:MaterialApp(home:FocusedExerciseProgressPage(
      exercise:Exercise(id:'curl',name:'Curl de bíceps',muscleGroup:'Bíceps')))));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar,'Curl de bíceps'),findsOneWidget);
    expect(find.text('Rendimiento'),findsNothing);
    final period=find.byKey(const ValueKey('progress_exercise_period'));
    expect(find.descendant(of:find.byKey(const ValueKey('focused_exercise_scroll')),matching:period),findsOneWidget);
    expect(tester.widget<AppSelectMenu<ProgressPeriod>>(period).value,ProgressPeriod.all);
    expect(find.byKey(const ValueKey('progress_evolution_card')),findsOneWidget);
    expect(find.byKey(const ValueKey('progress_selected_session_card')),findsOneWidget);
    expect(find.descendant(of:find.byKey(const ValueKey('progress_evolution_card')),matching:find.byKey(const ValueKey('progress_exercise_session_selector'))),findsNothing);
    await _selectRecordedSession(tester,'session-middle',query:'Brazos B');
    final comparisonTitle=find.text('Comparación entre sesiones');
    await tester.ensureVisible(comparisonTitle);
    await tester.pumpAndSettle();
    final comparisonCard=find.ancestor(of:comparisonTitle,matching:find.byType(PremiumCard)).first;
    expect(find.descendant(of:comparisonCard,matching:find.text('6 nov frente al 4 nov')),findsOneWidget);
    final action=find.text('Ver series registradas');
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    expect(action.hitTestable(),findsOneWidget);
    await tester.tap(action.hitTestable());
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('exercise_history_session-middle')),findsOneWidget);
    expect(find.byKey(const ValueKey('exercise_history_session-last')),findsNothing);
    expect(tester.takeException(),isNull);
  });

  testWidgets('compact search stays visible, finds names without accents and keeps history',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        exerciseListProvider.overrideWith(_Exercises.new),
        workoutHistoryProvider.overrideWith(_History.new),
        settingsProvider.overrideWith(_Settings.new),
      ],
      child: const MaterialApp(
        home: Scaffold(body: ProgressExercisesPanel(useSharedPeriod: true)),
      ),
    ));
    await tester.pumpAndSettle();
    final search=find.byKey(const ValueKey('progress_exercises_search'));
    expect(search,findsOneWidget);
    expect(find.byKey(const ValueKey('progress_exercises_search_toggle')),findsNothing);
    await tester.enterText(search,'BICEPS');
    await tester.pumpAndSettle();
    expect(find.text('Curl de bíceps'),findsOneWidget);
    expect(find.text('Extensiones'),findsNothing);
    expect(find.byTooltip('Borrar búsqueda'),findsNothing);
    await tester.enterText(search,'');
    await tester.pumpAndSettle();
    expect(find.text('Extensiones'),findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact main Progress list opens one detailed performance route',
      (tester) async {
    Exercise? opened;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        exerciseListProvider.overrideWith(_Exercises.new),
        workoutHistoryProvider.overrideWith(_ThreeDates.new),
        settingsProvider.overrideWith(_Settings.new),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: ProgressExercisesPanel(
            useSharedPeriod: true,
            onOpenPerformance: (exercise) => opened = exercise,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Curl de bíceps'), findsOneWidget);
    expect(find.text('Carga máxima'), findsNothing);
    expect(find.text('Evolución'), findsNothing);
    expect(find.text('70 kg × 8 reps'),findsOneWidget);
    expect(find.text('Última sesión · Carga máxima'),findsOneWidget);
    expect(find.textContaining('e1RM'),findsNothing);
    expect(find.byKey(const ValueKey('progress_exercise_trend_plot')),
        findsNothing);
    expect(find.byKey(const ValueKey('progress_exercises_sort')),
        findsNothing);
    expect(find.descendant(of:find.byKey(const ValueKey('progress_exercise_directory')),matching:find.byKey(const ValueKey('progress_exercises_search'))),findsOneWidget);
    await tester.tap(
        find.byKey(const ValueKey('progress_exercises_toggle_filters')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('progress_order_recent')),findsOneWidget);
    expect(find.byKey(const ValueKey('progress_order_sessions')),findsOneWidget);
    expect(find.byKey(const ValueKey('progress_order_improvement')),findsNothing);
    expect(find.byKey(const ValueKey('progress_order_decline')),findsNothing);
    expect(find.byKey(const ValueKey('progress_record_kind_detailed')),findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('progress_order_alphabetical')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Recientes · Todos los músculos'),findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('progress_exercises_toggle_filters')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('progress_order_alphabetical')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aplicar filtros'));
    await tester.pumpAndSettle();
    expect(find.text('Alfabético'),findsOneWidget);
    expect(find.byTooltip('Quitar Alfabético'),findsOneWidget);
    await tester.tap(find.byTooltip('Quitar Alfabético'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Recientes · Todos los músculos'),findsOneWidget);
    await tester.tap(find.text('Curl de bíceps'));
    expect(opened?.id, 'curl');
    expect(tester.takeException(), isNull);
  });

  testWidgets('long chart starts complete and zoom is optional',
      (tester) async {
    tester.view.physicalSize = const Size(320, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        exerciseListProvider.overrideWith(_Exercises.new),
        workoutHistoryProvider.overrideWith(_ManyDates.new),
        settingsProvider.overrideWith(_Settings.new),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: ProgressExercisesPanel(initialExerciseId: 'curl'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final plot=find.byKey(const ValueKey('progress_exercise_trend_plot'));
    final scroller=find.byKey(const ValueKey('progress_exercise_trend_scroll'));
    expect(plot,findsOneWidget);
    expect(scroller,findsNothing);
    expect(tester.getSize(plot).width,lessThanOrEqualTo(320));
    final zoom=find.byKey(const ValueKey('progress_exercise_chart_zoom'));
    // Scroll the enclosing vertical list, then finish the layout before
    // dispatching the actual tap. The session selector can move this button
    // above the viewport when the chart is expanded.
    await Scrollable.ensureVisible(
      tester.element(zoom),
      alignment: 0.25,
      duration: Duration.zero,
    );
    await tester.pumpAndSettle();
    expect(zoom.hitTestable(), findsOneWidget);
    await tester.tap(zoom);
    await tester.pumpAndSettle();
    await tester.ensureVisible(scroller);
    final controller=tester.widget<SingleChildScrollView>(scroller).controller!;
    expect(controller.position.maxScrollExtent,greaterThan(0));
    await _selectRecordedSession(tester,'long-0');
    // Scroll the enclosing vertical list, then finish the layout before
    // dispatching the actual tap. The session selector can move this button
    // above the viewport when the chart is expanded.
    await Scrollable.ensureVisible(
      tester.element(zoom),
      alignment: 0.25,
      duration: Duration.zero,
    );
    await tester.pumpAndSettle();
    expect(zoom.hitTestable(), findsOneWidget);
    await tester.tap(zoom);
    await tester.pumpAndSettle();
    expect(scroller,findsNothing);
    expect(find.byKey(const ValueKey('progress_selected_long-0')),findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('session chart exposes real four-metric values by date '
          '${width.toInt()}px / $scale', (tester) async {
        tester.view.physicalSize = Size(width, 950);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(ProviderScope(
          overrides: [
            exerciseListProvider.overrideWith(_Exercises.new),
            workoutHistoryProvider.overrideWith(_ThreeDates.new),
            settingsProvider.overrideWith(_Settings.new),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: const ProgressExercisesPanel(
                  initialExerciseId: 'curl',
                ),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();

        final dateSelector = find.byKey(
            const ValueKey('progress_exercise_session_selector'));
        await tester.ensureVisible(dateSelector);
        await tester.pumpAndSettle();
        expect(dateSelector, findsOneWidget);
        expect(find.byKey(const ValueKey('progress_selected_session-last')),findsOneWidget);

        Finder tile(String name) => find.byKey(ValueKey(name));
        expect(find.descendant(
            of: tile('progress_session_weight'),
            matching: find.text('70 kg')), findsOneWidget);
        expect(find.descendant(
            of: tile('progress_session_reps'),
            matching: find.text('8')), findsOneWidget);
        expect(find.descendant(
            of: tile('progress_session_rir'),
            matching: find.text('2,0')), findsOneWidget);

        await _selectRecordedSession(tester,'session-middle',query:'Brazos B');
        expect(find.descendant(
            of: tile('progress_session_weight'),
            matching: find.text('60 kg')), findsOneWidget);
        expect(find.descendant(
            of: tile('progress_session_reps'),
            matching: find.text('3')), findsOneWidget);
        expect(find.descendant(
            of: tile('progress_session_rir'),
            matching: find.text('Sin registrar')), findsOneWidget);
        expect(find.descendant(
            of: tile('progress_session_e1rm'),
            matching: find.textContaining('kg')), findsOneWidget);

        final plot = find.byKey(
            const ValueKey('progress_exercise_trend_plot'));
        await tester.ensureVisible(plot);
        await tester.pumpAndSettle();
        final rect = tester.getRect(plot);
        await tester.tapAt(Offset(rect.left + 16, rect.center.dy));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('progress_selected_session-first')),findsOneWidget);
        expect(find.descendant(
            of: tile('progress_session_weight'),
            matching: find.text('35 kg')), findsOneWidget);
        expect(find.descendant(
            of: tile('progress_session_reps'),
            matching: find.text('4')), findsOneWidget);
        expect(find.descendant(
            of: tile('progress_session_rir'),
            matching: find.text('1,0')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }


  testWidgets('directory counts base movements and filters actual gym and machine records',(tester)async{
    tester.view.physicalSize=const Size(390,1000);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides:[
      exerciseListProvider.overrideWith(_EquipmentDirectory.new),
      workoutHistoryProvider.overrideWith(_EquipmentHistory.new),
      settingsProvider.overrideWith(_Settings.new),
    ],child:MaterialApp(home:Scaffold(body:ProgressExercisesPanel(useSharedPeriod:true,onOpenPerformance:(_){ })))));
    await tester.pumpAndSettle();
    expect(find.text('1 ejercicio con historial'),findsOneWidget);
    expect(find.text('2 registros de equipamiento independientes'),findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('progress_exercises_toggle_filters')));
    await tester.pumpAndSettle();
    final gym=find.byKey(const ValueKey('progress_exercises_gym'));
    final machine=find.byKey(const ValueKey('progress_exercises_equipment'));
    expect(gym,findsOneWidget);
    expect(machine,findsOneWidget);
    tester.widget<AppSelectMenu<String?>>(gym).onChanged!('local a');
    await tester.pumpAndSettle();
    final apply=find.text('Aplicar filtros');
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(find.text('1 ejercicio con historial'),findsOneWidget);
    expect(find.byKey(ValueKey('progress_exercise_${_machineA.id}')),findsOneWidget);
    expect(find.byKey(ValueKey('progress_exercise_${_machineB.id}')),findsNothing);
    expect(tester.takeException(),isNull);
  });

  testWidgets('deleted catalog exercise remains accessible from recorded identity',(tester)async{
    Exercise? opened;
    await tester.pumpWidget(ProviderScope(overrides:[
      exerciseListProvider.overrideWith(_LongNamedExercises.new),
      workoutHistoryProvider.overrideWith(_History.new),
      settingsProvider.overrideWith(_Settings.new),
    ],child:MaterialApp(home:Scaffold(body:ProgressExercisesPanel(useSharedPeriod:true,onOpenPerformance:(e)=>opened=e)))));
    await tester.pumpAndSettle();
    expect(find.text('extensions'),findsOneWidget);
    await tester.tap(find.text('extensions'));
    expect(opened?.id,'extensions');
    expect(tester.takeException(),isNull);
  });

  testWidgets('focused side comparison shares chart scale without outer card at 320px',(tester)async{
    tester.view.physicalSize=const Size(320,850);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides:[
      exerciseListProvider.overrideWith(_Exercises.new),
      workoutHistoryProvider.overrideWith(_SideHistory.new),
      settingsProvider.overrideWith(_Settings.new),
    ],child:const MaterialApp(home:Scaffold(body:MediaQuery(
      data:MediaQueryData(textScaler:TextScaler.linear(1.6)),
      child:ProgressExercisesPanel(initialExerciseId:'curl'),
    )))));
    await tester.pumpAndSettle();
    final sides=find.byKey(const ValueKey('progress_side_mode'));
    await tester.ensureVisible(sides);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('progress_side_chart_plot')),findsOneWidget);
    expect(find.byKey(const ValueKey('progress_exercise_trend_plot')),findsNothing);
    expect(tester.widget<AppSelectMenu<String>>(sides).value,'both');
    tester.widget<AppSelectMenu<String>>(sides).onChanged!('left');
    await tester.pumpAndSettle();
    expect(find.text('○ Izquierda'),findsOneWidget);
    expect(find.text('■ Derecha'),findsNothing);
    await _selectRecordedSession(tester,'side-0');
    final session=find.byKey(const ValueKey('progress_selected_session_card'));
    expect(find.descendant(of:session,matching:find.text('20 kg × 8 reps')),findsOneWidget);
    expect(find.descendant(of:session,matching:find.text('22 kg × 6 reps')),findsOneWidget);
    expect(find.descendant(of:session,matching:find.text('Sin registrar')),findsNWidgets(2));
    expect(tester.takeException(),isNull);
  });
  testWidgets('focused history preserves the directory mode across recorded gyms',(tester)async{
    tester.view.physicalSize=const Size(390,1000);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides:[
      exerciseListProvider.overrideWith(_Exercises.new),
      workoutHistoryProvider.overrideWith(_MixedGymHistory.new),
      settingsProvider.overrideWith(_Settings.new),
    ],child:const MaterialApp(home:Scaffold(body:ProgressExercisesPanel(
      initialExerciseId:'curl',initialModality:RecordedSeriesModality.bilateral,
    )))));
    await tester.pumpAndSettle();
    final gym=find.byKey(const ValueKey('progress_focused_gym'));
    expect(tester.widget<AppSelectMenu<String>>(gym).value,'local a');
    final summary=find.byKey(const ValueKey('progress_exercise_curl'));
    expect(find.descendant(of:summary,matching:find.text('24 kg × 8 reps')),findsOneWidget);
    expect(find.descendant(of:summary,matching:find.text('12 kg × 8 reps')),findsNothing);
    expect(tester.takeException(),isNull);

    // A deliberate location change takes precedence over the incoming mode.
    tester.widget<AppSelectMenu<String>>(gym).onChanged!('local b');
    await tester.pumpAndSettle();
    expect(tester.widget<AppSelectMenu<String>>(gym).value,'local b');
    expect(find.descendant(of:summary,matching:find.text('12 kg × 8 reps')),findsOneWidget);
    expect(find.descendant(of:summary,matching:find.text('13 kg × 7 reps')),findsOneWidget);
    expect(find.descendant(of:summary,matching:find.text('24 kg × 8 reps')),findsNothing);
    expect(tester.takeException(),isNull);
  });

  testWidgets('mixed modes share one exercise and switch analysis without inventing a side',(tester)async{
    tester.view.physicalSize=const Size(390,1000);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides:[
      exerciseListProvider.overrideWith(_Exercises.new),
      workoutHistoryProvider.overrideWith(_MixedModeHistory.new),
      settingsProvider.overrideWith(_Settings.new),
    ],child:const MaterialApp(home:Scaffold(body:ProgressExercisesPanel(initialExerciseId:'curl')))));
    await tester.pumpAndSettle();
    final summary=find.byKey(const ValueKey('progress_exercise_curl'));
    expect(find.descendant(of:summary,matching:find.text('24 kg × 8 reps')),findsOneWidget);
    expect(find.descendant(of:summary,matching:find.text('12 kg × 8 reps')),findsOneWidget);
    expect(find.descendant(of:summary,matching:find.text('Sin datos')),findsOneWidget);
    expect(find.text('99 kg × 99 reps'),findsNothing);
    final selector=find.byKey(const ValueKey('progress_exercise_modality'));
    await tester.ensureVisible(selector);
    await tester.pumpAndSettle();
    expect(tester.widget<AppSelectMenu<RecordedSeriesModality>>(selector).value,
      RecordedSeriesModality.bilateral);
    tester.widget<AppSelectMenu<RecordedSeriesModality>>(selector)
      .onChanged!(RecordedSeriesModality.unilateralBySide);
    await tester.pumpAndSettle();
    final sideSelector=find.byKey(const ValueKey('progress_side_mode'));
    await tester.ensureVisible(sideSelector);
    await tester.pumpAndSettle();
    expect(tester.widget<AppSelectMenu<String>>(sideSelector).value,'both');
    expect(find.byKey(const ValueKey('progress_side_chart_plot')),findsOneWidget);
    expect(find.byKey(const ValueKey('progress_exercise_trend_plot')),findsNothing);
    expect(tester.takeException(),isNull);
  });

}
