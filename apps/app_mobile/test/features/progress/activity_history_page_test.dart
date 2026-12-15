import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/progress/application/calendar_heatmap_calculator.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/progress/presentation/pages/activity_history_page.dart';

class _Settings extends SettingsNotifier {
  @override
  SettingsState build()=>const SettingsState();
}

WorkoutSession _session(String id,DateTime finish,{String? gym})=>WorkoutSession(
  id:id,routineNameSnapshot:'Sesión $id',gymNameSnapshot:gym,
  startedAt:finish.subtract(const Duration(minutes:45)),
  finishedAt:finish,durationSeconds:2700,exercises:const []);

void main(){
  test('gym filtering keeps the observed activity cohort and local day',(){
    final now=DateTime(2026,11,30,19);
    final history=ActivityHistory.fromSessions([
      _session('habitual',DateTime(2026,11,30,18),gym:'Habitual'),
      _session('visita',DateTime(2026,11,30,10),gym:'Visita'),
      _session('antiguo',DateTime(2026,11,29,10)),
      _session('futuro',DateTime(2026,11,30,20),gym:'Visita'),
    ],now:now);
    expect(history.gymNames,['Habitual','Visita']);
    expect(history.forGym(null),same(history));
    expect(history.forGym('Habitual').sessionsOn(now).map((s)=>s.id),['habitual']);
    expect(history.forGym('Visita').sessionsOn(now).map((s)=>s.id),['visita']);
    expect(history.forGym('').totalWorkouts,1);
    expect(history.forGym('missing').totalWorkouts,0);
    expect(history.forGym('missing').asOf,history.asOf);
    expect(history.forGym('Habitual').monthSnapshot(now).totalWorkouts,1);
    expect(history.totalWorkouts,3);
  });

  testWidgets('gym filter uses injected history and carries through month and day',(tester)async{
    final history=ActivityHistory.fromSessions([
      _session('habitual',DateTime(2026,11,30,10),gym:'Habitual'),
      _session('visita',DateTime(2026,11,30,11),gym:'Visita'),
    ],now:DateTime(2026,11,30,12));
    await tester.pumpWidget(ProviderScope(overrides:[
      activityHistoryProvider.overrideWith((ref)=>history),
      settingsProvider.overrideWith(_Settings.new),
    ],child:const MaterialApp(home:ActivityHistoryPage())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Todos los gimnasios'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Visita').last);
    await tester.pumpAndSettle();
    final month=find.text('nov 2026');
    await tester.ensureVisible(month);
    await tester.tap(month);
    await tester.pumpAndSettle();
    final day=find.text('30');
    await tester.ensureVisible(day);
    await tester.tap(day);
    await tester.pumpAndSettle();
    expect(find.text('Sesión visita'),findsOneWidget);
    expect(find.text('Sesión habitual'),findsNothing);
    expect(tester.takeException(),isNull);
  });

  testWidgets('single year displays totals once and expands empty months on demand',(tester) async {
    final history=ActivityHistory.fromSessions([_session('actual',DateTime(2026,11,30,10))],now:DateTime(2026,11,30,12));
    await tester.pumpWidget(ProviderScope(overrides:[
      activityHistoryProvider.overrideWith((ref)=>history),
      settingsProvider.overrideWith(_Settings.new),
    ],child:const MaterialApp(home:ActivityHistoryPage())));
    await tester.pumpAndSettle();
    expect(find.text('Días activos'),findsOneWidget);
    expect(find.text('Sesiones'),findsNothing);
    expect(find.text('Una sesión por día activo'),findsOneWidget);
    expect(find.text('Año más activo'),findsNothing);
    expect(find.text('ene 2026'),findsNothing);
    await tester.tap(find.text('Ver meses sin actividad (10)'));
    await tester.pumpAndSettle();
    expect(find.text('ene 2026'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });

  testWidgets('year sections lazy-load and month opens original session list',(tester)async{
    final history=ActivityHistory.fromSessions([
      _session('anterior',DateTime(2024,2,29,10)),
      _session('actual',DateTime(2026,11,30,10)),
    ],now:DateTime(2026,11,30,12));
    tester.view.devicePixelRatio=1;
    tester.view.physicalSize=const Size(390,844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides:[
      activityHistoryProvider.overrideWith((ref)=>history),
      settingsProvider.overrideWith(_Settings.new),
    ],child:const MaterialApp(home:ActivityHistoryPage())));
    await tester.pumpAndSettle();
    expect(find.text('2026'),findsOneWidget);
    final november = find.text('nov 2026');
    await tester.scrollUntilVisible(november,180);
    await tester.ensureVisible(november);
    await tester.pumpAndSettle();
    expect(november.hitTestable(), findsOneWidget);
    await tester.tap(november.hitTestable());
    await tester.pumpAndSettle();
    final day = find.text('30');
    await tester.scrollUntilVisible(day,120);
    await tester.ensureVisible(day);
    await tester.pumpAndSettle();
    expect(day.hitTestable(),findsOneWidget);
    await tester.tap(day.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Sesión actual'),findsOneWidget);
    await tester.tap(find.text('Sesión actual').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Sesión actual'),findsOneWidget);
    expect(find.widgetWithText(AppBar,'Detalle de entrenamiento'),findsOneWidget);
    expect(find.text('45 min'),findsOneWidget);
    expect(find.text('Duración registrada'),findsOneWidget);
    expect(find.text('0/0'),findsOneWidget);
    expect(find.text('No hay ejercicios registrados.'),findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Detalle de entrenamiento'),findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    final oldYear = find.byKey(const ValueKey('activity_year_2024'));
    await tester.scrollUntilVisible(oldYear,250);
    await tester.ensureVisible(oldYear);
    await tester.pumpAndSettle();
    expect(oldYear.hitTestable(),findsOneWidget);
    expect(find.text('2024'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
}
