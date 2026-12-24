import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final dashboard = File(
    'lib/features/home/presentation/pages/dashboard_page.dart',
  );
  final recovery = File(
    'lib/features/home/presentation/widgets/recovery_check_in_card.dart',
  );

  test('H01-H04 Inicio owns no next-workout hero; preserves completed history', () {
    final source = dashboard.readAsStringSync();
    expect(source, isNot(contains('Icons.bolt')));
    expect(source, contains('if (activeWorkout.isActive)'));
    expect(source, contains('_CompactActiveWorkoutAccess('));
    final shortcut = File(
      'lib/features/home/presentation/widgets/home_training_shortcut.dart',
    ).readAsStringSync();
    expect(source, contains('HomeTrainingShortcut('));
    expect(shortcut, contains("ValueKey('home_continue_workout')"));
    expect(source, isNot(contains("ValueKey('home_open_train')")));
    expect(source, isNot(contains('widget.onOpenTrain')));
    expect(source, contains("SectionHeading(title:'Recuperación')"));
    expect(source, isNot(contains('_TodayRoutineCard(')));
    expect(source, isNot(contains('_ActiveWorkoutHero(')));
    expect(source, isNot(contains('SIGUIENTE SESIÓN')));
    expect(source, isNot(contains('_CompletedTodayCard(')));
    expect(source, isNot(contains('WeeklyActivityCard(')));
    expect(source, contains('completedToday: null'));
    expect(source, contains('RecentWorkoutDetails.show(context, lastWorkout, weightUnit)'));
  });

  test('H02-H03 reflection respects faith controls and uses one real navigation', () {
    final s = dashboard.readAsStringSync();
    final a = s.indexOf('class _DailyMessageCard extends ConsumerWidget');
    final b = s.indexOf('class _CompactActiveWorkoutAccess extends StatelessWidget', a);
    expect(a, greaterThan(0));
    expect(b, greaterThan(a));
    final section = s.substring(a, b);
    expect(s, contains('if (faithEnabled && settings.showDailyVerse)'));
    expect(section, contains('maxLines: 4,'));
    expect(section, contains('TextOverflow.ellipsis'));
    expect(section, contains('stateAsync.when('));
    expect(section, contains('loadingCard(providerError: true)'));
    expect(section, contains('ref.invalidate(dailyVerseProvider)'));
    expect(section, contains('const DailyVersePage(openDailyMessage: true)'));
    expect(section.split('const DailyVersePage(openDailyMessage: true)').length - 1, 1);
    expect(section, isNot(contains("'MENSAJE DE HOY'")));
    expect(section, isNot(contains("const Text('Leer completo')")));
  });

  test('H05-H06 quick check-in has accurate context after completed workout', () {
    final home = dashboard.readAsStringSync();
    final card = recovery.readAsStringSync();
    expect(home, contains('RecoveryCheckInTiming.active'));
    expect(home, contains('RecoveryCheckInTiming.completed'));
    expect(home, contains('RecoveryCheckInTiming.planned'));
    expect(card, contains('Registra cómo te sientes después de entrenar.'));
    expect(card, contains('Revisa cómo te sientes durante tu sesión.'));
    expect(card, contains('Check-in rápido · 20 segundos'));
    expect(card, contains('if (compact) {'));
    expect(card, contains("Text('Recuperación de hoy'"));
    expect(card, contains('recoveryDisplayLabel(checkIn.status)'));
    expect(card, contains("RecoveryStatus.ready => 'Recuperación favorable'"));
    expect(card, contains("RecoveryStatus.moderate => 'Recuperación moderada'"));
    expect(card, contains("RecoveryStatus.low => 'Recuperación baja'"));
    expect(card, contains('checkIn.score'));
    // Existing sheet and trends remain reachable and continue writing
    // through the original provider, not a new duplicate data store.
    expect(card, contains('showRecoveryHistorySheet('));
    expect(card, contains('recoveryProvider.notifier'));
    // The same modal now returns a history destination when requested;
    // its saved-record state is read-only until explicit editing.
    expect(card, contains('await BottomActionSheet.open<String>('));
    expect(card, contains('editing = _record == null || widget.edit;'));
    expect(card, contains('readOnly: true'));
    expect(card, contains('_RecoveryRecordSummary(record: latest'));
    expect(card, contains("Navigator.pop(context, 'edit')"));
    expect(card, contains('date:widget.date,expectedStorage:storage'));
    expect(card, contains('ref.read(recoveryProvider.notifier).recent(limit:null)'));
    expect(card, contains("result == 'history'"));
    expect(card, contains("'TENDENCIA RECIENTE'"));
    expect(card, contains("'Energía'"));
    expect(card, contains("'Sueño'"));
    expect(card, contains("'Estrés'"));
    expect(card, contains("'Fatiga muscular'"));
  });

  test('H07-H08 wellness remains in Home, no duplicate source or layout', () {
    final s = dashboard.readAsStringSync();
    expect(s.split('HomeWellnessLayout(').length-1, 1);
    expect(s, contains('HydrationWidget('));
    expect(s, contains('DailyStepsWidget('));
    expect(s, contains("ValueKey('home_open_nutrition_plan')"));
    expect(s, isNot(contains("'ACTIVIDAD SEMANAL'")));
    expect(s, contains('HomeSleepCard(now: _observedAt)'));
    expect(s, contains('HomeHabitsCard(now: _observedAt)'));
    expect(s, contains('homePreferences?.habitsEnabled == true'));
    expect(s, isNot(contains('            120,')));
    expect(s, contains("label:const Text('Bienestar')"));
    expect(s, contains("SectionHeading(title:'Agua y pasos')"));
    expect(recovery.readAsStringSync(),contains('compact || history.isEmpty'));
  });
}

