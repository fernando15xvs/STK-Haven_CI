import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:gym_tracker/core/theme/components/app_rating_selector.dart';
import 'package:core/domain/models/appearance_settings.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:core/features/recovery/application/recovery_performance_correlation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/home/presentation/widgets/recovery_check_in_card.dart';

class _RecoveryStub extends RecoveryNotifier {
  _RecoveryStub(this.value);

  final RecoveryCheckIn? value;
  int writes=0;

  @override
  RecoveryCheckIn? build() => value;
  @override
  Object? get storageIdentity=>null;
  @override
  bool matchesStorage(Object? expected)=>expected==null;
  @override
  List<RecoveryCheckIn> recent({int? limit=14}) => state==null?const []:[state!];
  @override
  Future<void> save({required int energy,required int sleep,required int stress,required int soreness,
    List<String> fatiguedAreas=const [],bool painReported=false,DateTime? date,Object? expectedStorage,
    String? privateNoteId,bool replacePrivateNote=false}) async {
    writes++;
    state=RecoveryCheckIn(date:date??DateTime.now(),energy:energy,sleep:sleep,stress:stress,soreness:soreness,
      updatedAt:DateTime.now(),fatiguedAreas:fatiguedAreas,painReported:painReported,
      privateNoteId:replacePrivateNote?privateNoteId:state?.privateNoteId);
  }
}

