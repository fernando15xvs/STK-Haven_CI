import 'package:core/domain/models/appearance_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/features/home/presentation/widgets/quick_access_menu.dart';

const labels = ['Coach', 'Hábitos', 'Mi camino de fe', 'Haven Faith', 'Bienestar', 'Motivation'];

List<QuickAccessOption> options(ValueChanged<String> onOpen, [List<String> names = labels]) => [
  for (final label in names)
    QuickAccessOption(icon: Icons.task_alt_outlined, label: label, onTap: () => onOpen(label)),
];

void main() {
  test('dock text and icons meet AA on their own opaque surfaces', () {
    for (final brightness in Brightness.values) {
      final scrim = QuickAccessMenu.scrimFor(brightness);
      expect(scrim.a, lessThan(0.5));
      for (final accent in AppAccent.values) {
        for (final oled in [false, true]) {
          final colors = AppColors.from(AppearanceSettings(accent: accent, oledBlack: oled), brightness);
          expect(AppColors.contrast(colors.textPrimary, colors.surface), greaterThanOrEqualTo(4.5));
          expect(AppColors.contrast(colors.primary, QuickAccessMenu.iconSurface(colors)), greaterThanOrEqualTo(4.5));
        }
      }
    }
  });

  for (final width in [320.0, 390.0, 430.0]) {
    for (final scale in [1.0, 1.6, 2.0]) {
      testWidgets('dock fits $width dp / $scale text without clipping', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var opened = '';
        await tester.pumpWidget(MaterialApp(home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(size: Size(width,800), textScaler: TextScaler.linear(scale)),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal:12), child:
              Align(alignment:Alignment.bottomCenter, child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth:380,maxHeight:560),
                child: QuickAccessMenu(children: options((label) => opened = label)),
              )),
            ),
          ),
        )));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('quick_access_dock')), findsOneWidget);
        expect(find.text('Accesos rápidos'), findsNothing);
        expect(find.text('Explorar Haven'),findsOneWidget);
        for (final label in labels) {
          final finder = find.byKey(ValueKey('quick_access_label_$label'));
          expect(finder, findsOneWidget);
          final context = tester.element(finder);
          final text = tester.widget<Text>(finder);
          expect(text.style!.color, AppColors.of(context).textPrimary);
          expect(tester.renderObject<RenderParagraph>(finder).didExceedMaxLines, isFalse, reason: label);
          final icon = find.byKey(ValueKey('quick_access_icon_$label'));
          expect(tester.getSize(icon), const Size(56, 56));
          final tapTarget = find.ancestor(of: icon, matching: find.byType(InkWell)).first;
          expect(tester.getSize(tapTarget).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(tapTarget).width, greaterThanOrEqualTo(48));
        }
        final columns = scale > 1.85 ? 1 : scale > 1.3 ? 2 : 3;
        double? previousBottom;
        for (var start = 0; start < labels.length; start += columns) {
          final row = labels.skip(start).take(columns);
          final firstIcon = tester.getRect(find.byKey(ValueKey('quick_access_icon_${row.first}')));
          final firstText = tester.getRect(find.byKey(ValueKey('quick_access_label_${row.first}')));
          if (previousBottom != null) expect(firstIcon.top, greaterThan(previousBottom));
          var bottom = firstText.bottom;
          double? previousRight;
          for (final label in row) {
            final icon = tester.getRect(find.byKey(ValueKey('quick_access_icon_$label')));
            final text = tester.getRect(find.byKey(ValueKey('quick_access_label_$label')));
            expect(icon.center.dy, closeTo(firstIcon.center.dy, 1));
            expect(text.top, closeTo(firstText.top, 1));
            expect(text.top - icon.bottom, closeTo(AppSpacing.xs, 1));
            expect(text.center.dx, closeTo(icon.center.dx, 1));
            if (previousRight != null) expect(icon.left, greaterThan(previousRight));
            previousRight = icon.right;
            if (text.bottom > bottom) bottom = text.bottom;
          }
          previousBottom = bottom;
        }
        await tester.ensureVisible(find.text('Motivation'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Motivation'));
        await tester.pumpAndSettle();
        expect(opened, 'Motivation');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('dock uses every accent, theme and global shape style', (tester) async {
    for (final brightness in Brightness.values) {
      for (final accent in AppAccent.values) {
        for (final oled in brightness == Brightness.dark ? [false,true] : [false]) {
          for (final style in AppUiStyle.values) {
            final colors = AppColors.from(AppearanceSettings(accent:accent,oledBlack:oled),brightness);
            final ui = AppUiTokens.from(style);
            await tester.pumpWidget(MaterialApp(theme:ThemeData(brightness:brightness,extensions:[colors,ui]),
              home:Scaffold(body:Center(child:ConstrainedBox(
                constraints:const BoxConstraints(maxWidth:380),
                child:QuickAccessMenu(children:options((_) {}, ['Mi camino de fe'])),
              )))));
            await tester.pumpAndSettle();
            final label = tester.widget<Text>(find.text('Mi camino de fe'));
            expect(label.style!.color, colors.textPrimary);
            final tile = tester.widget<Container>(find.byKey(const ValueKey('quick_access_icon_Mi camino de fe')));
            final decoration = tile.decoration! as BoxDecoration;
            expect(decoration.color, QuickAccessMenu.iconSurface(colors));
            expect(decoration.borderRadius, BorderRadius.circular(ui.buttonRadius));
            expect(decoration.shape, BoxShape.rectangle);
            final dock = tester.widget<DecoratedBox>(find.byKey(const ValueKey('quick_access_dock')));
            expect((dock.decoration as BoxDecoration).color, colors.surface);
            expect(tester.takeException(), isNull);
          }
        }
      }
    }
  });

  for (final reduced in [false, true]) {
    testWidgets('modal dock selection, outside tap and system back (reduced=$reduced)', (tester) async {
      tester.view.physicalSize = const Size(390, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey();
      String? selected;
      await tester.pumpWidget(MaterialApp(home: MediaQuery(
        data: MediaQueryData(size: const Size(390,700), disableAnimations: reduced),
        child: Scaffold(body: Align(alignment: Alignment.bottomCenter,
          child: Builder(builder: (context) => QuickAccessToggle(
            key: key, turns: const AlwaysStoppedAnimation(0.0),
            onTap: () async {
              final box = key.currentContext!.findRenderObject()! as RenderBox;
              selected = await QuickAccessMenu.open<String>(context: context,
                anchor: box.localToGlobal(Offset.zero) & box.size,
                options: (ctx) => options((label) => QuickAccessMenu.dismiss<String>(ctx, label),
                  ['Hábitos','Bienestar','Motivation']));
            },
          ))),
        ),
      )));
      Future<void> open() async {
        await tester.tap(find.byKey(key));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('quick_access_dock')), findsOneWidget);
        expect(find.text('Coach'), findsNothing);
        expect(find.text('Mi camino de fe'), findsNothing);
      }
      await open();
      await tester.tap(find.text('Motivation'));
      await tester.pumpAndSettle();
      expect(selected, 'Motivation');
      expect(find.byKey(const ValueKey('quick_access_dock')), findsNothing);
      await open();
      await tester.tapAt(const Offset(20, 40));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('quick_access_dock')), findsNothing);
      expect(selected, isNull);
      await open();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('quick_access_dock')), findsNothing);
      await open();
      await tester.tap(find.byKey(const ValueKey('quick_access_close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('quick_access_dock')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
