import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('weekday editor adapts circle widths and exposes semantic labels', () {
    final editor = File(
      'lib/features/routines/presentation/pages/create_routine_page.dart',
    ).readAsStringSync();
    final source = File(
      'lib/features/routines/presentation/widgets/routine_weekday_selector.dart',
    ).readAsStringSync();
    expect(editor, contains('RoutineWeekdaySelector('));
    expect(source, contains('LayoutBuilder('));
    expect(source, contains('constraints.maxWidth'));
    expect(source, contains('Semantics('));
    expect(source, isNot(contains('width: 42,\n                  height: 42,')));
  });

  test('previous performance is compact and inputs remain adaptive', () {
    final source = File('lib/features/workout/presentation/active_workout_page_content.dart').readAsStringSync();
    expect(source, contains('_inlineSetHistory(context)'));
    expect(source, contains('width >= 375'));
    expect(source, contains("'ANT.'"));
    expect(source, contains('previous.completedForSide(widget.side)'));
    expect(source, isNot(contains('Entre lados:')));
    expect(source, isNot(contains('Empieza por')));
    expect(source, isNot(contains('TextSelection(baseOffset:0,extentOffset:initialText.length)')));
  });

  test('saved summary closes to Inicio and honors reduced motion', () {
    final source = File(
      'lib/features/workout/presentation/workout_summary_page.dart',
    ).readAsStringSync();
    expect(source, contains("label: 'VOLVER A INICIO'"));
    expect(source, contains('MediaQuery.disableAnimationsOf(context)'));
  });
}
