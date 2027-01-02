import 'package:gym_tracker/features/progress/presentation/pages/activity_review_periods_page.dart';
import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:core/domain/models/program_adaptation.dart';
import 'package:core/features/programs/application/program_adaptation_policy.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/programs/application/program_rotation_coordinator.dart';
import 'package:core/features/programs/application/program_week_plan.dart';
import 'package:gym_tracker/features/programs/presentation/widgets/adaptive_planning_sheet.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/recent_workout_details.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/routines/presentation/pages/routines_page.dart';
import 'package:gym_tracker/features/programs/presentation/pages/training_programs_page.dart';
import 'package:gym_tracker/features/tools/presentation/training_tools_page.dart';
import 'package:gym_tracker/features/routines/presentation/pages/routine_templates_page.dart';
import 'package:gym_tracker/features/routines/presentation/widgets/next_training_session_hero.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/gym_context_sheet.dart';
import 'package:intl/date_symbol_data_local.dart';

final _routines = List<Routine>.generate(
  5,
  (index) => Routine(
    id: 'r$index',
    name: 'Rutina $index',
    scheduledDays: const [],
    exercises: const [],
    createdAt: DateTime(2026, 11, 21),
  ),
);

final _program = TrainingProgram(
  id: 'test-plan',
  name: 'STK',
  routineIds: _routines.map((routine) => routine.id).toList(),
  createdAt: DateTime(2026, 11, 21),
  startedAt: DateTime(2026, 11, 21),
  scheduleMode: ProgramScheduleMode.flexible,
  targetSessionsPerWeek: 4,
);

final _suggested = NextProgramSession(
  program: _program,
  routine: _routines.first,
  week: 1,
  isDeloadWeek: false,
  isTrainingDay: true,
  trainingWeekdays: const {},
  scheduledDate: null,
  targetSessionsPerWeek: 4,
);

class _TrainSettings extends SettingsNotifier {
  @override
  SettingsState build()=>const SettingsState();
}

class _Profile extends UserExperienceProfileNotifier {
  @override
  Future<UserExperienceProfile> build() async => UserExperienceProfile();
}
class _Sleep extends SleepDiaryNotifier {
  @override
  SleepDiary build() => SleepDiary.empty();
}
class _Recovery extends RecoveryNotifier {
  @override
  RecoveryCheckIn? build() => null;
}

class _EmptyRoutines extends RoutineListNotifier {
  @override
  List<Routine> build() => const [];
}

class _MixedRoutines extends RoutineListNotifier {
  @override
  List<Routine> build()=>[..._routines,Routine(id:'other',name:'Rutina independiente',scheduledDays:const [],exercises:const [],createdAt:DateTime(2026,11,21))];
}

class _Routines extends RoutineListNotifier {
  @override
  List<Routine> build() => _routines;
}

class _Exercises extends ExerciseListNotifier {
  @override
  List<Exercise> build() => const [];
}

class _History extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build() => const [];
}

class _CompletedHistory extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build() {
    final now = DateTime.now();
    return [WorkoutSession(id: 'completed-today', routineId: 'r0',
      routineNameSnapshot: 'Rutina 0', startedAt: now.subtract(const Duration(hours: 1)),
      finishedAt: now.subtract(const Duration(minutes: 1)), durationSeconds: 3540,
      exercises: const [
        WorkoutExercise(exerciseId: 'press', exerciseNameSnapshot: 'Press',
          muscleGroupSnapshot: 'Pecho', sets: [
            WorkoutSet(weight: 50, reps: 8, completed: true),
          ]),
      ])];
  }
}

class _Programs extends TrainingProgramListNotifier {
  @override
  List<TrainingProgram> build() => [_program];
  @override
  Future<TrainingProgram?> reconcileActive() async => state.firstOrNull;
  @override
  Future<TrainingProgram> adaptActive(TrainingProgram Function(TrainingProgram, List<Routine>, DateTime) command) async {
    final updated = command(state.single, _routines, ref.read(trainingDayClockProvider));
    state = [updated];
    return updated;
  }
}

class _NoPrograms extends TrainingProgramListNotifier {
  @override
  List<TrainingProgram> build() => const [];
  @override
  Future<TrainingProgram?> reconcileActive() async => null;
}

class _NoWorkout extends ActiveWorkoutNotifier {
  @override
  ActiveWorkoutState build() => const ActiveWorkoutState();
}

class _ActiveWorkout extends ActiveWorkoutNotifier {
  @override
  ActiveWorkoutState build() => ActiveWorkoutState(
        session: WorkoutSession(
          id: 'preserved-active-session',
          routineId: 'r0',
          routineNameSnapshot: 'Rutina 0 activa',
          startedAt: DateTime.now().subtract(const Duration(minutes: 8)),
          finishedAt: DateTime.now(),
          durationSeconds: 480,
          exercises: const [],
        ),
      );
}

