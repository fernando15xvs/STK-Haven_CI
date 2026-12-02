import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:gym_tracker/features/identity/presentation/cloud_auth_page.dart';
import 'package:gym_tracker/core/theme/components/section_heading.dart';
import 'package:gym_tracker/features/coach/presentation/pages/coach_connections_page.dart';
import 'package:gym_tracker/features/profile/presentation/pages/personalization_settings_page.dart';
import 'package:gym_tracker/core/theme/components/action_navigation_group.dart';
import 'package:gym_tracker/features/profile/presentation/pages/appearance_settings_page.dart';
import 'package:gym_tracker/features/profile/presentation/pages/notifications_settings_page.dart';
import 'package:gym_tracker/features/profile/presentation/pages/training_preferences_page.dart';
import 'package:gym_tracker/features/profile/presentation/pages/stk_mobile_privacy_page.dart';
import 'package:gym_tracker/features/profile/presentation/widgets/platform_settings_page.dart';
import 'package:gym_tracker/features/sync/presentation/backup_status_page.dart';

/// Central owner of configuration. The Perfil tab remains a read-only identity
/// dashboard with a secondary Editar action, not a list of preferences.
class ProfileSettingsPage extends ConsumerWidget {
  const ProfileSettingsPage({super.key});

  void _open(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context,WidgetRef ref) {
    final settings=ref.watch(settingsProvider);
    final colors = AppColors.of(context);
    final tokens = AppUiTokens.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: SafeArea(
        bottom: false, child: ListView(
          padding: SecondaryScreenInsets.scrollPadding(context, EdgeInsets.symmetric(horizontal: tokens.pageHorizontalPadding)),
          children: [
            SizedBox(height: tokens.itemGap),
            ActionNavigationGroup(children:[ActionNavigationTile(icon:Icons.person_outline,title:'Cuenta STK Haven',compact:true,onTap:()=>_open(context,const AccountEntryPage()))]),
            SizedBox(height:tokens.sectionGap),
            const SectionHeading(title: 'PERSONALIZACIÓN'),
            SizedBox(height: tokens.itemGap),
            ActionNavigationGroup(children: [
              ActionNavigationTile(icon:Icons.palette_outlined,title:'Aspecto',compact:true,value:switch(settings.appearance.mode){AppThemeMode.light=>'Claro',AppThemeMode.dark=>'Oscuro',AppThemeMode.system=>'Automático'},onTap:()=>_open(context,const AppearanceSettingsPage())),
              ActionNavigationTile(icon:Icons.tune_rounded,title:'Contenido e Inicio',compact:true,onTap:()=>_open(context,const PersonalizationSettingsPage())),
            ]),
            SizedBox(height:tokens.sectionGap),
            const SectionHeading(title:'PREFERENCIAS'),
            SizedBox(height:tokens.itemGap),
            ActionNavigationGroup(children:[
              ActionNavigationTile(
                icon: Icons.fitness_center_outlined,
                title: 'Entrenamiento y unidades',
                compact:true,value:settings.weightUnit.label,
                onTap: () => _open(context, const TrainingPreferencesPage()),
              ),
              ActionNavigationTile(
                icon: Icons.notifications_none_rounded,
                title: 'Notificaciones',
                compact:true,
                onTap: () => _open(context, const NotificationsSettingsPage()),
              ),
            ]),
            SizedBox(height: tokens.sectionGap),
            const SectionHeading(title: 'SERVICIOS Y PRIVACIDAD'),
            SizedBox(height: tokens.itemGap),
            ActionNavigationGroup(children: [
              ActionNavigationTile(
                icon: Icons.sports_outlined,
                title: 'Mi Coach',
                compact:true,
                onTap: () => _open(context, const CoachConnectionsPage(clientOnly: true)),
              ),
              ActionNavigationTile(
                icon: Icons.cloud_sync_outlined,
                title: 'Datos y sincronización',
                compact:true,
                onTap: () => _open(context, const BackupStatusPage()),
              ),
              ActionNavigationTile(
                icon: Icons.policy_outlined,
                title: 'Legal y privacidad',
                compact:true,
                onTap: () => _open(context, const StkMobilePrivacyPage()),
              ),
            ]),
            SizedBox(height: tokens.sectionGap),
            const SectionHeading(title: 'APP'),
            SizedBox(height: tokens.itemGap),
            ActionNavigationGroup(children: [
              ActionNavigationTile(
                icon: Icons.devices_outlined,
                title: 'App y dispositivo',
                compact:true,
                onTap: () => _open(context, const PlatformSettingsPage()),
              ),
            ]),
            SizedBox(height: tokens.sectionGap),
            Center(child: Text('STK Haven',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colors.textSecondary))),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// Account entry only. Existing authentication and backup operations remain
/// in their current owners until the account/services delivery.
class AccountEntryPage extends ConsumerWidget{
  const AccountEntryPage({super.key});
  @override
  Widget build(BuildContext context,WidgetRef ref){
    final identity=ref.watch(appIdentityProvider);
    final ui=AppUiTokens.of(context);
    void open(Widget page)=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>page));
    return Scaffold(appBar:AppBar(title:const Text('Cuenta STK Haven')),body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
      ActionNavigationGroup(children:[
        if(identity.signedIn)ActionNavigationTile(icon:Icons.account_circle_outlined,title:identity.email??'Cuenta conectada',subtitle:'Sesión iniciada',compact:true,onTap:()=>open(const BackupStatusPage()))
        else ...[
          ActionNavigationTile(icon:Icons.login,title:'Iniciar sesión',compact:true,onTap:()=>open(const CloudAuthPage())),
          ActionNavigationTile(icon:Icons.person_add_alt_1,title:'Crear cuenta',compact:true,onTap:()=>open(const CloudAuthPage(initialMode:CloudAuthMode.signUp))),
        ],
      ]),
      SizedBox(height:ui.itemGap),
      Text(identity.signedIn?'Gestiona tus copias desde Datos y sincronización.':'Puedes entrenar sin cuenta. Iniciar sesión no sube ni reemplaza tus datos locales automáticamente.',style:AppTypography.bodySmall),
    ]));
  }
}
