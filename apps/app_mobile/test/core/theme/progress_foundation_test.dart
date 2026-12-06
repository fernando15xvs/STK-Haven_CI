import 'package:core/domain/models/appearance_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:gym_tracker/core/theme/components/app_section_header.dart';
import 'package:gym_tracker/core/theme/components/metric_tile.dart';

void main() {
  for (final accent in AppAccent.values) {
    for (final brightness in Brightness.values) {
      for (final oled in brightness == Brightness.dark ? [false, true] : [false]) {
        test('shared switch accent: ${accent.name}/${brightness.name}/OLED=$oled', () {
          final settings = AppearanceSettings(accent: accent, oledBlack: oled);
          final theme = AppearanceTheme.build(settings, brightness);
          final colors = AppColors.from(settings, brightness);
          for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
            final platformTheme = theme.copyWith(platform: platform);
            final adapted = platformTheme.getAdaptation<SwitchThemeData>()!
                .adapt(platformTheme, platformTheme.switchTheme);
            expect(adapted.trackColor!.resolve({WidgetState.selected}), colors.primary);
          }
          expect(theme.switchTheme.trackColor!.resolve({WidgetState.selected}), colors.primary);
          expect(theme.switchTheme.thumbColor!.resolve({WidgetState.selected}), colors.onPrimary);
          expect(theme.switchTheme.trackColor!.resolve({WidgetState.selected, WidgetState.disabled}), colors.surfaceBorder);
          expect(theme.segmentedButtonTheme.style!.foregroundColor!.resolve({WidgetState.selected}), colors.primary);
        });
      }
    }
  }

  for (final width in [320.0, 390.0, 430.0]) {
    for (final scale in [1.0, 1.6, 2.0]) {
      for (final style in AppUiStyle.values) {
        testWidgets('global heading and metric rows $width / $scale / ${style.name}', (tester) async {
          tester.view.physicalSize = Size(width, 850);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final theme = AppearanceTheme.build(AppearanceSettings(uiStyle:style), Brightness.light);
          await tester.pumpWidget(MaterialApp(
            theme:theme,
            home: MediaQuery(data:MediaQueryData(textScaler:TextScaler.linear(scale)),
              child:Scaffold(body:SingleChildScrollView(child:Padding(
                padding:const EdgeInsets.all(16),
                child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                  const AppSectionHeader(title:'Balance muscular',subtitle:'Series efectivas por grupo',
                    trailing:OutlinedButton(onPressed:null,child:Text('1 mes'))),
                  const AppMetricGroup(minTileWidth:84,preferredColumns:3,gap:4,children:[
                    SizedBox(key:ValueKey('metric_a'),child:CompactMetricValue(label:'Series directas',spokenLabel:'Series directas',value:'295')),
                    SizedBox(key:ValueKey('metric_b'),child:CompactMetricValue(label:'Trabajados',spokenLabel:'Trabajados',value:'11')),
                    SizedBox(key:ValueKey('metric_c'),child:CompactMetricValue(label:'Sin trabajo directo',spokenLabel:'Sin trabajo directo',value:'13')),
                  ]),
                ]),
              )))),
          ));
          await tester.pumpAndSettle();
          final a=find.byKey(const ValueKey('metric_a'));
          final b=find.byKey(const ValueKey('metric_b'));
          final c=find.byKey(const ValueKey('metric_c'));
          if(scale==1) {
            expect(tester.getTopLeft(a).dy,tester.getTopLeft(b).dy);
            expect(tester.getSize(a).height,tester.getSize(c).height);
          } else {
            expect(tester.getTopLeft(b).dy,greaterThan(tester.getTopLeft(a).dy));
          }
          expect(tester.widget<Text>(find.text('Balance muscular')).style,AppTypography.headlineMedium);
          expect(tester.getTopLeft(find.text('Series efectivas por grupo')).dy,
            greaterThan(tester.getTopLeft(find.text('Balance muscular')).dy));
          expect(tester.takeException(),isNull);
        });
      }
    }
  }
}
