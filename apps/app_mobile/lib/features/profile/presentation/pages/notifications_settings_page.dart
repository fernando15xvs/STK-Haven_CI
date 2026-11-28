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
import 'package:core/features/home/application/hydration_provider.dart';
import 'package:core/features/home/application/wellness_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class NotificationsSettingsPage extends ConsumerWidget {
  const NotificationsSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                  'Escribe mensajes con título y hasta 3.000 '
                  'caracteres. Recíbelos por turnos cada 30 o 60 minutos.',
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
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Avisar si olvido finalizar'),
                subtitle: const Text(
                  'Después de 3 horas sin cambios y una vez más al día siguiente. '
                  'Nunca finaliza ni descarta la rutina automáticamente.',
                ),
                value: !kIsWeb && settings.unfinishedWorkoutRemindersEnabled,
                onChanged: kIsWeb
                    ? null
                    : (enabled) async {
                        if (enabled) {
                          final granted =
                              await WorkoutNotificationService.requestNotificationPermission();
                          if (!granted) {
                            if (context.mounted)
                              _showPermissionMessage(context);
                            return;
                          }
                        }
                        settingsNotifier.setUnfinishedWorkoutReminders(enabled);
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
                      },
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Recordatorio diario'),
                subtitle: Text(
                  kIsWeb
                      ? 'Disponible en Android y iOS.'
                      : 'Aviso a las ${_formatTime(settings.workoutReminderHour, settings.workoutReminderMinute)}.',
                ),
                value: !kIsWeb && settings.workoutRemindersEnabled,
                onChanged: kIsWeb
                    ? null
                    : (enabled) async {
                        await settingsNotifier.setWorkoutReminders(enabled);
                        if (!context.mounted) return;
                        final effective = ref
                            .read(settingsProvider)
                            .workoutRemindersEnabled;
                        if (enabled && !effective) {
                          _showPermissionMessage(context);
                        }
                      },
              ),
              if (!kIsWeb) ...[
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.schedule_outlined),
                  title: const Text('Hora'),
                  subtitle: Text(
                    _formatTime(
                      settings.workoutReminderHour,
                      settings.workoutReminderMinute,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final selected = await showTimePicker(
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
                  },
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
                  'Meta: ${hydrationPrefs.targetMl} ml · '
                  '${hydrationPrefs.reminderEnabled ? 'Avisos activos' : 'Sin avisos'}',
                ),
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.directions_walk_outlined),
                title: const Text('Pasos'),
                subtitle: Text(
                  'Meta: ${stepPrefs.targetSteps} pasos · '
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

  static String _formatTime(int hour, int minute) {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}

