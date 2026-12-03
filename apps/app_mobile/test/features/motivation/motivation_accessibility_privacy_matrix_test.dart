import 'dart:io';

import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'package:gym_tracker/core/theme/app_palette.dart';
import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
import 'package:core/domain/models/appearance_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/features/motivation/application/motivation_playback.dart';
import 'package:gym_tracker/features/motivation/presentation/motivation_page.dart';

void main() {
  testWidgets('Motivation empty player remains readable in every accent, '
      'theme, width and text scale', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final playback=MotivationPlayback.instance;
    final previousError=playback.error;
    playback.error=null;
    addTearDown(() => playback.error=previousError);

    for (final width in <double>[320,390,430]) {
      tester.view.physicalSize=Size(width,740);
      tester.view.devicePixelRatio=1;
      for (final scale in <double>[1,1.6,2]) {
        for (final variant in <(Brightness,bool)>[
          (Brightness.light,false),
          (Brightness.dark,false),
          (Brightness.dark,true),
        ]) {
          for (final accent in AppAccent.values) {
            await tester.pumpWidget(MaterialApp(
              theme:AppearanceTheme.build(
                AppearanceSettings(accent:accent,oledBlack:variant.$2),
                variant.$1),
              home:MediaQuery(
                data:MediaQueryData(textScaler:TextScaler.linear(scale)),
                child:const MotivationNowPlayingPage(),
              ),
            ));
            await tester.pump();
            expect(find.text('No hay archivos reproduciéndose.'),
              findsOneWidget);
            expect(tester.takeException(),isNull,
              reason:'width=$width scale=$scale '
                'brightness=${variant.$1} oled=${variant.$2} '
                'accent=$accent');
          }
        }
      }
    }
  });

  testWidgets('failed native playback remains visible without private paths',
      (tester) async {
    final playback=MotivationPlayback.instance;
    final old=playback.error;
    playback.error='No se pudo reproducir el archivo. '
      'Comprueba si su formato es compatible.';
    addTearDown(() => playback.error=old);
    await tester.pumpWidget(const MaterialApp(
      home:MotivationNowPlayingPage(),
    ));
    expect(find.byKey(const ValueKey('motivation_safe_playback_error')),
      findsOneWidget);
    expect(find.text('No hay archivos reproduciéndose.'),findsOneWidget);
    expect(find.text(playback.error!),findsOneWidget);
  });

  testWidgets('shared Motivation filter contrast and selection in all accents and themes',
      (tester) async {
    tester.view.physicalSize=const Size(320,740);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for(final accent in AppAccent.values){
      for(final (brightness,oled) in [
        (Brightness.light,false),(Brightness.dark,false),(Brightness.dark,true),
      ]){
        var selected=false;
        final theme=AppearanceTheme.build(
          AppearanceSettings(accent:accent,oledBlack:oled),brightness);
        await tester.pumpWidget(MaterialApp(
          theme:theme,
          builder:(context,child)=>MediaQuery(
            data:MediaQuery.of(context).copyWith(textScaler:TextScaler.linear(2)),
            child:child!),
          home:Scaffold(body:StatefulBuilder(
            key:ValueKey((accent,brightness,oled)),
            builder:(context,update)=>Center(child:AppFilterChoice(
              label:const Text('Audios'),selected:selected,
              onSelected:(v)=>update(()=>selected=v),
            )),
          )),
        ));
        await tester.pumpAndSettle();
        final label=find.text('Audios');
        final chip=find.byType(ChoiceChip);
        expect(chip,findsOneWidget);
        final reason='${accent.name} ${brightness.name} OLED=$oled';
        void verify(bool expected){
          final widget=tester.widget<ChoiceChip>(chip);
          expect(widget.selected,expected,reason:reason);
          final context=tester.element(chip);
          final chipTheme=ChipTheme.of(context);
          final background=expected
            ?widget.selectedColor??chipTheme.selectedColor!
            :widget.backgroundColor??chipTheme.backgroundColor!;
          // Read the actual rendered label, not a source-code style string.
          final rich=find.descendant(of:label,matching:find.byType(RichText));
          expect(rich,findsOneWidget);
          final foreground=tester.widget<RichText>(rich).text.style?.color;
          expect(foreground,isNotNull,reason:reason);
          expect(AppColors.contrast(foreground!,background),
            greaterThanOrEqualTo(4.5),reason:reason);
          expect(tester.getSize(chip).height,greaterThanOrEqualTo(48));
          expect(label.hitTestable(),findsOneWidget);
          expect(tester.takeException(),isNull,reason:reason);
        }
        verify(false);
        await tester.tap(label.hitTestable());
        await tester.pumpAndSettle();
        verify(true);
        await tester.tap(label.hitTestable());
        await tester.pumpAndSettle();
        verify(false);
      }
    }
  });

  test('import and artwork errors never echo native private file paths',(){
    final page=File(
      'lib/features/motivation/presentation/motivation_page.dart',
    ).readAsStringSync();
    expect(page,contains('motivation_safe_playback_error'));
    expect(page,isNot(contains("e.toString()")));
    expect(page,isNot(contains('Error de importación:')));
    expect(page,isNot(contains('No se pudo guardar la portada:')));
    expect(page,contains('El archivo importado se conserva.'));
    expect(page,contains("motivation_library_safe_load_error"));
    expect(page,contains("motivation_library_retry"));
    expect(page,contains("unawaited(_loadLibrary())"));
    // Both collection and media filters must use the shared accessible
    // presentation, rather than a private labelStyle override.
    final collectionStart=page.indexOf('Widget _filter(String key,String title)');
    final collectionEnd=page.indexOf('void _openNowPlaying()',collectionStart);
    expect(collectionStart,greaterThanOrEqualTo(0));
    expect(collectionEnd,greaterThan(collectionStart));
    expect(page.substring(collectionStart,collectionEnd),contains('AppFilterChoice('));
    final mediaStart=page.indexOf('for (final choice in MotivationMediaFilter.values)');
    expect(mediaStart,greaterThanOrEqualTo(0));
    final mediaEnd=page.indexOf('AppContextMenu<String>',mediaStart);
    expect(mediaEnd,greaterThan(mediaStart));
    expect(page.substring(mediaStart,mediaEnd),contains('AppFilterChoice('));
    // The retry button must remain reachable with large accessibility text.
    expect(page,contains('constraints:const BoxConstraints(minHeight:180)'));
    expect(page,contains('mainAxisSize:MainAxisSize.min'));
  });
}