Future<void> _pumpTrain(
  WidgetTester tester, {
  double width = 390,
  double scale = 1,
  Brightness brightness = Brightness.dark,
  bool active = false,
  bool empty = false,
  bool mixed = false,
  bool hasProgram = true,
  bool completed = false,
  bool rest = false,
  bool oled = false,
  AppUiStyle style = AppUiStyle.classic,
  AppFontFamily font = AppFontFamily.outfit,
  DateTime? clock,
}) async {
  tester.view.physicalSize = Size(width, 1280);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if(clock!=null) trainingDayClockProvider.overrideWith((ref)=>clock),
        settingsProvider.overrideWith(_TrainSettings.new),
        routineListProvider.overrideWith(empty ? _EmptyRoutines.new : mixed ? _MixedRoutines.new : _Routines.new),
        exerciseListProvider.overrideWith(_Exercises.new),
        userExperienceProfileProvider.overrideWith(_Profile.new),
        sleepDiaryProvider.overrideWith(_Sleep.new),
        recoveryProvider.overrideWith(_Recovery.new),
        workoutHistoryProvider.overrideWith(completed ? _CompletedHistory.new : _History.new),
        trainingProgramListProvider.overrideWith(
          hasProgram ? _Programs.new : _NoPrograms.new,
        ),
        activeTrainingProgramProvider.overrideWith(
          (ref) => hasProgram ? ref.watch(trainingProgramListProvider).first : null,
        ),
        nextProgramSessionProvider.overrideWith(
          (ref) => !hasProgram ? null : rest ? NextProgramSession(
            program: _program, routine: _routines.first, week: 1,
            isDeloadWeek: false, isTrainingDay: false, trainingWeekdays: const {},
            scheduledDate: DateTime.now().add(const Duration(days: 1)),
            targetSessionsPerWeek: 4) : _suggested,
        ),
        legacyTodaySessionProvider.overrideWith((ref) => null),
        activeWorkoutProvider.overrideWith(
          active ? _ActiveWorkout.new : _NoWorkout.new,
        ),
        activeWorkoutLastActivityProvider.overrideWith(
          (ref) => DateTime.now(),
        ),
      ],
      child: MaterialApp(
        theme: AppearanceTheme.build(
          AppearanceSettings(oledBlack: oled, uiStyle: style, fontFamily: font),
          brightness,
        ),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: const RoutinesPage(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

}

final _retroNow=DateTime(2026,12,3,12);
final _retroSessions=List<WorkoutSession>.generate(3,(i){
  final start=DateTime(2026,11,30+i,9);
  return WorkoutSession(id:'retro-$i',routineId:'r$i',routineNameSnapshot:'Rutina $i',
    startedAt:start,finishedAt:start.add(const Duration(minutes:108)),durationSeconds:6480,
    exercises:const [WorkoutExercise(exerciseId:'e',exerciseNameSnapshot:'Ejercicio histórico',muscleGroupSnapshot:'Torso',
      sets:[WorkoutSet(weight:10,reps:8,completed:true)])]);
});
class _RecordedHistory extends WorkoutHistoryNotifier {
  @override
  List<WorkoutSession> build()=>_retroSessions;
}
class _RecordedPrograms extends TrainingProgramListNotifier {
  @override
  List<TrainingProgram> build(){
    final start=DateTime(2026,11,30);
    var plan=ProgramAdaptationPolicy.prepare(TrainingProgram(id:'retro-plan',name:'STK',routineIds:['r0','r1','r2','r3'],
      createdAt:start,startedAt:start,scheduleMode:ProgramScheduleMode.continuous,targetSessionsPerWeek:5,
      trainingWeekdays:{1,2,4,5,6}),_routines,_retroSessions.first.startedAt);
    for(final session in _retroSessions.take(2)){
      plan=ProgramAdaptationPolicy.bind(plan,_routines,session.id,session.routineId!,session.startedAt);
      plan=ProgramRotationCoordinator.reconcile(plan,[session]);
    }
    final independent=_retroSessions.last;
    return [ProgramAdaptationPolicy.bind(plan,_routines,independent.id,independent.routineId!,independent.startedAt,independent:true)];
  }
  @override
  Future<TrainingProgram> linkRecordedWorkout(String programId,String slotId,String workoutId,
      {DateTime? restDay,required DateTime expectedWeek}) async {
    final plan=state.single;
    expect(programId,plan.id);
    expect(expectedWeek,TrainingProgram.localWeekStart(_retroNow));
    final session=ref.read(workoutHistoryProvider).singleWhere((s)=>s.id==workoutId);
    final updated=ProgramAdaptationPolicy.linkRecorded(plan,_routines,slotId,session,_retroNow,state,restDay:restDay);
    state=[updated];
    return updated;
  }
}

final _advanceNow=DateTime(2026,11,25,9);
class _AdvancePrograms extends TrainingProgramListNotifier {
  @override List<TrainingProgram> build()=>[
    _program.copyWith(scheduleMode:ProgramScheduleMode.continuous,
      trainingWeekdays:{DateTime.thursday,DateTime.friday}),
  ];
  @override Future<TrainingProgram> adaptActive(TrainingProgram Function(TrainingProgram,List<Routine>,DateTime) command) async {
    final updated=command(state.single,_routines,ref.read(trainingDayClockProvider));
    state=[updated];return updated;
  }
}

void main() {
  testWidgets('advance moves the pending identity and only persists after confirmation',(tester) async {
    tester.view.physicalSize=const Size(390,900);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides:[
      trainingProgramListProvider.overrideWith(_AdvancePrograms.new),
      activeTrainingProgramProvider.overrideWith((ref)=>ref.watch(trainingProgramListProvider).first),
      routineListProvider.overrideWith(_Routines.new),
      workoutHistoryProvider.overrideWith(_History.new),
      activeWorkoutProvider.overrideWith(_NoWorkout.new),
      trainingDayClockProvider.overrideWith((ref)=>_advanceNow),
    ],child:MaterialApp(theme:AppearanceTheme.build(const AppearanceSettings(),Brightness.light),
      home:Scaffold(body:Builder(builder:(context)=>TextButton(onPressed:()=>AdaptivePlanningSheet.show(context),
        child:const Text('Abrir calendario')))))));
    await tester.tap(find.text('Abrir calendario'));await tester.pumpAndSettle();
    final container=ProviderScope.containerOf(tester.element(find.byType(AdaptivePlanningSheet)));
    final original=container.read(activeTrainingProgramProvider)!;
    final before=ProgramWeekPlan.calculate(program:original,routines:_routines,now:_advanceNow);
    expect(before.nextSuggestion!.date,DateTime(2026,11,26));
    await tester.tap(find.byKey(const ValueKey('adaptive_open_actions')));await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('adaptive_program_summary')),findsNothing);
    expect(find.text('Adelantar sesión'),findsOneWidget);
    await tester.tap(find.text('Adelantar sesión'));await tester.pumpAndSettle();
    expect(find.textContaining('El día original quedará como descanso'),findsOneWidget);
    await tester.tap(find.text('Cancelar'));await tester.pumpAndSettle();
    expect(container.read(activeTrainingProgramProvider),same(original));
    await tester.tap(find.text('Adelantar sesión'));await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar'));await tester.pumpAndSettle();
    final updated=container.read(activeTrainingProgramProvider)!;
    final after=ProgramWeekPlan.calculate(program:updated,routines:_routines,now:_advanceNow);
    expect(after.nextSuggestion!.occurrenceId,before.nextSuggestion!.occurrenceId);
    expect(after.nextSuggestion!.date,DateTime(2026,11,25));
    expect(updated.adaptation!.unavailableDays,contains(DateTime(2026,11,26)));
    expect(after.completed,0);
    expect(updated.trainingWeekdays,original.trainingWeekdays);
    expect(find.byKey(const ValueKey('adaptive_program_summary')),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('note editing belongs to recorded detail and only changes on a successful save',(tester) async {
    final session=WorkoutSession(id:'note-detail',routineId:'r0',routineNameSnapshot:'Registro de prueba',
      startedAt:DateTime(2026,12,5,9),finishedAt:DateTime(2026,12,5,10),
      durationSeconds:3600,exercises:const [],notes:'Nota anterior');
    var writes=0;
    var allow=false;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Builder(builder:(context)=>
      TextButton(onPressed:()=>RecentWorkoutDetails.show(context,session,WeightUnit.kg,
        onSaveNote:(draft) async {writes++;return allow;}),child:const Text('Abrir'))))));
    await tester.tap(find.text('Abrir'));await tester.pumpAndSettle();
    expect(find.text('1 h'),findsOneWidget);
    final edit=find.byKey(const ValueKey('train_edit_session_note'));
    await tester.tap(edit);await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField),'Cambio cancelado');
    await tester.tap(find.text('Cancelar'));await tester.pumpAndSettle();
    expect(writes,0);expect(find.text('Nota anterior'),findsOneWidget);
    await tester.tap(edit);await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField),'Nota nueva');
    await tester.tap(find.text('Guardar'));await tester.pumpAndSettle();
    expect(writes,1);
    expect(find.text('El entrenamiento ya no existe.'),findsOneWidget);
    allow=true;
    await tester.tap(find.text('Guardar'));await tester.pumpAndSettle();
    expect(writes,2);expect(find.text('Nota nueva'),findsOneWidget);
    expect(find.text('Nota anterior'),findsNothing);
    expect(tester.takeException(),isNull);
  });
  testWidgets('full-screen planning links Wednesday history and preserves Thursday rest',(tester) async {
    tester.view.physicalSize=const Size(390,844);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides:[
      trainingProgramListProvider.overrideWith(_RecordedPrograms.new),
      activeTrainingProgramProvider.overrideWith((ref)=>ref.watch(trainingProgramListProvider).first),
      routineListProvider.overrideWith(_Routines.new),
      workoutHistoryProvider.overrideWith(_RecordedHistory.new),
      activeWorkoutProvider.overrideWith(_NoWorkout.new),
      trainingDayClockProvider.overrideWith((ref)=>_retroNow),
    ],child:MaterialApp(theme:AppearanceTheme.build(const AppearanceSettings(),Brightness.light),
      home:Scaffold(body:Builder(builder:(context)=>TextButton(onPressed:()=>AdaptivePlanningSheet.show(context),
        child:const Text('Abrir planificación')))))));
    await tester.tap(find.text('Abrir planificación'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar,'Planificación'),findsOneWidget);
    expect(find.text('2/5'),findsOneWidget);
    expect(find.text('sesiones completadas'),findsOneWidget);
    expect(find.byKey(const ValueKey('adaptive_program_summary')), findsOneWidget);
    expect(find.byKey(const ValueKey('adaptive_week_strip')), findsOneWidget);
    await tester.ensureVisible(find.text('Vincular al programa'));
    await tester.tap(find.text('Vincular al programa'));
    await tester.pumpAndSettle();
    expect(find.text('Vincular entrenamiento'),findsOneWidget);
    expect(find.text('Progreso semanal: 2/5 → 3/5'),findsOneWidget);
    expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,isTrue);
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(find.text('3/5'),findsOneWidget);
    expect(find.text('Vincular al programa'),findsNothing);
    // Actual completion and adjusted rest must remain distinct from the
    // habitual weekdays after the persisted retrospective link.
    expect(tester.widget<Icon>(find.byKey(const ValueKey('app_week_status_3'))).icon,
      Icons.check_circle_outline);
    expect(tester.widget<Icon>(find.byKey(const ValueKey('app_week_status_4'))).icon,
      Icons.bedtime_outlined);
    expect(tester.widget<Icon>(find.byKey(const ValueKey('app_week_status_5'))).icon,
      Icons.calendar_today_outlined);
    final container=ProviderScope.containerOf(tester.element(find.byType(AdaptivePlanningSheet)));
    final plan=container.read(activeTrainingProgramProvider)!;
    final projection=ProgramWeekPlan.calculate(program:plan,routines:_routines,now:_retroNow);
    expect(projection.nextSuggestion!.routineId,'r3');
    expect(projection.nextSuggestion!.date,DateTime(2026,12,4));
    expect(plan.trainingWeekdays,{1,2,4,5,6});
    expect(container.read(workoutHistoryProvider).length,3);
    expect(tester.takeException(),isNull);
  });

  testWidgets('historical detail excludes preparation from effective count and uses saved outcomes',(tester) async {
    tester.view.physicalSize=const Size(320,780);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final session=WorkoutSession(id:'history-detail',routineId:'r0',routineNameSnapshot:'Rutina histórica',
      startedAt:DateTime(2026,12,2,9),finishedAt:DateTime(2026,12,2,10,48),durationSeconds:6480,
      notes:'Nota guardada',exercises:const [
        WorkoutExercise(exerciseId:'removed',exerciseNameSnapshot:'Ejercicio histórico',muscleGroupSnapshot:'Torso',
          sets:[
            WorkoutSet(weight:5,reps:5,completed:true,setType:WorkoutSetType.warmup),
            WorkoutSet(weight:10,reps:8,completed:true,rir:2),
            WorkoutSet(weight:10,reps:0,completed:false,recordedOutcome:'skipped'),
          ]),
      ]);
    await tester.pumpWidget(MaterialApp(theme:AppearanceTheme.build(const AppearanceSettings(),Brightness.dark),
      builder:(context,child)=>MediaQuery(data:MediaQuery.of(context).copyWith(textScaler:TextScaler.linear(2)),child:child!),
      home:Scaffold(body:Builder(builder:(context)=>TextButton(onPressed:()=>RecentWorkoutDetails.show(context,session,WeightUnit.kg),
        child:const Text('Abrir detalle'))))));
    await tester.tap(find.text('Abrir detalle'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar,'Detalle de entrenamiento'),findsOneWidget);
    expect(find.text('1 h 48 min'),findsOneWidget);
    expect(find.text('1/2'),findsOneWidget);
    // Lazy children can exist in the list's cache while still outside the
    // viewport. Settle the scroll and verify the actual hit target.
    final scrollable = find.byType(Scrollable);
    expect(scrollable, findsOneWidget);
    Future<void> reveal(Finder target) async {
      if (target.evaluate().isEmpty) {
        await tester.scrollUntilVisible(target, 120, scrollable: scrollable);
        await tester.pumpAndSettle();
      }
      expect(target, findsOneWidget);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      expect(target.hitTestable(), findsOneWidget);
    }
    final exercise = find.text('Ejercicio histórico');
    await reveal(exercise);
    await tester.tap(exercise.hitTestable());
    await tester.pumpAndSettle();
    // Read the completed set before scrolling farther down to the skipped one.
    final recordedRir = find.textContaining('RIR 2');
    await reveal(recordedRir);
    expect(recordedRir, findsOneWidget);
    final detailColors = AppColors.of(tester.element(recordedRir));
    for (final completed in tester.widgetList<Text>(find.text('Completada'))) {
      expect(completed.style!.color, detailColors.primary);
    }
    expect(find.text('Completada'), findsNWidgets(2));
    final expansion = tester.widget<ExpansionTile>(find.byType(ExpansionTile));
    expect((expansion.shape! as RoundedRectangleBorder).side, BorderSide.none);
    expect((expansion.collapsedShape! as RoundedRectangleBorder).side, BorderSide.none);
    final skipped = find.text('Omitida');
    await reveal(skipped);
    expect(tester.widget<Text>(skipped).style!.color, detailColors.textSecondary);
    expect(skipped, findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Abrir detalle'),findsOneWidget);
  });

  testWidgets('fully recorded exercise uses actual accent in historical detail', (tester) async {
    final date = DateTime(2026,12,2,9);
    final session = WorkoutSession(id:'accent-detail', routineId:'r0',
      routineNameSnapshot:'Rutina histórica', startedAt:date,
      finishedAt:date.add(const Duration(minutes:20)), durationSeconds:1200,
      exercises: const [
        WorkoutExercise(exerciseId:'e',exerciseNameSnapshot:'Ejercicio histórico',
          muscleGroupSnapshot:'Torso', sets:[WorkoutSet(weight:10,reps:8,completed:true)]),
      ]);
    for (final brightness in Brightness.values) {
      for (final accent in AppAccent.values) {
        await tester.pumpWidget(MaterialApp(
          theme: AppearanceTheme.build(AppearanceSettings(accent:accent,
            oledBlack:brightness == Brightness.dark), brightness),
          home: Scaffold(body: Builder(builder:(context)=>TextButton(
            onPressed:()=>RecentWorkoutDetails.show(context,session,WeightUnit.kg),
            child:const Text('Abrir detalle')))),
        ));
        await tester.tap(find.text('Abrir detalle'));
        await tester.pumpAndSettle();
        final check = find.byIcon(Icons.check_circle_outline);
        expect(check, findsOneWidget);
        final colors = AppColors.of(tester.element(check));
        expect(tester.widget<Icon>(check).color, colors.primary);
        await tester.tap(find.text('Ejercicio histórico'));
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(find.text('Completada')).style!.color, colors.primary);
        expect(tester.takeException(), isNull);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    }
  });

  setUpAll(() async => initializeDateFormatting('es'));

  testWidgets('new independent user sees one clear entry and can create a program without routines',(tester) async {
    await _pumpTrain(tester,empty:true,hasProgram:false);
    expect(find.text('Tu entrenamiento empieza aquí'),findsOneWidget);
    expect(find.text('Crear una rutina'),findsOneWidget);
    expect(find.text('Explorar plantillas'),findsOneWidget);
    expect(find.byKey(const ValueKey('train_compact_program')),findsNothing);
    await tester.tap(find.widgetWithText(FilledButton,'Crear programa'));
    await tester.pumpAndSettle();
    expect(find.text('1 de 3 · General'),findsOneWidget);
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Crear rutina nueva'),findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton,'Continuar')).onPressed,isNull);
    await tester.tap(find.text('Crear rutina nueva'));
    await tester.pumpAndSettle();
    expect(find.text('Nueva Rutina'),findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('active program excludes unrelated routines and offers access to other plans',(tester) async {
    await _pumpTrain(tester,mixed:true);
    expect(find.text('Rutinas del programa'),findsOneWidget);
    expect(find.byKey(const ValueKey('train_routine_other')),findsNothing);
    await tester.scrollUntilVisible(find.text('Otros programas y rutinas'),180);
    expect(find.text('Otros programas y rutinas'),findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('absence today keeps pending routine and supports next-week scenarios',(tester) async {
    await _pumpTrain(tester,clock:DateTime(2026,11,26,9));
    await tester.tap(find.byKey(const ValueKey('train_open_planning')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('adaptive_open_actions')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('No puedo entrenar hoy'));
    await tester.tap(find.text('No puedo entrenar hoy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descansar hoy'));
    await tester.pumpAndSettle();
    expect(find.text('Próxima semana · estimación'), findsOneWidget);
    expect(find.byWidgetPredicate((w)=>w is LinearProgressIndicator && w.value==null), findsNothing);
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(find.text('Disponibilidad temporal ajustada esta semana'),findsOneWidget);
    final summary = find.byKey(const ValueKey('adaptive_program_summary'));
    final count = find.byKey(const ValueKey('adaptive_week_count'));
    expect(find.descendant(of: summary, matching: count), findsOneWidget);
    expect(tester.widget<Text>(count).data, '0/4');
    expect(find.descendant(of: summary, matching: find.text('sesiones completadas')), findsOneWidget);
    final progress = tester.widget<LinearProgressIndicator>(
      find.byKey(const ValueKey('adaptive_week_progress')));
    expect(progress.value, 0.0);
    final container = ProviderScope.containerOf(tester.element(find.byType(AdaptivePlanningSheet)));
    final saved = container.read(activeTrainingProgramProvider)!;
    final now = container.read(trainingDayClockProvider);
    final plan = ProgramWeekPlan.calculate(program: saved, routines: _routines, now: now);
    expect(plan.completed, 0);
    expect(plan.target, 4);
    expect(plan.slots.where((slot) => !slot.isCompleted), hasLength(4));
    expect(saved.adaptation!.unavailableDays, contains(ProgramAdaptationPolicy.day(now)));
    expect(container.read(workoutHistoryProvider), isEmpty);
    await tester.ensureVisible(find.text('Próxima semana'));
    await tester.tap(find.text('Próxima semana'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Si no entreno más esta semana'));
    await tester.tap(find.text('Si no entreno más esta semana'));
    await tester.pumpAndSettle();
    expect(find.text('Solo próxima semana'), findsOneWidget);
    final distribution = find.byKey(const ValueKey('adaptive_routine_distribution'));
    await tester.ensureVisible(distribution);
    await tester.tap(find.text('Distribución prevista por rutina'));
    await tester.pumpAndSettle();
    final scenario = ProgramWeekForecast.calculate(
      program: saved, routines: _routines, now: now,
      assumeRemainingAvailable: false,
    );
    final countRows = tester.widgetList<ListTile>(
      find.descendant(of: distribution, matching: find.byType(ListTile)),
    );
    final counts = countRows.map((row) => row.trailing)
      .whereType<Text>().map((t) => t.data).whereType<String>()
      .where((s) => s.startsWith('×')).toList();
    expect(counts, unorderedEquals(scenario.routineCounts.values.map((v) => '×$v')));
    expect(container.read(activeTrainingProgramProvider)!.toJson(), saved.toJson());
    expect(tester.takeException(),isNull);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'Entrenar keeps one featured session and usable links at $width / $scale',
        (tester) async {
          await _pumpTrain(tester, width: width, scale: scale);
          expect(find.byKey(const ValueKey('train_next_session_hero')), findsOneWidget);
          expect(find.byKey(const ValueKey('train_start_next_session')), findsOneWidget);
          final hero = find.byKey(const ValueKey('train_next_session_hero'));
          expect(find.descendant(of: hero, matching: find.text('Rutina 0')), findsOneWidget);
          expect(find.descendant(of: hero, matching: find.byTooltip('Opciones de Rutina 0')), findsNothing);
          expect(find.byKey(const ValueKey('train_open_planning')), findsOneWidget);
          expect(find.byKey(const ValueKey('train_open_manage')), findsOneWidget);
          expect(find.byKey(const ValueKey('train_open_library')), findsOneWidget);
          expect(find.byKey(const ValueKey('train_open_gyms')), findsOneWidget);
          expect(find.byKey(const ValueKey('train_open_tools')), findsOneWidget);
          await tester.scrollUntilVisible(find.byKey(const ValueKey('train_routine_r0')), 160);
          expect(find.byKey(const ValueKey('train_routine_r0')), findsOneWidget);
          expect(find.byTooltip('Iniciar Rutina 0'), findsNothing);
          expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }

  testWidgets('Añadir opens contextual choices and cancellation preserves program', (tester) async {
    await _pumpTrain(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(RoutinesPage)));
    final before = container.read(activeTrainingProgramProvider);
    await tester.ensureVisible(find.text('Añadir'));
    await tester.tap(find.text('Añadir'));
    await tester.pumpAndSettle();
    expect(find.text('Crear nueva rutina'), findsOneWidget);
    expect(find.text('Añadir rutina existente'), findsOneWidget);
    expect(find.text('Usar una plantilla'), findsOneWidget);
    expect(find.text('Editar programa'), findsNothing);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(container.read(activeTrainingProgramProvider), same(before));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('routine card opens read-only detail without editor', (tester) async {
    await _pumpTrain(tester);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('train_routine_r0')), 160);
    final card = find.byKey(const ValueKey('train_routine_r0'));
    await tester.tap(find.descendant(of: card, matching: find.text('Rutina 0')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Rutina 0'), findsOneWidget);
    expect(find.text('No hay ejercicios en esta rutina.'), findsOneWidget);
    expect(find.text('Editar Rutina'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(RoutinesPage), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Retos uses one dedicated historical views route and no duplicate activity shortcuts', (tester) async {
    await _pumpTrain(tester);
    final entry = find.byKey(const ValueKey('train_open_reviews'));
    await tester.ensureVisible(entry);
    expect(entry, findsOneWidget);
    expect(find.byKey(const ValueKey('train_open_cardio')), findsNothing);
    expect(find.byKey(const ValueKey('train_open_activity_history')), findsNothing);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(ActivityReviewPeriodsPage), findsOneWidget);
    expect(find.text('Todavía no hay períodos guardados.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tools opens a dedicated route without starting a workout',(tester) async{
    await _pumpTrain(tester);
    final access=find.byKey(const ValueKey('train_open_tools'));
    await tester.ensureVisible(access);
    await tester.tap(access);
    await tester.pumpAndSettle();
    expect(find.byType(TrainingToolsPage), findsOneWidget);
    expect(find.text('Calculadora 1RM'),findsOneWidget);
    await tester.tap(find.text('Discos'));
    await tester.pumpAndSettle();
    expect(find.text('Calculadora de discos'),findsOneWidget);
    await tester.tap(find.text('Tiempo'));
    await tester.pumpAndSettle();
    expect(find.text('Temporizador'),findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(TrainingToolsPage),findsNothing);
    expect(find.byType(RoutinesPage),findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('hero has one large primary action and routine menu stays in list', (tester) async {
    await _pumpTrain(tester);
    final hero = find.byKey(const ValueKey('train_next_session_hero'));
    final menu = find.descendant(of: hero, matching: find.byTooltip('Opciones de Rutina 0'));
    final start = find.byKey(const ValueKey('train_start_next_session'));
    expect(menu, findsNothing);
    expect(start, findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('train_routine_r1')), 160);
    final card = find.byKey(const ValueKey('train_routine_r1'));
    final cardMenu = find.descendant(of: card, matching: find.byTooltip('Opciones de Rutina 1'));
    final play = find.descendant(of: card, matching: find.byTooltip('Iniciar Rutina 1'));
    expect(tester.getCenter(cardMenu).dy, closeTo(tester.getCenter(play).dy, 1));
    for (final control in [cardMenu, play]) {
      expect(tester.getSize(control).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(control).width, greaterThanOrEqualTo(48));
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('rest hero only announces tomorrow; routine remains in full list', (tester) async {
    await _pumpTrain(tester, rest: true);
    final hero = find.byKey(const ValueKey('train_next_session_hero'));
    expect(find.text('Día de descanso'), findsOneWidget);
    expect(find.descendant(of: hero, matching: find.byType(PopupMenuButton<String>)), findsNothing);
    expect(find.byKey(const ValueKey('train_start_next_session')), findsNothing);
    expect(find.byKey(const ValueKey('train_routine_r0')), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('train_routine_r4')), 160);
    expect(find.byKey(const ValueKey('train_show_all_routines')), findsNothing);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('train_routine_r0')), -160);
    expect(find.byKey(const ValueKey('train_routine_r0')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final style in AppUiStyle.values) {
    for (final font in AppFontFamily.values) {
      testWidgets('compact layout supports $style / $font with enlarged text and OLED', (tester) async {
        await _pumpTrain(tester, width: 320, scale: 1.6, oled: true, style: style, font: font);
        expect(find.byKey(const ValueKey('train_start_next_session')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }

  testWidgets('every routine is reachable without an expansion button',
      (tester) async {
    await _pumpTrain(tester);
    for (final id in ['r0', 'r1', 'r2', 'r3', 'r4']) {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey('train_routine_$id')), 160);
      expect(find.byKey(ValueKey('train_routine_$id')), findsOneWidget);
    }
    await tester.scrollUntilVisible(find.byKey(const ValueKey('train_routine_r0')), -160);
    expect(find.byKey(const ValueKey('train_routine_r0')), findsOneWidget);
    expect(find.byKey(const ValueKey('train_show_all_routines')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('featured routine menu contains only routine actions', (tester) async {
    await _pumpTrain(tester);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('train_routine_r0')), 160);
    await tester.tap(find.byTooltip('Opciones de Rutina 0'));
    await tester.pumpAndSettle();
    for (final label in ['Editar', 'Nota', 'Duplicar', 'Quitar del programa', 'Cambiar posición']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Adaptar planificación'), findsNothing);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('adaptation has a separate action view and cancellation keeps the plan',
      (tester) async {
    await _pumpTrain(tester, clock: DateTime(2026,11,26,9));
    final container = ProviderScope.containerOf(tester.element(find.byType(RoutinesPage)));
    final original = container.read(activeTrainingProgramProvider);
    await tester.tap(find.byKey(const ValueKey('train_open_planning')));
    await tester.pumpAndSettle();
    expect(find.text('No puedo entrenar hoy'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('adaptive_open_actions')));
    await tester.pumpAndSettle();
    expect(find.text('DISPONIBILIDAD'), findsOneWidget);
    expect(find.byKey(const ValueKey('adaptive_week_progress')), findsNothing);
    await tester.tap(find.text('No puedo entrenar hoy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descansar hoy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(container.read(activeTrainingProgramProvider), same(original));
    expect(find.text('DISPONIBILIDAD'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver a planificación'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('adaptive_week_progress')), findsOneWidget);
    expect(find.text('No puedo entrenar hoy'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an active workout is the only primary action; other starts stay hidden',
      (tester) async {
    await _pumpTrain(tester, active: true);
    expect(find.byKey(const ValueKey('train_resume_workout')), findsOneWidget);
    expect(find.byKey(const ValueKey('train_start_next_session')), findsNothing);
    expect(find.text('Continuar sesión'), findsOneWidget);
    expect(find.text('Iniciar'), findsNothing);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('train_routine_r0')), 160);
    expect(find.byKey(const ValueKey('train_routine_r0')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('completed today stays featured without suggesting another start', (tester) async {
    await _pumpTrain(tester, completed: true);
    expect(find.text('FINALIZADO HOY'), findsOneWidget);
    expect(find.byKey(const ValueKey('train_view_completed')), findsOneWidget);
    expect(find.byKey(const ValueKey('train_edit_session_note')), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('train_view_completed')));
    await tester.tap(find.byKey(const ValueKey('train_view_completed')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar,'Detalle de entrenamiento'),findsOneWidget);
    expect(find.byKey(const ValueKey('train_edit_session_note')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('train_start_next_session')), findsNothing);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('train_routine_r0')), 160);
    expect(find.byKey(const ValueKey('train_routine_r0')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('flexible planning uses rotation without named weekdays', (tester) async {
    await _pumpTrain(tester);
    await tester.tap(find.byKey(const ValueKey('train_open_planning')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar,'Planificación flexible'), findsOneWidget);
    expect(find.text('Orden de rotación'), findsOneWidget);
    expect(find.byKey(const ValueKey('adaptive_week_progress')), findsOneWidget);
    expect(find.byKey(const ValueKey('adaptive_next_week')), findsOneWidget);
    expect(find.byKey(const ValueKey('adaptive_open_actions')), findsOneWidget);
    expect(find.text('Lunes'), findsNothing);
    expect(find.text('Descanso'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('planning omission persists only after confirmation and can be restored', (tester) async {
    await _pumpTrain(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(RoutinesPage)));
    final original = container.read(activeTrainingProgramProvider)!;
    await tester.tap(find.byKey(const ValueKey('train_open_planning')));
    await tester.pumpAndSettle();
    expect(find.byType(AdaptivePlanningSheet), findsOneWidget);
    expect(ProviderScope.containerOf(tester.element(find.byType(AdaptivePlanningSheet))), same(container));
    await tester.tap(find.byTooltip('Adaptar sesión 1').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Omitir sesión'));
    await tester.pumpAndSettle();
    expect(container.read(activeTrainingProgramProvider), same(original));
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(find.text('Omitida'), findsOneWidget);
    final program = container.read(activeTrainingProgramProvider)!;
    expect(program.completions, isEmpty);
    expect(ProgramAdaptationPolicy.current(program).first.status, PlanOccurrenceStatus.omitted);
    final restoreAction = find.byTooltip('Adaptar sesión 1');
    await tester.ensureVisible(restoreAction);
    await tester.pumpAndSettle();
    expect(restoreAction.hitTestable(), findsOneWidget);
    await tester.tap(restoreAction.hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restaurar sesión'));
    await tester.pumpAndSettle();
    expect(ProgramAdaptationPolicy.current(container.read(activeTrainingProgramProvider)!).first.status, PlanOccurrenceStatus.omitted);
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(find.text('Omitida'), findsNothing);
    final restored = container.read(activeTrainingProgramProvider)!;
    expect(restored.completions, isEmpty);
    expect(ProgramAdaptationPolicy.current(restored).first.status, PlanOccurrenceStatus.pending);
    await tester.tap(find.byTooltip('Cerrar planificación').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(RoutinesPage), findsOneWidget);
    expect(find.byType(AdaptivePlanningSheet), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Entrenar opens the gym registry directly without a session',(tester)async{
    await _pumpTrain(tester);
    final gym=find.byKey(const ValueKey('train_open_gyms'));
    await tester.ensureVisible(gym);
    await tester.tap(gym);
    await tester.pumpAndSettle();
    expect(find.byType(GymProfilesPage),findsOneWidget);
    expect(find.text('Añadir gimnasio'),findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Programas opens management directly and reuses template catalog',
      (tester) async {
    await _pumpTrain(tester);
    final access=find.byKey(const ValueKey('train_open_manage'));
    await tester.ensureVisible(access);
    await tester.tap(access);
    await tester.pumpAndSettle();
    expect(find.byType(TrainingProgramsPage), findsOneWidget);
    expect(find.byKey(const ValueKey('train_manage_templates')), findsOneWidget);
    expect(find.byKey(const ValueKey('create_training_plan')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('train_manage_templates')));
    await tester.pumpAndSettle();
    expect(find.byType(RoutineTemplatesPage),findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(TrainingProgramsPage),findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(RoutinesPage),findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('No active program keeps the creation action and program catalog',
      (tester) async {
    await _pumpTrain(tester, hasProgram: false);
    expect(find.byKey(const ValueKey('train_next_session_hero')), findsNothing);
    final access=find.byKey(const ValueKey('train_open_manage'));
    await tester.ensureVisible(access);
    await tester.tap(access);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('create_training_plan')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton,'Crear programa'),findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('catalog filter draft closes without applying and chips remove applied filters', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        userExperienceProfileProvider.overrideWith(_Profile.new),
        settingsProvider.overrideWith(_TrainSettings.new),
      ],
      child: const MaterialApp(home: RoutineTemplatesPage()),
    ));
    await tester.pumpAndSettle();

    final filter = find.byTooltip('Filtros (0 activos)');
    final catalogScroll = find.descendant(
      of: find.byKey(const PageStorageKey('program_catalog_scroll')),
      matching: find.byWidgetPredicate((widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down),
    );
    expect(catalogScroll, findsOneWidget);
    await tester.scrollUntilVisible(filter, 140, scrollable: catalogScroll);
    await tester.ensureVisible(filter);
    await tester.pumpAndSettle();
    // Two rapid invocations before the first route has rendered must not stack.
    final open = tester.widget<AppFilterButton>(find.byType(AppFilterButton));
    open.onPressed();
    open.onPressed();
    await tester.pumpAndSettle();
    expect(find.text('Filtros de plantillas', skipOffstage: false), findsOneWidget);
    final beginner = find.byKey(const ValueKey('template_level_Principiante'));
    await tester.ensureVisible(beginner);
    await tester.tap(beginner);
    await tester.pumpAndSettle();
    expect(find.text('1 filtro activo'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(filter, findsOneWidget);
    expect(find.byType(InputChip), findsNothing);

    await tester.tap(filter);
    await tester.pumpAndSettle();
    await tester.ensureVisible(beginner);
    await tester.tap(beginner);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aplicar filtros'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Filtros (1 activo)'), findsOneWidget);
    final applied = find.widgetWithText(InputChip, 'Principiante');
    expect(applied, findsOneWidget);
    await tester.ensureVisible(applied);
    await tester.pumpAndSettle();
    expect(tester.widget<InputChip>(applied).onDeleted, isNotNull);
    await tester.tap(find.byTooltip('Quitar Principiante'));
    await tester.pumpAndSettle();
    expect(filter, findsOneWidget);
    expect(applied, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
