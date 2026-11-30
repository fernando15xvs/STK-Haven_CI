import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/components/adaptive_action_row.dart';

void main() {
  for (final brightness in Brightness.values) {
    for (final width in [264.0, 326.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('shared actions fit $width / $scale / $brightness', (tester) async {
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Scaffold(body: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Center(child: SizedBox(width: width,
                child: Builder(builder: (context) => AdaptiveActionRow(
                  weights: const [3,2],
                  children: [
                    FilledButton(style: AdaptiveActionRow.filledStyle(context),
                      onPressed: () {}, child: const Text('Ver entrenamiento')),
                    OutlinedButton(style: AdaptiveActionRow.outlinedStyle(context),
                      onPressed: () {}, child: const Text('Editar nota')),
                  ],
                )),
              )),
            )),
          ));
          final a = find.byType(FilledButton);
          final b = find.byType(OutlinedButton);
          expect(tester.getSize(a).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(b).height, greaterThanOrEqualTo(48));
          if (width >= 280 && scale == 1) {
            expect(tester.getCenter(a).dy, closeTo(tester.getCenter(b).dy, 1));
          } else {
            expect(tester.getCenter(b).dy, greaterThan(tester.getCenter(a).dy));
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
