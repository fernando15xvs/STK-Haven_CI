import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:core/domain/models/appearance_settings.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/routines/presentation/widgets/quick_training_plan_sheet.dart';

class _Routines extends RoutineListNotifier {
  @override
  List<Routine> build() => [
    for (var index = 0; index < 4; index++)
      Routine(
        id: 'r$index',
        name: 'Rutina $index',
        scheduledDays: const [],
        exercises: const [],
        createdAt: DateTime(2026, 11, 13),
      ),
  ];
}

void main() {
  testWidgets('both entry points use responsive three-step editor and retain draft',
      (tester) async {
    for (final width in <double>[320,390,430]) {
      for (final scale in <double>[1,2]) {
        tester.view.physicalSize=Size(width,850);
        tester.view.devicePixelRatio=1;
        await tester.pumpWidget(ProviderScope(
          key:ValueKey('$width-$scale'),
          overrides:[routineListProvider.overrideWith(_Routines.new)],
          child:MaterialApp(
            theme:AppearanceTheme.build(const AppearanceSettings(),Brightness.dark),
            builder:(context,child)=>MediaQuery(
              data:MediaQuery.of(context).copyWith(textScaler:TextScaler.linear(scale)),
              child:child!),
            home:Consumer(builder:(context,ref,_)=>Scaffold(body:Center(
              child:TextButton(onPressed:()=>QuickTrainingPlanSheet.show(context,ref),
                child:const Text('Abrir editor'))))),
          ),
        ));
        await tester.tap(find.text('Abrir editor'));
        await tester.pumpAndSettle();
        expect(find.text('1 de 3 · General'),findsOneWidget);
        expect(tester.takeException(),isNull,reason:'General $width / $scale');
        await tester.enterText(find.byType(TextField).first,'Mi programa de prueba');
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();
        expect(find.text('2 de 3 · Rutinas'),findsOneWidget);
        expect(tester.takeException(),isNull,reason:'Rutinas $width / $scale');
        expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton,'Continuar')).onPressed,isNull);
        await tester.ensureVisible(find.text('Añadir rutina existente'));
        await tester.tap(find.text('Añadir rutina existente'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Rutina 0'));
        await tester.tap(find.text('Rutina 0'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();
        expect(find.text('3 de 3 · Planificación'),findsOneWidget);
        expect(tester.takeException(),isNull,reason:'Planificación $width / $scale');
        final selects = tester.widgetList<AppSelectFormField<dynamic>>(find.byWidgetPredicate((w)=>w is AppSelectFormField));
        expect(selects,isNotEmpty);
        expect(selects.every((w)=>w.isExpanded),isTrue);
        expect(find.text('Crear programa'),findsWidgets);
        await tester.tap(find.text('Atrás'));
        await tester.pumpAndSettle();
        expect(find.text('Rutina 0'),findsWidgets);
        await tester.tap(find.text('Atrás'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextField,'Mi programa de prueba'),findsOneWidget);
        expect(tester.takeException(),isNull);
        await tester.tap(find.text('Cancelar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Descartar'));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
      }
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
