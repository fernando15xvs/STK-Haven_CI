import 'dart:io';

import 'package:core/features/faith/application/reflection_journal_provider.dart';
import 'package:core/features/faith/data/reflection_journal_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/faith/presentation/pages/reflection_history_page.dart';
import 'package:intl/date_symbol_data_local.dart';

class _Journal extends ReflectionJournalNotifier {
  @override
  List<ReflectionJournalEntry> build() => [
    ReflectionJournalEntry(id: 'saved', createdAt: DateTime(2026, 11, 30),
      mood: 'Agradecido', verseReference: 'Mateo 11:28-30',
      verseText: 'Un pasaje para reflexionar.', note: 'Mi nota personal'),
  ];
}

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  test('reflection routes share one save and chapter path', () {
    final daily = File('lib/features/faith/presentation/pages/daily_verse_page.dart').readAsStringSync();
    final reader = File('lib/features/faith/presentation/pages/bible_reader_page.dart').readAsStringSync();
    final history = File('lib/features/faith/presentation/pages/reflection_history_page.dart').readAsStringSync();
    final profile = File('lib/features/profile/presentation/pages/profile_settings_page.dart').readAsStringSync();
    expect(daily.split('.saveVerse(').length - 1, 1);
    expect(daily.split('onReadChapter:').length - 1, 1);
    expect(daily, isNot(contains('favoritesProvider')));
    expect(reader, contains('onceAcrossDays: true'));
    expect(reader, isNot(contains('favoritesProvider')));
    expect(profile, isNot(contains('const ReflectionHistoryPage()')));
    expect(daily, contains('const ReflectionHistoryPage()'));
    expect(daily, contains("widget.openDailyMessage ? 'General'"));
    expect(history, contains('maxLines: expanded ? null : 3'));
    expect(history, contains('accentSelection: true'));
    expect(history, contains('PremiumCard('));
    expect(history, contains('Cargar más reflexiones'));
    expect(history, contains('ScrollViewKeyboardDismissBehavior.onDrag'));
  });

  for (final brightness in Brightness.values) {
    for (final width in [320.0, 390.0]) {
      testWidgets('reflection search reflows at $width and $brightness', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(ProviderScope(
          overrides: [reflectionJournalProvider.overrideWith(_Journal.new)],
          child: MaterialApp(
            theme: ThemeData(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const ReflectionHistoryPage(),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text('Mis reflexiones'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.enterText(find.byType(TextField), 'sin coincidencias');
        await tester.pumpAndSettle();
        expect(find.text('No hay reflexiones que coincidan con estos filtros.'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.enterText(find.byType(TextField), 'nota personal');
        await tester.pumpAndSettle();
        expect(find.text('1 reflexión'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

