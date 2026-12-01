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

WorkoutSession _session(String id,DateTime finish)=>WorkoutSession(
  id:id,routineNameSnapshot:'Sesión $id',
  startedAt:finish.subtract(const Duration(minutes:45)),
  finishedAt:finish,durationSeconds:2700,exercises:const []);

void main(){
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
    await tester.scrollUntilVisible(find.text('nov 2026'),180);
    await tester.tap(find.text('nov 2026'));
    await tester.pumpAndSettle();
    expect(find.text('30'),findsOneWidget);
    await tester.tap(find.text('30'));
    await tester.pumpAndSettle();
    expect(find.text('Sesión actual'),findsOneWidget);
    await tester.tap(find.text('Sesión actual'));
    await tester.pumpAndSettle();
    expect(find.text('Sesión actual'),findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('activity_year_2024')),250);
    expect(find.text('2024'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
}
