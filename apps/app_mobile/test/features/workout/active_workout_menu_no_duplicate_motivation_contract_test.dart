import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('active workout overflow menu keeps tools, not duplicate Motivation', () {
    final source = File(
      'lib/features/workout/presentation/active_workout_page_content.dart',
    ).readAsStringSync();
    final start = source.indexOf("tooltip: 'Opciones del entrenamiento'");
    final end = source.indexOf('body: Column(', start);

    expect(start, greaterThan(0));
    expect(end, greaterThan(start));
    final menu = source.substring(start, end);
    expect(menu, contains("value: 'supersets'"));
    expect(menu, contains("value: 'plates'"));
    expect(menu, contains("value: 'discard'"));
    expect(menu, isNot(contains("value: 'motivation'")));
    expect(menu, isNot(contains("title: Text('STK Motivation')")));
    expect(menu, isNot(contains("case 'motivation':")));
    expect(source, contains('WorkoutFinishAction(onPressed:'));
    expect(menu, isNot(contains("value: 'focus'")));
  });

  test('Motivation remains accessible from plus and playing mini-player', () {
    final home = File(
      'lib/features/home/presentation/pages/home_screen.dart',
    ).readAsStringSync();
    final workout = File(
      'lib/features/workout/presentation/active_workout_page_content.dart',
    ).readAsStringSync();

    // The dock returns the selected destination through the guarded modal
    // result, then the shell pushes it. Keep checking the real route mapping
    // rather than requiring the removed overlay helper.
    expect(home, contains(RegExp(
      r"QuickAccessOption\(icon: Icons\.headphones_outlined,\s*label: 'Motivation',\s*"
      r"onTap: \(\) => QuickAccessMenu\.dismiss<Widget>\(routeContext, const MotivationPage\(\)\)\)",
    )));
    expect(home, contains('destination = await QuickAccessMenu.open<Widget>('));
    expect(home, contains('if (!mounted || destination == null) return;'));
    expect(home, contains('final page = destination;'));
    expect(home, contains('await Navigator.push(context, MaterialPageRoute(builder: (_) => page));'));
    expect(home, contains('const MotivationHomeMiniPlayer()'));
    expect(workout, contains(
      'const MotivationMiniPlayer(showLauncherWhenEmpty: false)',
    ));
    expect(workout, isNot(contains(
      "import 'package:gym_tracker/features/motivation/presentation/"
      "motivation_page.dart';",
    )));
  });
}
