import 'dart:io';
import 'dart:ui' as ui;

import 'package:core/domain/models/body_measurement.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/body_measurement_silhouette.dart';

/// Synthetic fixtures for screenshot QA only. These are never user records.
final _older = BodyMeasurement(
  id: 'qa-older',
  date: DateTime(2026, 1, 5),
  neckCm: 37,
  shouldersCm: 112,
  chestCm: 110,
  leftArmCm: 32,
  rightArmCm: 33,
  leftForearmCm: 27,
  rightForearmCm: 28,
  waistCm: 82,
  hipsCm: 95,
  leftLegCm: 54,
  rightLegCm: 55,
  leftCalfCm: 35,
  rightCalfCm: 36,
);
final _newer = BodyMeasurement(
  id: 'qa-newer',
  date: DateTime(2026, 11, 14),
  neckCm: 38,
  shouldersCm: 114,
  chestCm: 118,
  leftArmCm: 34,
  rightArmCm: 35,
  leftForearmCm: 28,
  rightForearmCm: 29,
  waistCm: 82,
  hipsCm: 97,
  leftLegCm: 56,
  rightLegCm: 57,
  leftCalfCm: 36,
  rightCalfCm: 37,
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Widget tests otherwise use Ahem rectangles instead of Outfit glyphs.
    final loader = FontLoader('Outfit')
      ..addFont(rootBundle.load('assets/fonts/Outfit-Variable.ttf'));
    await loader.load();
  });

  for (final dark in [false, true]) {
    testWidgets('capture all 13 detail contours in ${dark ? 'dark' : 'light'}',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Image.asset can produce a blank first screenshot while its async
      // decoder is still loading. Warm all three actual detail sources before
      // taking any capture and retain them in the test's image cache.
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SizedBox.shrink())),
      );
      final assetContext = tester.element(find.byType(Scaffold));
      await tester.runAsync(() async {
        for (final filename in [
          'body_front.png',
          'body_back.png',
        ]) {
          await precacheImage(
            AssetImage('assets/measurement_anatomy/png/$filename'),
            assetContext,
          );
        }
      });
      await tester.pumpAndSettle();

      final folder = Directory('build/measurement_detail_qa')
        ..createSync(recursive: true);
      final metrics = SilhouetteMeasurementData.metrics;
      expect(metrics.length, 13);
      for (final metric in metrics) {
        await tester.pumpWidget(MaterialApp(
          theme: ThemeData(
            fontFamily: 'Outfit',
            colorSchemeSeed: Colors.blue,
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
          home: RepaintBoundary(
            key: const Key('detail_qa_capture'),
            child: MeasurementMuscleDetailPage(
              key:ValueKey(metric),
              metric: metric,
              measurements: [_older, _newer],
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('measurement_detail_anatomy')),
            findsOneWidget, reason: metric.name);
        final artwork=find.byKey(const Key('measurement_detail_anatomy'));
        final images=tester.widgetList<Image>(find.descendant(of:artwork,matching:find.byType(Image))).toList();
        expect(images.length,2);
        expect(images.every((i)=>i.fit==BoxFit.contain),isTrue);
        expect(images.map((i)=>(i.image as AssetImage).assetName),containsAll([
          'assets/measurement_anatomy/png/body_front.png','assets/measurement_anatomy/png/body_back.png']));
        expect(find.byKey(const Key('measurement_detail_value')),
            findsOneWidget, reason: metric.name);
        expect(find.byKey(const Key('measurement_detail_chart')),
            findsOneWidget, reason: metric.name);
        expect(tester.takeException(), isNull, reason: metric.name);

        await tester.runAsync(() async {
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const Key('detail_qa_capture')),
          );
          final image = await boundary.toImage(pixelRatio: 2);
          try {
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            expect(bytes, isNotNull);
            final file = File(
              '${folder.path}/${metric.name}_${dark ? 'dark' : 'light'}.png',
            );
            file.writeAsBytesSync(bytes!.buffer.asUint8List(
              bytes.offsetInBytes, bytes.lengthInBytes,
            ));
            expect(file.lengthSync(), greaterThan(5000));
          } finally {
            image.dispose();
          }
        });
      }
    });
  }
}
