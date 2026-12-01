import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:core/domain/models/appearance_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/app_menu_label.dart';
import 'package:gym_tracker/core/theme/components/app_section_selector.dart';

void main() {
  test('popup appearance uses the same surface, radius, border and typography', () {
    for(final style in AppUiStyle.values) {
      for(final brightness in Brightness.values) {
        for(final accent in AppAccent.values) {
          final settings=AppearanceSettings(uiStyle:style,accent:accent);
          final theme=AppearanceTheme.build(settings,brightness);
          final colors=AppColors.from(settings,brightness);
          final tokens=AppUiTokens.from(style);
          final menu=theme.popupMenuTheme;
          expect(menu.color,colors.surface);
          final shape=menu.shape! as RoundedRectangleBorder;
          expect(shape.borderRadius,BorderRadius.circular(tokens.buttonRadius));
          expect(shape.side.color,colors.surfaceBorder);
          expect(menu.surfaceTintColor,Colors.transparent);
          expect(menu.textStyle,theme.textTheme.bodyMedium);
        }
      }
    }
  });

  testWidgets('sections and long menu labels are accessible at 320 dp and 200 percent', (tester) async {
    tester.view.physicalSize=const Size(320,780);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for(final style in AppUiStyle.values) {
      var selected=0;
      await tester.pumpWidget(MaterialApp(theme:AppearanceTheme.build(
        AppearanceSettings(uiStyle:style),Brightness.light),
        home:MediaQuery(data:const MediaQueryData(textScaler:TextScaler.linear(2)),
          child:Scaffold(body:Column(children:[
            StatefulBuilder(builder:(context,setState)=>AppSectionSelector(
              labels:const ['Hábitos','Lectura','Enfoque'],selected:selected,
              onChanged:(value)=>setState(()=>selected=value))),
            AppContextMenu<String>(itemBuilder:(_)=>const [
              PopupMenuItem(value:'discard',child:AppMenuLabel(icon:Icons.delete_outline,
                label:'Descartar entrenamiento',destructive:true)),
            ]),
          ]))),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lectura'));
      await tester.pumpAndSettle();
      expect(selected,1);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      expect(find.text('Descartar entrenamiento'),findsOneWidget);
      expect(tester.takeException(),isNull);
      await tester.tap(find.text('Descartar entrenamiento'));
      await tester.pumpAndSettle();
    }
  });
}
