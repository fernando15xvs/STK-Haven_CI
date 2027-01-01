import 'package:core/features/cardio/domain/cardio_record.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/cardio/presentation/cardio_log_page.dart';

void main() {
  testWidgets('history tile retains actual console units and stored machine identity', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    var edits = 0;
    var deletes = 0;
    final record = CardioRecord(
      id: 'record',
      machine: CardioMachineSnapshot(
        type: CardioMachineType.other,
        displayName: 'Equipo registrado en el gimnasio',
        gymNameSnapshot: 'Ubicación original',
      ),
      summaryDurationSeconds: 12,
      summaryReadings: {
        CardioMetric.distance: CardioReading(unit: CardioUnit.miles, value: 1),
      },
      segments: [
        CardioSegmentRecord(id: 'segment', durationSeconds: 12),
      ],
    );
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(body: SingleChildScrollView(child: CardioRecordTile(
        record: record,
        onEdit: () => edits++,
        onDelete: () => deletes++,
      ))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Equipo registrado en el gimnasio'), findsOneWidget);
    expect(find.text('Ubicación original'), findsOneWidget);
    expect(find.text('Distancia: 1,0 mi'), findsOneWidget);
    expect(find.textContaining('Velocidad:'), findsNothing);
    expect(find.text('0 min 12 s'), findsOneWidget);
    await tester.tap(find.byTooltip('Opciones de registro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar registro'));
    await tester.pumpAndSettle();
    expect(edits, 1);
    expect(deletes, 0);
    await tester.tap(find.byTooltip('Opciones de registro'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar registro'));
    await tester.pumpAndSettle();
    expect(deletes, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('read-only tile does not fabricate missing metrics or offer editing', (tester) async {
    final record = CardioRecord(
      id: 'record',
      machine: CardioMachineSnapshot(type: CardioMachineType.other),
      segments: [CardioSegmentRecord(id: 'segment', durationSeconds: 12)],
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: CardioRecordTile(record: record)),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Distancia:'), findsNothing);
    expect(find.textContaining('Velocidad:'), findsNothing);
    expect(find.byTooltip('Opciones de registro'), findsNothing);
    expect(find.text('1 tramo registrado'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long cardio history builds only nearby sessions', (tester) async {
    final entries = List.generate(60, (i) {
      final date = DateTime(2026, 1, 1).add(Duration(days: 100 - i));
      final record = CardioRecord(
        id: 'record-$i',
        machine: CardioMachineSnapshot(
          type: CardioMachineType.other,
          displayName: 'Equipo de prueba $i',
        ),
        summaryDurationSeconds: 12,
      );
      return WorkoutSession(
        id: 'cardio-$i',
        routineNameSnapshot: 'Cardio',
        startedAt: date.subtract(const Duration(seconds: 12)),
        finishedAt: date,
        durationSeconds: 12,
        exercises: const [],
        cardioRecords: [record],
      );
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [cardioHistoryProvider.overrideWith((ref) => Stream.value(entries))],
      child: const MaterialApp(home: CardioLogPage()),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(find.text('Equipo de prueba 59'), findsNothing);
    expect(tester.widgetList(find.byType(CardioRecordTile)).length, lessThan(60));
    expect(tester.takeException(), isNull);
  });
}
