import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/app_font_family.dart';
import 'package:gym_tracker/core/theme/components/section_heading.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';

class AppearanceSettingsPage extends ConsumerStatefulWidget {
  const AppearanceSettingsPage({super.key});
  @override
  ConsumerState<AppearanceSettingsPage> createState() =>
      _AppearanceSettingsPageState();
}

class _AppearanceSettingsPageState
    extends ConsumerState<AppearanceSettingsPage> {
  bool _saving = false;
  double? _draftTextScale;
  Future<void> _save(AppearanceSettings value) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(settingsProvider.notifier).setAppearance(value);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo guardar el aspecto. Inténtalo de nuevo.'),
          ),
        );
    } finally {
      if (mounted) setState(() {
        _saving = false;
        _draftTextScale = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final appearance=ref.watch(settingsProvider.select((s)=>s.appearance));
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    final dark=Theme.of(context).brightness==Brightness.dark;
    const labels={AppAccent.blue:'Zafiro',AppAccent.violet:'Amatista',AppAccent.emerald:'Esmeralda',AppAccent.teal:'Océano',AppAccent.rose:'Rosa',AppAccent.amber:'Ámbar',AppAccent.coral:'Coral',AppAccent.slate:'Pizarra'};
    Widget heading(String text)=>Padding(padding:EdgeInsets.only(top:ui.sectionGap,bottom:ui.itemGap),child:SectionHeading(title:text));
    Widget choice({required Key key,required String label,required bool selected,required Widget child,required VoidCallback action})=>Semantics(selected:selected,button:true,label:label,child:PremiumCard(key:key,padding:EdgeInsets.all(ui.compactPadding),backgroundColor:selected?colors.primaryFaded:null,borderColor:selected?colors.primary:colors.surfaceBorder,onTap:_saving?null:action,child:child));
    Widget options(List<Widget> children,{int count=3})=>LayoutBuilder(builder:(context,c){
      final scale=MediaQuery.textScalerOf(context).scale(14)/14;
      final columns=(c.maxWidth/(82*scale)).floor().clamp(1,count).toInt();
      final width=(c.maxWidth-(columns-1)*ui.itemGap)/columns;
      return Wrap(spacing:ui.itemGap,runSpacing:ui.itemGap,children:[for(final child in children)SizedBox(width:width,child:child)]);
    });
    return Scaffold(appBar:AppBar(title:const Text('Aspecto')),body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:680),child:ListView(
      padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),
      children:[
        const SectionHeading(title:'Tema'),
        SizedBox(height:ui.itemGap),
        Wrap(spacing:ui.itemGap,runSpacing:ui.itemGap,children:[
          for(final entry in [(AppThemeMode.light,'Claro',Icons.light_mode_outlined),(AppThemeMode.dark,'Oscuro',Icons.dark_mode_outlined),(AppThemeMode.system,'Automático',Icons.brightness_auto_outlined)])
            ChoiceChip(label:Text(entry.$2),avatar:Icon(entry.$3,size:18),selected:appearance.mode==entry.$1,onSelected:_saving?null:(_)=>_save(appearance.copyWith(mode:entry.$1))),
        ]),
        heading('Color de acento'),
        options([for(final accent in AppAccent.values)choice(
          key:ValueKey('appearance_accent_${accent.name}'),label:labels[accent]!,selected:appearance.accent==accent,
          action:()=>_save(appearance.copyWith(accent:accent)),
          child:Column(children:[
            CircleAvatar(radius:16,backgroundColor:AppColors.from(appearance.copyWith(accent:accent),Theme.of(context).brightness).primary,
              child:appearance.accent==accent?Icon(Icons.check,size:18,color:AppColors.from(appearance.copyWith(accent:accent),Theme.of(context).brightness).onPrimary):null),
            SizedBox(height:ui.itemGap/2),Text(labels[accent]!,style:AppTypography.bodySmall,textAlign:TextAlign.center),
          ]))],count:4),
        heading('Estilo de interfaz'),
        options([for(final entry in [(AppUiStyle.classic,'STK Haven'),(AppUiStyle.minimalist,'Minimalista'),(AppUiStyle.compact,'Compacto')])
          choice(key:ValueKey('appearance_ui_style_${entry.$1.name}'),label:entry.$2,selected:appearance.uiStyle==entry.$1,
            action:()=>_save(appearance.copyWith(uiStyle:entry.$1)),child:Column(children:[
              for(var i=0;i<3;i++)Container(height:entry.$1==AppUiStyle.compact?10:14,margin:const EdgeInsets.only(bottom:4),decoration:BoxDecoration(color:colors.surfaceHigh,borderRadius:BorderRadius.circular(AppUiTokens.from(entry.$1).cardRadius/3),border:Border.all(color:colors.decorativeCardBorder,width:AppUiTokens.from(entry.$1).borderWidth)),alignment:Alignment.centerLeft,child:Container(width:22,height:3,margin:const EdgeInsets.only(left:4),color:colors.primary)),
              SizedBox(height:ui.itemGap/2),Text(entry.$2,textAlign:TextAlign.center,style:AppTypography.bodySmall),
            ]))]),
        heading('Tipo de letra'),
        PremiumCard(padding:EdgeInsets.zero,child:Column(children:[
          for(final (index,entry) in [(AppFontFamily.outfit,'Outfit'),(AppFontFamily.inter,'Inter'),(AppFontFamily.manrope,'Manrope'),(AppFontFamily.plusJakartaSans,'Plus Jakarta Sans')].indexed)...[
            if(index>0)const Divider(height:1),
            ListTile(key:ValueKey('appearance_font_${entry.$1.name}'),leading:Text('Aa',style:AppTypography.headlineMedium.copyWith(fontFamily:appFontFamilyName(entry.$1),color:colors.primary)),
              title:Text(entry.$2,style:AppTypography.bodyMedium.copyWith(fontFamily:appFontFamilyName(entry.$1))),
              subtitle:entry.$1==AppFontFamily.outfit?const Text('Predeterminada'):null,
              trailing:Icon(appearance.fontFamily==entry.$1?Icons.check_circle:Icons.radio_button_unchecked,color:appearance.fontFamily==entry.$1?colors.primary:colors.textSecondary),
              onTap:_saving?null:()=>_save(appearance.copyWith(fontFamily:entry.$1))),
          ],
        ])),
        heading('Tamaño de letra'),
        options([for(final entry in [(AppTextSize.small,'Pequeño',16.0),(AppTextSize.medium,'Mediano',20.0),(AppTextSize.large,'Grande',24.0)])
          choice(key:ValueKey('appearance_text_size_${entry.$1.name}'),label:entry.$2,selected:appearance.textSize==entry.$1,
            action:()=>_save(appearance.copyWith(textSize:entry.$1)),child:Column(children:[Text('Aa',style:AppTypography.headlineSmall.copyWith(fontSize:entry.$3)),Text(entry.$2,style:AppTypography.bodySmall,textAlign:TextAlign.center)]))]),
        ListTile(key:const ValueKey('appearance_text_size_custom'),contentPadding:EdgeInsets.zero,leading:const Icon(Icons.tune),title:const Text('Tamaño personalizado'),trailing:Icon(appearance.textSize==AppTextSize.custom?Icons.expand_less:Icons.chevron_right),onTap:_saving?null:()=>_save(appearance.copyWith(textSize:appearance.textSize==AppTextSize.custom?AppTextSize.medium:AppTextSize.custom))),
        if(appearance.textSize==AppTextSize.custom)...[
          Text('Escala: ${((_draftTextScale??appearance.customTextScale)*100).round()}%',style:AppTypography.bodyMedium),
          Slider.adaptive(key:const ValueKey('appearance_custom_text_scale'),value:_draftTextScale??appearance.customTextScale,min:.85,max:1.6,divisions:15,onChanged:_saving?null:(v)=>setState(()=>_draftTextScale=v),onChangeEnd:_saving?null:(v)=>_save(appearance.copyWith(customTextScale:v))),
        ],
        heading('Acabado'),
        PremiumCard(padding:EdgeInsets.zero,child:Column(children:[
          SwitchListTile(key:const ValueKey('appearance_card_borders'),title:const Text('Mostrar bordes en tarjetas'),value:appearance.showCardBorders,onChanged:_saving?null:(v)=>_save(appearance.copyWith(showCardBorders:v))),
          const Divider(height:1),
          SwitchListTile(title:const Text('Relieve sutil en tarjetas'),value:appearance.cardStyle==AppCardStyle.elevated,onChanged:_saving?null:(v)=>_save(appearance.copyWith(cardStyle:v?AppCardStyle.elevated:AppCardStyle.flat))),
          if(dark)...[const Divider(height:1),SwitchListTile(title:const Text('Negro puro OLED'),value:appearance.oledBlack,onChanged:_saving?null:(v)=>_save(appearance.copyWith(oledBlack:v)))],
        ])),
        SizedBox(height:ui.sectionGap),
        TextButton.icon(onPressed:_saving?null:()async{
          final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('¿Restablecer aspecto?'),content:const Text('Se restaurarán solo las preferencias visuales.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Conservar')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Restablecer'))]));
          if(confirmed==true&&mounted)await _save(const AppearanceSettings());
        },icon:const Icon(Icons.restart_alt),label:const Text('Restablecer aspecto')),
        if(_saving)const LinearProgressIndicator(),
      ],
    ))));
  }
}
