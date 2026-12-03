import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:core/domain/models/appearance_settings.dart';
import 'package:core/core/constants/curated_exercise_catalog.dart';
import 'package:core/features/exercises/application/exercise_library_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/exercises/presentation/widgets/advanced_exercise_filter_sheet.dart';

void main() {
  // Test the actual production frame and accessibility variants, not a copy.
  for(final (width,scale,brightness,oled) in [
    (320.0,2.0,Brightness.dark,true),(390.0,1.0,Brightness.light,false),
    (430.0,1.6,Brightness.dark,false),
  ]){
    testWidgets('unified library draft and anatomy route at $width / $scale',(tester)async{
      tester.view.physicalSize=Size(width,850);
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var committed=const AdvancedExerciseFilterSelection();
      await tester.pumpWidget(MaterialApp(
        theme:AppearanceTheme.build(AppearanceSettings(oledBlack:oled),brightness),
        builder:(context,child)=>MediaQuery(data:MediaQuery.of(context).copyWith(textScaler:TextScaler.linear(scale)),child:child!),
        home:Scaffold(body:Builder(builder:(context)=>TextButton(onPressed:()async{
          final result=await BottomActionSheet.open<AdvancedExerciseFilterSelection>(context:context,
            builder:(_)=>AdvancedExerciseFilterSheet(initialSelection:committed,equipmentOptions:const ['Todos','Polea']));
          if(result!=null)committed=result;
        },child:const Text('Abrir filtros'))))));
      Future<void> tap(Finder finder)async{
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        expect(finder.hitTestable(),findsOneWidget);
        await tester.tap(finder.hitTestable());
        await tester.pumpAndSettle();
      }
      await tap(find.text('Abrir filtros'));
      expect(find.byType(AppFilterSheet),findsOneWidget);
      expect(find.byKey(const Key('facet_movement')),findsNothing);
      final toggle=find.widgetWithText(AppFilterToggle,'Incluir músculos secundarios');
      expect(tester.widget<AppFilterToggle>(toggle).onChanged,isNull);
      await tap(find.byKey(const Key('anatomy_picker_open')));
      expect(find.widgetWithText(AppBar,'Seleccionar músculo'),findsOneWidget);
      await tester.enterText(find.byType(TextField),'Semitendinoso');
      await tester.pumpAndSettle();
      // Dismiss keyboard before selecting the visible taxonomy result.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tap(find.byKey(const Key('anatomy_select_m_semitendinosus')));
      expect(find.byType(AppFilterSheet),findsOneWidget);
      expect(tester.widget<AppFilterToggle>(toggle).onChanged,isNotNull);
      await tap(find.descendant(of:toggle,matching:find.byType(SwitchListTile)));
      await tap(find.text('Filtros avanzados'));
      expect(find.byKey(const Key('facet_movement')),findsOneWidget);
      await tap(find.byKey(const Key('facet_apply')));
      expect(committed.anatomyId,'m_semitendinosus');
      expect(committed.includeSecondary,isTrue);
      expect(committed.activeCount,2);
      await tap(find.text('Abrir filtros'));
      await tap(find.byKey(const Key('facet_clear')));
      expect(committed.activeCount,2);
      await tap(find.byTooltip('Cerrar'));
      expect(committed.activeCount,2);
      expect(tester.takeException(),isNull);
    });
  }
  for(final accent in AppAccent.values){
    for(final (brightness,oled) in [(Brightness.light,false),(Brightness.dark,false),(Brightness.dark,true)]){
      testWidgets('global filter controls inherit ${accent.name} ${brightness.name} OLED=$oled',(tester)async{
        tester.view.physicalSize=const Size(390,850);
        tester.view.devicePixelRatio=1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(theme:AppearanceTheme.build(AppearanceSettings(accent:accent,oledBlack:oled),brightness),
          home:Scaffold(body:Builder(builder:(context)=>TextButton(onPressed:()=>BottomActionSheet.open<void>(context:context,
            builder:(ctx)=>AppFilterSheet(title:'Filtros',activeCount:1,onReset:(){},onApply:()=>Navigator.pop(ctx),
              content:AppFilterSection(title:'Opciones',children:[
                AppFilterChoice(label:const Text('Seleccionado'),selected:true,onSelected:(_){}),
                AppFilterToggle(title:'Activo',value:true,onChanged:(_){}),
              ]))),child:const Text('Abrir'))))));
        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();
        expect(find.text('1 filtro activo'),findsOneWidget);
        expect(tester.getSize(find.byType(AppFilterChoice)).height,greaterThanOrEqualTo(48));
        expect(find.text('Aplicar filtros').hitTestable(),findsOneWidget);
        await tester.tap(find.text('Aplicar filtros').hitTestable());
        await tester.pumpAndSettle();
        expect(find.text('Abrir'),findsOneWidget);
        expect(tester.takeException(),isNull);
      });
    }
  }

  testWidgets('advanced filters remain usable at 320px and clear safely',
      (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var selected = const AdvancedExerciseFilterSelection();

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              final next = await showModalBottomSheet<
                  AdvancedExerciseFilterSelection>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => FractionallySizedBox(
                  heightFactor: 0.84,
                  child: AdvancedExerciseFilterSheet(
                    initialSelection: selected,
                  ),
                ),
              );
              if (next != null) selected = next;
            },
            child: const Text('Abrir filtros'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Abrir filtros'));
    await tester.pumpAndSettle();
    expect(find.text('Filtros avanzados'), findsOneWidget);
    expect(find.byType(AppFilterField<ExerciseMovementCategory?>),findsOneWidget);

    await tester.tap(find.byKey(const Key('facet_movement')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Empuje horizontal').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('facet_difficulty')));
    await tester.tap(find.byKey(const Key('facet_difficulty')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Principiante').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('facet_apply')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('facet_apply')));
    await tester.pumpAndSettle();

    expect(selected.movementCategory,
        ExerciseMovementCategory.horizontalPush);
    expect(selected.difficulty, 'Principiante');
    expect(selected.activeCount, 2);

    await tester.tap(find.text('Abrir filtros'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('facet_clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('facet_clear')));
    await tester.pumpAndSettle();
    expect(selected.movementCategory, ExerciseMovementCategory.horizontalPush);
    expect(find.text('Filtros avanzados'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(selected.activeCount,2);
    await tester.tap(find.text('Abrir filtros'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('facet_clear')));
    await tester.tap(find.byKey(const Key('facet_clear')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('facet_apply')));
    await tester.tap(find.byKey(const Key('facet_apply')));
    await tester.pumpAndSettle();
    expect(selected.movementCategory, isNull);
    expect(selected.difficulty, ExerciseLibraryFilter.allOption);
    expect(selected.activeCount, 0);
    expect(tester.takeException(), isNull);
  });
}