void main() {
  final noCorrelation = RecoveryPerformanceInsight(
    points: const [],
    matchedWorkoutDays: 0,
    coefficient: null,
    association: RecoveryPerformanceAssociation.insufficient,
  );

  Widget app({
    required RecoveryCheckInTiming timing,
    required double scale,
    RecoveryCheckIn? checkIn,
    AppAccent accent = AppAccent.blue,
    Brightness brightness = Brightness.dark,
    bool oledBlack = false,
  }) {
    return ProviderScope(
      overrides: [
        recoveryProvider.overrideWith(() => _RecoveryStub(checkIn)),
        recoveryHistoryProvider.overrideWith((ref) => const []),
        recoveryPerformanceProvider.overrideWith((ref) => noCorrelation),
      ],
      child: MaterialApp(
        theme: AppearanceTheme.build(
          AppearanceSettings(accent: accent, oledBlack: oledBlack),
          brightness,
        ),
        home: Scaffold(
          body: SafeArea(
            child: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: RecoveryCheckInCard(
                  compact: true,
                  trainingContext: timing,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  for (final width in [320.0, 390.0, 430.0]) {
    for (final scale in [1.0, 1.6, 2.0]) {
      testWidgets('empty recovery compact at ${width.toInt()}dp x $scale',
          (tester) async {
        tester.view.physicalSize = Size(width, 840);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(app(
          timing: RecoveryCheckInTiming.completed,
          scale: scale,
        ));
        await tester.pumpAndSettle();
        expect(find.text('¿Cómo está tu cuerpo hoy?'), findsOneWidget);
        expect(find.text('Registra cómo te sientes después de entrenar.'),
            findsOneWidget);
        expect(find.textContaining('antes de entrenar'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }


  testWidgets('Q03 compact Home recovery has no overflow in 216 configurations',
      (tester) async {
    final realDate = DateTime.now();
    final recorded = RecoveryCheckIn(
      date: DateTime(realDate.year, realDate.month, realDate.day),
      energy: 4, sleep: 3, stress: 2, soreness: 3,
      updatedAt: realDate,
    );
    expect(AppAccent.values.length, 8);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final width in [320.0, 390.0, 430.0]) {
      tester.view.physicalSize = Size(width, 780);
      tester.view.devicePixelRatio = 1;
      for (final scale in [1.0, 1.6, 2.0]) {
        for (final scheme in const <(Brightness, bool)>[
          (Brightness.light, false),
          (Brightness.dark, false),
          (Brightness.dark, true),
        ]) {
          for (final accent in AppAccent.values) {
            await tester.pumpWidget(app(
              timing: RecoveryCheckInTiming.completed,
              scale: scale,
              checkIn: recorded,
              brightness: scheme.$1,
              oledBlack: scheme.$2,
              accent: accent,
            ));
            await tester.pump();
            expect(find.text('Recuperación de hoy'), findsOneWidget);
            expect(find.text(
              recoveryDisplayLabel(recorded.status) + ' · ' +
              recorded.score.toString() + '/100'), findsOneWidget);
            expect(tester.takeException(), isNull,
                reason: 'Compact Home width=' + width.toString() +
                    ' scale=' + scale.toString() +
                    ' theme=' + scheme.$1.toString() +
                    ' oled=' + scheme.$2.toString() +
                    ' accent=' + accent.toString());
          }
        }
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('active and planned recovery hints reflect training state',
      (tester) async {
    await tester.pumpWidget(app(
      timing: RecoveryCheckInTiming.active,
      scale: 1,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Revisa cómo te sientes durante tu sesión.'),
        findsOneWidget);

    await tester.pumpWidget(app(
      timing: RecoveryCheckInTiming.planned,
      scale: 1,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Check-in rápido · 20 segundos'), findsOneWidget);
  });

  testWidgets('completed check-in shows actual score and remains editable',
      (tester) async {
    final now = DateTime.now();
    final recorded = RecoveryCheckIn(
      date: DateTime(now.year, now.month, now.day),
      energy: 4, sleep: 4, stress: 2, soreness: 2,
      updatedAt: now,
    );
    await tester.pumpWidget(app(
      timing: RecoveryCheckInTiming.completed,
      scale: 1,
      checkIn: recorded,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Recuperación de hoy'), findsOneWidget);
    expect(find.text('${recoveryDisplayLabel(recorded.status)} · ${recorded.score}/100'),
        findsOneWidget);
    expect(find.text('Check-in rápido · 20 segundos'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('saved check-in opens summary and explicit edit restores answers', (tester) async {
    final recorded=RecoveryCheckIn(date:DateTime.now(),energy:4,sleep:3,stress:2,soreness:3,updatedAt:DateTime.now());
    await tester.pumpWidget(app(timing:RecoveryCheckInTiming.completed,scale:1,checkIn:recorded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recuperación de hoy'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('recovery_summary_body')),findsOneWidget);
    expect(find.byType(AppRatingSelector),findsNothing);
    expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).enableDrag,isTrue);
    expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle,isTrue);
    expect(find.byIcon(Icons.close),findsNothing);
    expect(tester.widget<Text>(find.byKey(const ValueKey('recovery_summary_Energía'))).data,'4/5');
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    expect(tester.widget<AppRatingSelector>(find.widgetWithText(AppRatingSelector,'Energía')).value,4);
    expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).enableDrag,isFalse);
    await tester.tapAt(const Offset(10,10));
    await tester.pumpAndSettle();
    expect(find.byType(AppRatingSelector),findsWidgets);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('recovery_summary_body')),findsOneWidget);
    expect(find.byType(AppRatingSelector),findsNothing);
    expect(tester.takeException(),isNull);
  });
  testWidgets('new save and update return to the persisted summary', (tester) async {
    await tester.pumpWidget(app(timing:RecoveryCheckInTiming.planned,scale:1));
    await tester.pumpAndSettle();
    final container=ProviderScope.containerOf(tester.element(find.byType(RecoveryCheckInCard)));
    final stub=container.read(recoveryProvider.notifier) as _RecoveryStub;
    await tester.tap(find.text('¿Cómo está tu cuerpo hoy?'));
    await tester.pumpAndSettle();
    Future<void> rating(String label,int value) async {
      final target=find.byKey(ValueKey('recovery_rating_${label}_$value'));
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    Future<void> action(String label) async {
      final target=find.widgetWithText(FilledButton,label);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    await rating('Energía',4);
    await rating('Calidad del sueño',4);
    await action('Siguiente');
    await rating('Estrés',2);
    await rating('Fatiga muscular',2);
    await action('Siguiente');
    await tester.ensureVisible(find.text('No'));
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    await action('Guardar');
    expect(stub.writes,1);
    expect(find.byKey(const ValueKey('recovery_summary_body')),findsOneWidget);
    expect(find.byType(AppRatingSelector),findsNothing);
    expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).enableDrag,isTrue);
    expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle,isTrue);
    expect(find.byIcon(Icons.close),findsNothing);
    expect(tester.widget<Text>(find.byKey(const ValueKey('recovery_summary_Energía'))).data,'4/5');
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    await rating('Energía',3);
    await action('Siguiente');
    await action('Siguiente');
    await action('Actualizar');
    expect(stub.writes,2);
    expect(stub.recent(),hasLength(1));
    expect(tester.widget<Text>(find.byKey(const ValueKey('recovery_summary_Energía'))).data,'3/5');
    expect(tester.takeException(),isNull);
  });
  testWidgets('three steps gate progress, preserve answers and confirm discard', (tester) async {
    await tester.pumpWidget(app(timing:RecoveryCheckInTiming.planned,scale:1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('¿Cómo está tu cuerpo hoy?'));
    await tester.pumpAndSettle();
    expect(find.text('Check-in diario'),findsOneWidget);
    expect(find.textContaining('Paso 1 de 3'),findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton,'Siguiente')).onPressed,isNull);
    Future<void> rate(String label,int v)async {
      final target=find.byKey(ValueKey('recovery_rating_${label}_$v'));
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    await rate('Energía',4);
    await rate('Calidad del sueño',4);
    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Paso 2 de 3'),findsOneWidget);
    await rate('Estrés',2);
    await rate('Fatiga muscular',2);
    expect(find.text('Zonas fatigadas (opcional)'),findsOneWidget);
    await tester.tap(find.byTooltip('Paso anterior'));
    await tester.pumpAndSettle();
    expect(tester.widget<AppRatingSelector>(find.widgetWithText(AppRatingSelector,'Calidad del sueño')).value,4);
    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Paso 3 de 3'),findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton,'Guardar')).onPressed,isNull);
    await tester.ensureVisible(find.text('No'));
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton,'Guardar')).onPressed,isNotNull);
    final input=find.byType(TextField);
    await tester.ensureVisible(input);
    await tester.enterText(input,'Nota de prueba');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar cambios?'),findsOneWidget);
    await tester.tap(find.text('Seguir editando'));
    await tester.pumpAndSettle();
    expect(find.text('Nota de prueba'),findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(find.text('Check-in diario'),findsNothing);
    expect(tester.takeException(),isNull);
  });
}

