import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:core/domain/models/appearance_settings.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/app_completion_mark.dart';
import 'package:gym_tracker/core/theme/components/app_summary_metrics.dart';

void main() {
  for(final accent in AppAccent.values){
    for(final theme in ['light','dark','oled']){
      testWidgets('shared summary and completion follow $accent / $theme',(tester) async {
        tester.view.physicalSize=const Size(320,780);
        tester.view.devicePixelRatio=1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(
          theme:AppearanceTheme.build(AppearanceSettings(accent:accent,oledBlack:theme=='oled'),
            theme=='light'?Brightness.light:Brightness.dark),
          home:Scaffold(body:MediaQuery(data:const MediaQueryData(textScaler:TextScaler.linear(2)),
            child:const Padding(padding:EdgeInsets.all(16),child:Column(children:[
              AppSummaryMetrics(metrics:[
                AppSummaryMetric(icon:Icons.format_list_numbered,label:'Ejercicios completados',value:'1/2'),
                AppSummaryMetric(icon:Icons.schedule,label:'Duración estimada',value:'Sin estimación'),
              ]),
              AppCompletionMark(key:ValueKey('done'),completed:true),
              AppCompletionMark(key:ValueKey('pending'),completed:false),
            ])))),
        ));
        final colors=AppColors.of(tester.element(find.byType(AppSummaryMetrics)));
        final done=tester.widget<Icon>(find.descendant(of:find.byKey(const ValueKey('done')),matching:find.byType(Icon)));
        final pending=tester.widget<Icon>(find.descendant(of:find.byKey(const ValueKey('pending')),matching:find.byType(Icon)));
        expect(done.color,colors.primary);
        expect(pending.color,colors.textSecondary);
        expect(done.icon,Icons.check_circle_rounded);
        expect(pending.icon,Icons.radio_button_unchecked);
        expect(find.text('Sin estimación'),findsOneWidget);
        expect(tester.takeException(),isNull);
      });
    }
  }
  test('weekday editor adapts circle widths and exposes semantic labels', () {
    final editor = File(
      'lib/features/routines/presentation/pages/create_routine_page.dart',
    ).readAsStringSync();
    final source = File(
      'lib/core/theme/components/app_weekday_selector.dart',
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

  test('completed rows use shared accent mark and no completion fill', () {
    final source=File('lib/features/workout/presentation/active_workout_page_content.dart').readAsStringSync();
    expect(source,contains('AppCompletionMark(completed:done)'));
    expect(RegExp(r'AppCompletionMark\(completed:done\)').allMatches(source).length,2);
    expect(source,isNot(contains('successFaded')));
    expect(source,contains('filled: false'));
  });

  test('saved summary closes to Inicio and honors reduced motion', () {
    final source = File(
      'lib/features/workout/presentation/workout_summary_page.dart',
    ).readAsStringSync();
    expect(source, contains("label: 'VOLVER A INICIO'"));
    expect(source, contains('MediaQuery.disableAnimationsOf(context)'));
  });
}
