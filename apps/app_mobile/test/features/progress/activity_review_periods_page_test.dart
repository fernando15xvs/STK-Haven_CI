import 'package:core/domain/models/activity_review_period.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/cardio/domain/cardio_record.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/profile/data/settings_repository.dart';
import 'package:core/features/progress/application/calendar_heatmap_calculator.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/progress/presentation/pages/activity_review_periods_page.dart';

class _MemorySettings implements SettingsRepository {
  SettingsState settings;
  _MemorySettings([this.settings = const SettingsState()]);

  @override
  SettingsState getSettings() => settings;

  @override
  Future<void> saveSettings(SettingsState value) async {
    settings = value;
  }
}

WorkoutSession _cardio(String id, DateTime date) => WorkoutSession(
  id: id, routineNameSnapshot: 'Registro $id',
  startedAt: date.subtract(const Duration(minutes: 1)), finishedAt: date,
  durationSeconds: 60, exercises: const [],
  cardioRecords: [
    CardioRecord(id: 'record', machine: CardioMachineSnapshot(
      type: CardioMachineType.other, displayName: id), summaryDurationSeconds: 60),
  ],
);

void main() {
  testWidgets('saved view can be created edited and removed', (tester) async {
    final repo = _MemorySettings();
    await tester.pumpWidget(ProviderScope(overrides: [
      settingsRepositoryProvider.overrideWithValue(repo),
    ], child: const MaterialApp(home: ActivityReviewPeriodsPage())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nuevo período'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Mi revisión');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.settings.activityReviewPeriods.single.name, 'Mi revisión');
    final id = repo.settings.activityReviewPeriods.single.id;

    await tester.tap(find.byTooltip('Opciones de Mi revisión'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Revisión editada');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.settings.activityReviewPeriods.single.id, id);
    expect(repo.settings.activityReviewPeriods.single.name, 'Revisión editada');

    await tester.tap(find.byTooltip('Opciones de Revisión editada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(find.text('Tus registros de actividad se conservarán.'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();
    expect(repo.settings.activityReviewPeriods, isEmpty);
    expect(find.text('Todavía no hay períodos guardados.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved period opens original cardio records within its dates', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final period = ActivityReviewPeriod.create(id: 'review', name: 'Diciembre',
      fromDay: DateTime(2026, 12, 1), throughDay: DateTime(2026, 12, 3),
      now: DateTime(2026, 12, 4))!;
    final repo = _MemorySettings(SettingsState(activityReviewPeriods: [period]));
    final history = ActivityHistory.fromSessions([], now: DateTime(2026, 12, 4));
    final records = [
      _cardio('fuera', DateTime(2026, 12, 4, 12)),
      _cardio('dentro', DateTime(2026, 12, 3, 23, 59)),
    ];
    await tester.pumpWidget(ProviderScope(overrides: [
      settingsRepositoryProvider.overrideWithValue(repo),
      activityHistoryProvider.overrideWith((ref) => history),
      cardioHistoryProvider.overrideWith((ref) => Stream.value(records)),
    ], child: const MaterialApp(home: ActivityReviewPeriodsPage())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Diciembre'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Consultar cardio del período'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dentro/record')), findsOneWidget);
    expect(find.byKey(const ValueKey('fuera/record')), findsNothing);
    await tester.tap(find.text('Restablecer filtros'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fuera/record')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
