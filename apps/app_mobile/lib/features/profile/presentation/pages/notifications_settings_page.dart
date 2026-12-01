import 'package:gym_tracker/core/theme/components/app_date_picker.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/features/nutrition/presentation/pages/nutrition_intelligence_page_mobile.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/features/progress/application/body_measurement_provider.dart';
import 'package:gym_tracker/features/profile/presentation/widgets/profile_section_card.dart';
import 'package:gym_tracker/features/progress/presentation/widgets/measurement_reminder_controls.dart';
import 'package:core/core/services/workout_notification_service.dart';
import 'package:gym_tracker/features/faith/presentation/verse_notification_settings_page.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:gym_tracker/features/profile/presentation/pages/personal_reminder_page.dart';
import 'package:core/features/home/application/wellness_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class NotificationsSettingsPage extends ConsumerStatefulWidget {
  const NotificationsSettingsPage({super.key});

  @override
  ConsumerState<NotificationsSettingsPage> createState()=>_NotificationsSettingsPageState();
}
class _NotificationsSettingsPageState extends ConsumerState<NotificationsSettingsPage>{
  bool _busy=false;
  Future<void> _run(Future<void> Function() operation)async{
    if(_busy)return;
    setState(()=>_busy=true);
    try{await operation();}catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo actualizar el aviso. Reinténtalo.')));
    }finally{if(mounted)setState(()=>_busy=false);}
  }
  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final tokens = AppUiTokens.of(context);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final hydrationPrefs = ref.watch(hydrationPreferencesProvider);
    final stepPrefs = ref.watch(stepGoalPreferencesProvider);
    final faithEnabled = ref.watch(
      userExperienceProfileProvider.select(
        (profile) => profile.value?.faithEnabled ?? false,
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Notificaciones')),
      body: ListView(
        padding: SecondaryScreenInsets.scrollPadding(context, tokens.pageInsets()),
        children: [
          ProfileSectionCard(
            title: 'Mensajes personales',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.favorite_outline_rounded),
                title: const Text('Mis mensajes personales'),
                subtitle: const Text(
                  'Mensajes escritos y avisos privados.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => const PersonalReminderPage(),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.sectionGap),
          ProfileSectionCard(
            title: 'Entrenamiento',
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Avisar si olvido finalizar'),
                subtitle: const Text(
                  'Tras 3 horas sin cambios y al día siguiente. No cierra tu sesión.',
                ),
                value: !kIsWeb && settings.unfinishedWorkoutRemindersEnabled,
                onChanged: kIsWeb || _busy
                    ? null
                    : (enabled) => _run(() async {
                        if (enabled) {
                          final granted =
                              await WorkoutNotificationService.requestNotificationPermission();
                          if (!granted) {
                            if (context.mounted)
                              _showPermissionMessage(context);
                            return;
                          }
                        }
                        if (!enabled) {
                          await WorkoutNotificationService.cancelUnfinishedWorkoutReminders();
                        } else {
                          final session = ref
                              .read(activeWorkoutProvider)
                              .session;
                          if (session != null) {
                            await WorkoutNotificationService.scheduleUnfinishedWorkoutReminder(
                              lastActivityAt:
                                  ref
                                      .read(activeWorkoutRepositoryProvider)
                                      .lastActivityAt ??
                                  session.startedAt,
                              workoutName: session.routineNameSnapshot,
                            );
                          }
                        }
                        settingsNotifier.setUnfinishedWorkoutReminders(enabled);
                      }),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Recordatorio de entrenamiento'),
                subtitle: Text(
                  kIsWeb ? 'Disponible en Android y iOS.' : 'Aviso en los días y la hora elegidos.',
                ),
                value: !kIsWeb && settings.workoutRemindersEnabled,
                onChanged: kIsWeb || _busy
                    ? null
                    : (enabled) => _run(() async {
                        await settingsNotifier.setWorkoutReminders(enabled);
                        if (!context.mounted) return;
                        final effective = ref
                            .read(settingsProvider)
                            .workoutRemindersEnabled;
                        if (enabled && !effective) {
                          _showPermissionMessage(context);
                        }
                      }),
              ),
              if (!kIsWeb && settings.workoutRemindersEnabled) ...[
                const Divider(height: 1),
                const Text('Días de entrenamiento'),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (var i = 0; i < 7; i++)
                    FilterChip(
                      label: Text(const ['Lun','Mar','Mié','Jue','Vie','Sáb','Dom'][i]),
                      selected: (settings.workoutReminderDaysMask & (1 << i)) != 0,
                      onSelected: _busy ? null : (selected) => _run(() async {
                        final mask = selected ? settings.workoutReminderDaysMask | (1 << i) : settings.workoutReminderDaysMask & ~(1 << i);
                        if (mask == 0) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Elige al menos un día o desactiva el aviso.')));
                          return;
                        }
                        if (!await settingsNotifier.setWorkoutReminderDays(mask) && context.mounted) _showPermissionMessage(context);
                      }),
                    ),
                ]),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.schedule_outlined),
                  title: const Text('Hora'),
                  subtitle: Text(
                    TimeOfDay(hour:settings.workoutReminderHour,minute:settings.workoutReminderMinute).format(context),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy?null:()=>_run(() async {
                    final selected = await AppTimePicker.show(
                      context: context,
                      initialTime: TimeOfDay(
                        hour: settings.workoutReminderHour,
                        minute: settings.workoutReminderMinute,
                      ),
                    );
                    if (selected != null) {
                      await settingsNotifier.setWorkoutReminderTime(
                        hour: selected.hour,
                        minute: selected.minute,
                      );
                    }
                  }),
                ),
              ],
            ],
          ),
          SizedBox(height: tokens.sectionGap),
          ProfileSectionCard(
            title: 'Medidas corporales',
            children: [
              MeasurementReminderControls(
                measurements: ref.watch(bodyMeasurementProvider),
              ),
            ],
          ),
          SizedBox(height: tokens.sectionGap),
          ProfileSectionCard(
            title: 'Bienestar',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.water_drop_outlined),
                title: const Text('Hidratación'),
                subtitle: Text(
                  '${hydrationPrefs.reminderEnabled ? 'Avisos activos' : 'Sin avisos'}',
                ),
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.directions_walk_outlined),
                title: const Text('Pasos'),
                subtitle: Text(
                  
                  '${stepPrefs.reminderEnabled ? 'Avisos activos' : 'Sin avisos'}',
                ),
              ),
              const Divider(height: 1),
              ListTile(
                key: const ValueKey('notifications_open_nutrition'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Configurar en Nutrición'),
                subtitle: const Text('Metas, horarios y recordatorios de agua y pasos.'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => const NutritionIntelligencePageMobile(),
                  ),
                ),
              ),
            ],
          ),
          if (faithEnabled) ...[
            SizedBox(height: tokens.sectionGap),
            ProfileSectionCard(
              title: 'Versículos',
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Versículos durante el día'),
                  subtitle: const Text(
                    'Elige intervalos o una o varias horas. Comprueba y prueba los avisos.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: kIsWeb
                      ? null
                      : () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                const VerseNotificationSettingsPage(),
                          ),
                        ),
                ),
              ],
            ),
          ],
          SizedBox(height: tokens.sectionGap),
          const PremiumCard(
            child: Text(
              'STK Haven usa recordatorios locales del dispositivo. '
              'La hora se interpreta en la zona horaria actual del teléfono.',
            ),
          ),
        ],
      ),
    );
  }

  static void _showPermissionMessage(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'No se concedió permiso para notificaciones. '
          'Puedes activarlo desde los ajustes del sistema.',
        ),
      ),
    );
  }

}
