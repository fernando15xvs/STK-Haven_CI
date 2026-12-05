import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:core/domain/models/appearance_settings.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/theme/components/app_date_picker.dart';
import 'package:gym_tracker/core/theme/components/app_menu_label.dart';
import 'package:gym_tracker/core/theme/components/app_rating_selector.dart';

void main() {
  test('production mobile menus and calendar use one shared entry point', () {
    for (final file in Directory('lib').listSync(recursive:true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final source=file.readAsStringSync();
      if (!file.path.endsWith('app_context_menu.dart')) {
        expect(RegExp(r'\bPopupMenuButton\s*<').hasMatch(source),isFalse,reason:file.path);
      }
      if (!file.path.endsWith('app_date_picker.dart')) {
        expect(RegExp(r'\bshow(?:Date|DateRange|Time)Picker\s*\(').hasMatch(source),isFalse,reason:file.path);
      }
    }
  });

  testWidgets('date picker is Spanish, Monday first, bounded and cancellable', (tester) async {
    DateTime? selected;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('es','PE'),
      supportedLocales: const [Locale('es','PE'),Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppearanceTheme.build(const AppearanceSettings(),Brightness.light),
      home: Scaffold(body: Builder(builder:(context)=>TextButton(
        onPressed: () async {
          selected=await AppDatePicker.show(context:context,
            initialDate:DateTime(2026,12,2),firstDate:DateTime(2026,11,1),lastDate:DateTime(2026,12,1));
        }, child:const Text('Fecha')))),
    ));
    await tester.tap(find.text('Fecha'));
    await tester.pumpAndSettle();
    final calendar=find.byType(CalendarDatePicker);
    expect(calendar,findsOneWidget);
    expect(MaterialLocalizations.of(tester.element(calendar)).firstDayOfWeekIndex,1);
    expect(find.text('Cancelar'),findsOneWidget);
    expect(find.text('Aceptar'),findsOneWidget);
    expect(find.text('Cancel'),findsNothing);
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(selected,DateTime(2026,12,1));
    await tester.tap(find.text('Fecha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(selected,isNull);
    expect(tester.takeException(),isNull);
  });

  testWidgets('short contextual menu uses fast/reduced-motion policy and selects once', (tester) async {
    var selected=0;
    await tester.pumpWidget(MaterialApp(
      theme:AppearanceTheme.build(const AppearanceSettings(),Brightness.dark),
      builder:(context,child)=>MediaQuery(data:MediaQuery.of(context).copyWith(disableAnimations:true),child:child!),
      home:Scaffold(body:AppContextMenu<int>(tooltip:'Agua',
        onSelected:(v)=>selected+=v,itemBuilder:(_)=>const [
          PopupMenuItem(value:250,child:AppMenuLabel(icon:Icons.water_drop_outlined,label:'+250 ml')),
          PopupMenuItem(value:750,child:AppMenuLabel(icon:Icons.water_drop_outlined,label:'+750 ml')),
        ])),
    ));
    final popup=tester.widget<PopupMenuButton<int>>(find.byType(PopupMenuButton<int>));
    expect(popup.popUpAnimationStyle?.duration,Duration.zero);
    await tester.tap(find.byTooltip('Agua'));
    await tester.pumpAndSettle();
    expect(find.text('+250 ml'),findsOneWidget);
    await tester.tap(find.text('+250 ml'));
    await tester.pumpAndSettle();
    expect(selected,250);
    expect(tester.takeException(),isNull);
  });

  testWidgets('recovery scale retains original 1-5 meaning for reversed questions', (tester) async {
    int? result;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(
      builder:(context,change)=>AppRatingSelector(icon:Icons.psychology_alt_outlined,
        label:'Estrés',low:'Bajo',high:'Muy alto',reverse:true,value:result,
        onChanged:(v)=>change(()=>result=v)),
    ))));
    await tester.tap(find.byKey(const ValueKey('recovery_rating_Estrés_5')));
    await tester.pumpAndSettle();
    expect(result,5);
    expect(find.text('Desfavorable'),findsNothing);
    Color selectedColor(int value){
      final rating=find.byKey(ValueKey('recovery_rating_Estrés_$value'));
      final tile=find.descendant(of:rating,matching:find.byType(AnimatedContainer));
      return (tester.widget<AnimatedContainer>(tile).decoration! as BoxDecoration).color!;
    }
    final accent=AppColors.of(tester.element(find.byType(AppRatingSelector))).primary;
    expect(selectedColor(5),accent);
    await tester.tap(find.byKey(const ValueKey('recovery_rating_Estrés_1')));
    await tester.pumpAndSettle();
    expect(result,1);
    expect(find.text('Favorable'),findsNothing);
    expect(selectedColor(1),accent);
    expect(tester.takeException(),isNull);
  });
}
