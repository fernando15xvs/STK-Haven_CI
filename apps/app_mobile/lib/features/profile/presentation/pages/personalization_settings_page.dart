import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import '../widgets/profile_section_card.dart';

/// One owner for optional content visibility. Existing values are retained
/// when the master switch is off; disabling faith cancels its reminders.
class PersonalizationSettingsPage extends ConsumerStatefulWidget {
  const PersonalizationSettingsPage({super.key});
  @override
  ConsumerState<PersonalizationSettingsPage> createState()=>_PersonalizationSettingsPageState();
}
class _PersonalizationSettingsPageState extends ConsumerState<PersonalizationSettingsPage>{
  bool _busy=false;
  Future<void> _save(UserExperienceProfile original,UserExperienceProfile draft,{bool? verse}) async{
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      await ref.read(userExperienceProfileProvider.notifier).saveProfileEdit(original:original,draft:draft,showDailyVerse:verse);
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo guardar el cambio. Reinténtalo.')));
    }finally{if(mounted)setState(()=>_busy=false);}
  }
  @override
  Widget build(BuildContext context){
    final profile=ref.watch(userExperienceProfileProvider);
    final verse=ref.watch(settingsProvider.select((s)=>s.showDailyVerse));
    final ui=AppUiTokens.of(context);
    return Scaffold(appBar:AppBar(title:const Text('Contenido e Inicio')),
      body:profile.when(loading:()=>const Center(child:CircularProgressIndicator()),
        error:(_,__)=>Center(child:TextButton(onPressed:()=>ref.invalidate(userExperienceProfileProvider),child:const Text('Reintentar cargar perfil'))),
        data:(p)=>ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
          ProfileSectionCard(title:'Bienestar en Inicio',children:[
            SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Mostrar sueño'),value:p.showSleepOnHome,
              onChanged:_busy?null:(v)=>_save(p,p.copyWith(showSleepOnHome:v))),
            const Divider(height:1),
            SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Mostrar Mis hábitos'),value:p.habitsEnabled,
              onChanged:_busy?null:(v)=>_save(p,p.copyWith(habitsEnabled:v))),
          ]),
          SizedBox(height:ui.sectionGap),
          ProfileSectionCard(title:'Contenido de Fe',children:[
            SwitchListTile(key:const ValueKey('profile_faith_master'),contentPadding:EdgeInsets.zero,title:const Text('Activar contenido de Fe'),
              value:p.faithEnabled,onChanged:_busy?null:(v)=>_save(p,p.copyWith(faithPreference:v?FaithContentPreference.enabled:FaithContentPreference.disabled))),
            if(p.faithEnabled)...[
              const Divider(height:1),
              SwitchListTile(key:const ValueKey('profile_show_verse'),contentPadding:EdgeInsets.zero,title:const Text('Versículo en Inicio'),value:verse,
                onChanged:_busy?null:(v)=>_save(p,p,verse:v)),
              const Divider(height:1),
              SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Reflexiones al terminar de entrenar'),value:p.showWorkoutReflections,
                onChanged:_busy?null:(v)=>_save(p,p.copyWith(showWorkoutReflections:v))),
            ],
          ]),
          SizedBox(height:ui.itemGap),
          Text('Ocultar contenido no elimina tus registros.',style:AppTypography.bodySmall),
        ])));
  }
}
