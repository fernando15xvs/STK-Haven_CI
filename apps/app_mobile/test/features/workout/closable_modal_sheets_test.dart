import 'package:core/core/constants/preset_programs.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/onboarding/presentation/widgets/program_preview_modal.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/barbell_calculator_modal.dart';
import 'package:gym_tracker/features/tools/presentation/training_tools_page.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:core/features/tools/application/training_timer.dart';

class _Settings extends SettingsNotifier {
  @override
  SettingsState build() => const SettingsState();
}

class _Exercises extends ExerciseListNotifier {
  @override
  List<Exercise> build() => const [];
}

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('barbell calculator has an accessible close button on $width',
      (tester) async {
        tester.view.physicalSize=Size(width,650);
        tester.view.devicePixelRatio=1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(ProviderScope(
          overrides:[settingsProvider.overrideWith(_Settings.new)],
          child: MaterialApp(home:Scaffold(
            body:Builder(builder:(context)=>TextButton(
              onPressed:()=>BarbellCalculatorModal.show(
                context,initialTargetWeight:80),
              child:const Text('Abrir calculadora'),
            )),
          )),
        ));
        await tester.tap(find.text('Abrir calculadora'));
        await tester.pumpAndSettle();
        expect(find.byType(AppSheetFrame),findsOneWidget);
        expect(find.byKey(const Key('barbell_calculator_close')),findsOneWidget);
        await tester.tap(find.byKey(const Key('barbell_calculator_close')));
        await tester.pumpAndSettle();
        expect(find.byType(BarbellCalculatorModal),findsNothing);
        expect(tester.takeException(),isNull);
      },
    );
  }

  testWidgets('dedicated tools keep timer state when switching and reopening', (tester) async {
    tester.view.physicalSize=const Size(320,760);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(ProviderScope(overrides:[
      settingsProvider.overrideWith(_Settings.new),
      exerciseListProvider.overrideWith(_Exercises.new),
    ],child:MaterialApp(home:Scaffold(
      body:Builder(builder:(context)=>TextButton(
        onPressed:()=>TrainingToolsPage.show(context),child:const Text('Abrir herramientas'),
      )),
    ))));
    final open=find.text('Abrir herramientas');
    Future<void> openTimer() async {
      await tester.tap(open);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tiempo'));
      await tester.pumpAndSettle();
      expect(find.byType(TrainingToolsPage),findsOneWidget);
      expect(find.byType(TrainingTimerTool),findsOneWidget);
    }
    await openTimer();
    final container=ProviderScope.containerOf(tester.element(find.byType(TrainingTimerTool)));
    final stopwatch=find.widgetWithText(ChoiceChip,'Cronómetro');
    await tester.ensureVisible(stopwatch);
    await tester.pumpAndSettle();
    await tester.tap(stopwatch);
    await tester.pumpAndSettle();
    expect(container.read(trainingTimerProvider).stopwatch,isTrue);
    await tester.tap(find.text('Discos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tiempo'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(stopwatch).selected,isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(TrainingTimerTool),findsNothing);
    await openTimer();
    expect(tester.widget<ChoiceChip>(stopwatch).selected,isTrue);
    expect(container.read(trainingTimerProvider).running,isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('program preview has an accessible close action',
    (tester) async {
      await tester.pumpWidget(ProviderScope(
        child:MaterialApp(home:Scaffold(
          body:Builder(builder:(context)=>TextButton(
            onPressed:()=>BottomActionSheet.open<void>(
              context:context,closeKey:const Key('program_preview_close'),closeTooltip:'Cerrar vista previa',
              isScrollControlled:true,
              builder:(_)=>ProgramPreviewModal(
                program:presetPrograms.first,
                mode:ProgramPreviewMode.preview,
              ),
            ),
            child:const Text('Abrir programa'),
          )),
        )),
      ));
      await tester.tap(find.text('Abrir programa'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('program_preview_close')),findsOneWidget);
      await tester.tap(find.byKey(const Key('program_preview_close')));
      await tester.pumpAndSettle();
      expect(find.byType(ProgramPreviewModal),findsNothing);
      expect(tester.takeException(),isNull);
    },
  );
}
