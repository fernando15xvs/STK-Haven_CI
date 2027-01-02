import 'package:core/domain/models/appearance_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:gym_tracker/core/theme/components/organizer_summary_card.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';

void main() {
  testWidgets('both summaries share a full-width accessible card and actions', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 850);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    for (final style in AppUiStyle.values) {
      for (final showBorders in [false, true]) {
        var opened = '';
        final settings = AppearanceSettings(uiStyle:style, showCardBorders:showBorders);
        final palette = AppColors.from(settings, Brightness.dark);
        await tester.pumpWidget(MaterialApp(
          theme: AppearanceTheme.build(settings, Brightness.dark),
          home: MediaQuery(
            data: const MediaQueryData(size:Size(320,850),textScaler:TextScaler.linear(2)),
            child: Scaffold(body: ListView(padding:const EdgeInsets.all(16),children:[
              OrganizerSummaryCard(actionKey:const ValueKey('planning'), icon:Icons.calendar_month,
                title:'Planificación', name:'Programa con un nombre largo',
                subtitle:'Rotación flexible',detail:'Semana actual',
                onTap:()=>opened='planning'),
              const SizedBox(height:12),
              OrganizerSummaryCard(actionKey:const ValueKey('review'), icon:Icons.flag_outlined,
                title:'Retos',name:'Mi diario de actividad',subtitle:'Último período guardado',
                detail:'1 dic – 25 dic',onTap:()=>opened='review'),
            ])),
          ),
        ));
        await tester.pumpAndSettle();
        final plan = find.byKey(const ValueKey('planning'));
        final review = find.byKey(const ValueKey('review'));
        expect(tester.widget(plan),isA<PremiumCard>());
        expect(tester.widget(review),isA<PremiumCard>());
        expect(tester.getSize(plan).width,tester.getSize(review).width);
        for (final card in [plan, review]) {
          final surface = find.descendant(of:card,matching:find.byType(AnimatedContainer));
          final decoration = tester.widget<AnimatedContainer>(surface).decoration! as BoxDecoration;
          expect((decoration.border! as Border).top.color,
            showBorders?palette.surfaceBorder:Colors.transparent);
        }
        await tester.ensureVisible(plan);
        await tester.tap(plan);
        await tester.pumpAndSettle();
        expect(opened,'planning');
        await tester.ensureVisible(review);
        await tester.tap(review);
        await tester.pumpAndSettle();
        expect(opened,'review');
        expect(tester.takeException(),isNull);
      }
    }
  });
}
