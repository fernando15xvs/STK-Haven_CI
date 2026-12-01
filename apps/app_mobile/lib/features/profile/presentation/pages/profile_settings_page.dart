import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/app_ui_styles.dart';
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
class ProfileSettingsPage extends StatelessWidget {
  const ProfileSettingsPage({super.key});

  void _open(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final tokens = AppUiTokens.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: SafeArea(
        bottom: false, child: ListView(
          padding: SecondaryScreenInsets.scrollPadding(context, EdgeInsets.symmetric(horizontal: tokens.pageHorizontalPadding)),
          children: [
            SizedBox(height: tokens.itemGap),
            const SectionHeading(title: 'PERSONALIZACIÓN'),
            SizedBox(height: tokens.itemGap),
            ActionNavigationGroup(children: [
              ActionNavigationTile(icon:Icons.palette_outlined,title:'Aspecto',subtitle:'Tema, colores y tipografía',onTap:()=>_open(context,const AppearanceSettingsPage())),
              ActionNavigationTile(icon:Icons.tune_rounded,title:'Personalizar',subtitle:'Inicio, bienestar y contenido de Fe',onTap:()=>_open(context,const PersonalizationSettingsPage())),
            ]),
            SizedBox(height:tokens.sectionGap),
            const SectionHeading(title:'PREFERENCIAS'),
            SizedBox(height:tokens.itemGap),
            ActionNavigationGroup(children:[
              ActionNavigationTile(
                icon: Icons.fitness_center_outlined,
                title: 'Entrenamiento y unidades',
                subtitle: 'Peso, RIR, descanso y registro de series',
                onTap: () => _open(context, const TrainingPreferencesPage()),
              ),
              ActionNavigationTile(
                icon: Icons.notifications_none_rounded,
                title: 'Notificaciones',
                subtitle: 'Entrenamiento, agua, pasos y avisos',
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
                subtitle: 'Vínculos y permisos para compartir datos',
                onTap: () => _open(context, const CoachConnectionsPage(clientOnly: true)),
              ),
              ActionNavigationTile(
                icon: Icons.cloud_sync_outlined,
                title: 'Datos y sincronización',
                subtitle: 'Copias, cuenta y exportación',
                onTap: () => _open(context, const BackupStatusPage()),
              ),
              ActionNavigationTile(
                icon: Icons.policy_outlined,
                title: 'Legal y privacidad',
                subtitle: 'Términos y uso de datos',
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
                subtitle: 'Accesibilidad, dispositivo y licencias',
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
