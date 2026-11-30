import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
void main(){
  test('one editor owns the sleep rating and quick sleep owns duration only',(){
    final path='lib/features/home/presentation/widgets/';
    final check=File('${path}recovery_check_in_card.dart').readAsStringSync();
    final sleep=File('${path}home_sleep_card.dart').readAsStringSync();
    final recovery=File('${path}recovery_history_sheet.dart').readAsStringSync();
    final quick=sleep.substring(sleep.indexOf('class _DurationEditor'),sleep.indexOf('class SleepHistoryPage'));
    expect(check,contains("label:'Calidad del sueño'"));
    expect(check,isNot(contains('saveQuality(')));
    expect(check,isNot(contains('showSleepDiarySheet(')));
    expect(check,contains('date:widget.date,expectedStorage:storage'));
    expect(quick,isNot(contains('Calidad percibida')));
    expect(quick,isNot(contains('saveQuality(')));
    expect(quick,contains('saveNight(date,value,expectedStorage:storage)'));
    expect(quick,contains('BottomActionSheet.adapt('));
    expect(sleep,contains('class SleepSettingsPage'));
    expect(sleep,contains('class SleepHistoryPage'));
    expect(sleep,contains('SleepHistorySnapshot.from('));
    expect(recovery,contains('class RecoveryHistoryPage'));
    expect(recovery,contains('recoveryPerformanceForRangeProvider(filter.range)'));
    expect(recovery,contains('history.entries.take(visible)'));
  });
}
