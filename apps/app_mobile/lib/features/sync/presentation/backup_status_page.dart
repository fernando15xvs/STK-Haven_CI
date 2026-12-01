import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/features/identity/presentation/cloud_auth_page.dart';
import 'package:gym_tracker/features/profile/presentation/widgets/profile_section_card.dart';
import 'package:core/core/services/backup_activity_service.dart';
import 'package:core/core/services/backup_file_service.dart';
import 'package:core/core/services/backup_service.dart';
import 'package:core/core/services/legacy_hive_import_service.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/faith/application/reflection_journal_provider.dart';
import 'package:core/features/habits/application/habit_study_timer_provider.dart';
import 'package:core/features/habits/application/habit_tasks_provider.dart';
import 'package:core/features/habits/application/study_plan_provider.dart';
import 'package:core/features/profile/application/data_export_service.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:core/features/programs/data/training_program_repository.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/progress/application/body_measurement_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/sync/application/cloud_sync_provider.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/workout/application/providers/personal_record_provider.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/features/progress/presentation/pages/anatomy_audit_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

final _backupService = BackupService();
final _backupFileService = BackupFileService();

class BackupStatusPage extends ConsumerWidget {
  const BackupStatusPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cloud = ref.watch(cloudSyncProvider);
    final syncNotifier = ref.read(cloudSyncProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final activity = Hive.box(HiveBoxes.analyticsCache);

    return Scaffold(
      appBar: AppBar(title: const Text('Datos y sincronización')),
      body: ValueListenableBuilder<Box<dynamic>>(
        valueListenable: activity.listenable(
          keys: const [
            BackupActivityService.lastLocalExportKey,
            BackupActivityService.lastRestoreKey,
            BackupActivityService.lastRestoreSourceKey,
          ],
        ),
        builder: (context, _, __) {
          final local = BackupActivityService.lastLocalExportAt;
          final restore = BackupActivityService.lastRestoreAt;
          final restoreSource = BackupActivityService.lastRestoreSource;

          return ListView(
            padding: SecondaryScreenInsets.scrollPadding(context, const EdgeInsets.all(16)),
            children: [
              ListTile(
                key:const ValueKey('open_anatomy_audit'),
                leading:const Icon(Icons.fact_check_outlined),
                title:const Text('Diagnóstico de datos'),
                subtitle:const Text('Revisión anatómica de etiquetas y referencias históricas'),
                trailing:const Icon(Icons.chevron_right),
                onTap:()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>const AnatomyAuditPage())),
              ),

              ProfileSectionCard(
                title: 'Nube',
                children: [
                  if (!cloud.signedIn) ...[
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.cloud_off_outlined),
                      title: Text('Solo local por defecto'),
                      subtitle: Text(
                        'Tus datos permanecen en este dispositivo hasta que decidas iniciar sesión y subir una copia.',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: cloud.busy
                                ? null
                                : () => Navigator.of(context).push<bool>(
                                      MaterialPageRoute<bool>(builder: (_) =>
                                        const CloudAuthPage()),
                                    ),
                            icon: const Icon(Icons.login),
                            label: const Text('Iniciar sesión'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: cloud.busy
                                ? null
                                : () => Navigator.of(context).push<bool>(
                                      MaterialPageRoute<bool>(builder: (_) =>
                                        const CloudAuthPage(
                                          initialMode: CloudAuthMode.signUp,
                                        )),
                                    ),
                            icon: const Icon(Icons.person_add_alt_1),
                            label: const Text('Crear cuenta'),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.cloud_done_outlined),
                      title: Text(cloud.email ?? 'Cuenta de sincronización'),
                      subtitle: Text(
                        cloud.remoteUpdatedAt == null
                            ? 'Todavía no hay copia en la nube.'
                            : 'Última copia: ${_formatDate(cloud.remoteUpdatedAt!)}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Cerrar sesión',
                        onPressed: cloud.busy ? null : syncNotifier.signOut,
                        icon: const Icon(Icons.logout),
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Marcar sincronización como activa'),
                      subtitle: const Text(
                        'La sincronización sigue siendo manual: tú eliges cuándo subir o restaurar.',
                      ),
                      value: settings.cloudSyncEnabled,
                      onChanged: settingsNotifier.setCloudSyncEnabled,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: cloud.busy
                                ? null
                                : syncNotifier.uploadCurrentDevice,
                            icon: const Icon(Icons.cloud_upload_outlined),
                            label: const Text('Subir dispositivo'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: cloud.busy ||
                                    ref.watch(activeWorkoutProvider).session != null
                                ? null
                                : () async {
                                    final confirmed =
                                        await showDialog<bool>(
                                      context: context,
                                      builder: (dialogContext) => AlertDialog(
                                        title: const Text(
                                          'Restaurar copia de la nube',
                                        ),
                                        content: const Text(
                                          'La copia remota reemplazará los datos locales de este dispositivo. No se mezclan datos silenciosamente. Finaliza cualquier entrenamiento antes de restaurar.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(
                                              dialogContext,
                                              false,
                                            ),
                                            child: const Text('Cancelar'),
                                          ),
                                          FilledButton(
                                            onPressed: () => Navigator.pop(
                                              dialogContext,
                                              true,
                                            ),
                                            child: const Text('Restaurar'),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed == true) {
                                      await syncNotifier.restoreFromCloud();
                                    }
                                  },
                            icon: const Icon(Icons.cloud_download_outlined),
                            label: const Text('Restaurar nube'),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (cloud.busy) ...[
                    const SizedBox(height: 14),
                    const LinearProgressIndicator(),
                  ],
                  if (cloud.message != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      cloud.message!,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: cloud.isError
                                ? Theme.of(context).colorScheme.error
                                : Theme.of(context).colorScheme.primary,
                          ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              ProfileSectionCard(
                title: 'Copias locales',
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.save_alt_rounded),
                    title: const Text('Crear copia local'),
                    subtitle: Text(
                      local == null
                          ? 'Genera un archivo JSON que puedes guardar donde quieras.'
                          : 'Última copia: ${_formatDate(local)}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      try {
                        final jsonString = _backupService.createBackup();
                        await _backupFileService.exportFile(jsonString);
                      } catch (_) {
                        // Native share errors may contain private paths.
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'No se pudo exportar la copia. '
                                'Comprueba los permisos y el espacio disponible.',
                              ),
                            ),
                          );
                        }
                      }
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.restore_rounded),
                    title: const Text('Restaurar copia local'),
                    subtitle: Text(
                      restore == null
                          ? 'Restaura desde un archivo JSON de STK Haven.'
                          : 'Última restauración: ${_formatDate(restore)}'
                              ' · ${restoreSource ?? 'origen no especificado'}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _restoreLocalBackup(context, ref),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.history_rounded),
                    title: const Text('Recuperar datos de una versión antigua'),
                    subtitle: const Text(
                      'Buscar rutinas, ejercicios y entrenamientos anteriores '
                      'sin borrar sus archivos originales.',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: cloud.busy
                        ? null
                        : () => _importLegacyArchives(context, ref),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ProfileSectionCard(
                title: 'Exportación',
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.table_chart_outlined),
                    title: const Text('Exportar entrenamientos a CSV'),
                    subtitle: const Text(
                      'Crea un archivo compatible con Excel y hojas de cálculo.',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      final history = ref.read(workoutHistoryProvider);
                      if (history.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content:
                                Text('No hay entrenamientos para exportar.'),
                          ),
                        );
                        return;
                      }
                      try {
                        await DataExportService()
                            .exportWorkoutsToCSV(history);
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'No se pudieron exportar los entrenamientos. '
                                'Comprueba los permisos y el espacio disponible.',
                              ),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    '“Subir” hace que este dispositivo sea la copia remota de referencia. '
                    '“Restaurar” reemplaza los datos locales con la copia elegida. '
                    'STK Haven no mezcla ni sobrescribe silenciosamente.',
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static Future<void> _importLegacyArchives(
    BuildContext context,
    WidgetRef ref,
  ) async {
    if (ref.read(activeWorkoutProvider).session != null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Termina tu entrenamiento antes de importar datos.'),
      ));
      return;
    }

    const importer = LegacyHiveImportService();
    try {
      final scan = await importer.inspect();
      if (!context.mounted) return;
      if (!scan.safeToImport) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
            'Algunos datos antiguos tienen un formato no compatible. '
            'No se importó nada y sus archivos permanecen intactos.',
          ),
        ));
        return;
      }
      if (scan.recognized == 0) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No se encontraron registros antiguos compatibles.'),
        ));
        return;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Importar archivos antiguos'),
          content: Text(
            'Encontrados en este dispositivo:\n\n'
            '${scan.routines.length} rutinas\n'
            '${scan.workouts.length} entrenamientos\n'
            '${scan.exercises.length} ejercicios\n\n'
            'Se añadirán solo registros con IDs nuevos. '
            'Los datos actuales tienen prioridad y los archivos antiguos '
            'nunca se borrarán. Pueden pertenecer a otra cuenta: confirma '
            'que son tuyos antes de continuar. '
            'No se subirán automáticamente a la nube.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Importar'),
            ),
          ],
        ),
      );
      if (!context.mounted || confirmed != true) return;
      // Never import over a workout started while the dialog was open.
      if (ref.read(activeWorkoutProvider).session != null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Termina tu entrenamiento antes de importar datos.'),
        ));
        return;
      }

      final result = await importer.importRecognized();
      if (result.imported > 0) {
        await TrainingProgramRepository.fromHive().hydrateFromBackupMetadata();
        await BackupActivityService.markRestored(source: 'archivo antiguo');
        ref.invalidate(settingsProvider);
        ref.invalidate(reflectionJournalProvider);
        ref.invalidate(userExperienceProfileProvider);
        ref.invalidate(habitTasksProvider);
        ref.invalidate(habitStudyTimerProvider);
        ref.invalidate(studyPlanEnrollmentsProvider);
        ref.invalidate(trainingProgramListProvider);
        ref.invalidate(routineListProvider);
        ref.invalidate(exerciseListProvider);
        ref.invalidate(workoutHistoryProvider);
        ref.invalidate(personalRecordRepositoryProvider);
        ref.invalidate(bodyMeasurementProvider);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            'Importados: ${result.imported}. '
            'IDs ya existentes conservados: ${result.duplicateIds}.',
          ),
        ));
      }
    } catch (_) {
      // Never print raw Hive errors or filesystem paths in a public snackbar.
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
            'No se pudo importar el historial antiguo de forma segura. '
            'Se conservaron los archivos originales.',
          ),
        ));
      }
    }
  }

  static Future<void> _restoreLocalBackup(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final activeWorkout = ref.read(activeWorkoutProvider);
    if (activeWorkout.session != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Termina tu entrenamiento actual antes de restaurar una copia.',
          ),
        ),
      );
      return;
    }

    final jsonString = await _backupFileService.pickBackupFile();
    if (jsonString == null) return;

    final result = _backupService.validateBackup(jsonString);
    if (!context.mounted) return;

    if (!result.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.errorMessage ?? 'No se pudo leer esta copia.',
          ),
        ),
      );
      return;
    }

    final parsed = result.parsedData!;
    // Older supported backups may omit collections introduced later.
    // The preview must not crash after a successful validation.
    final routines = (parsed['routines'] as List?)?.length ?? 0;
    final workouts = (parsed['workouts'] as List?)?.length ?? 0;
    final exercises = (parsed['exercises'] as List?)?.length ?? 0;
    final prs = (parsed['personalRecords'] as List?)?.length ?? 0;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restaurar copia local'),
        content: Text(
          'Contenido:\n\n'
          '$routines rutinas\n'
          '$workouts entrenamientos\n'
          '$exercises ejercicios\n'
          '$prs récords personales\n\n'
          'Este proceso reemplazará los datos actuales del dispositivo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );

    if (!context.mounted || confirm != true) return;

    // A session could have started while the picker or confirmation dialog
    // was visible. Re-check before changing any Hive box.
    if (ref.read(activeWorkoutProvider).session != null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Termina tu entrenamiento actual antes de restaurar una copia.',
            ),
          ),
        );
      }
      return;
    }

    try {
      await _backupService.restoreBackup(
        parsed,
        schemaVersion: result.schemaVersion ??
            BackupService.currentBackupSchemaVersion,
      );
      await TrainingProgramRepository.fromHive().hydrateFromBackupMetadata();
      // Record a restore only after Hive/program hydration succeeds.
      await BackupActivityService.markRestored(source: 'local');
      ref.invalidate(settingsProvider);
      ref.invalidate(reflectionJournalProvider);
      ref.invalidate(userExperienceProfileProvider);
      ref.invalidate(habitTasksProvider);
      ref.invalidate(habitStudyTimerProvider);
      ref.invalidate(studyPlanEnrollmentsProvider);
      ref.invalidate(trainingProgramListProvider);
      ref.invalidate(routineListProvider);
      ref.invalidate(exerciseListProvider);
      ref.invalidate(workoutHistoryProvider);
      ref.invalidate(personalRecordRepositoryProvider);
      ref.invalidate(bodyMeasurementProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Copia restaurada correctamente.'),
          ),
        );
      }
    } catch (_) {
      // Hive/native errors may include filesystem paths and private values.
      // The backup remains available; do not echo exceptions in the UI.
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo completar la restauración. '
              'Revisa tus datos y conserva el archivo de respaldo.',
            ),
          ),
        );
      }
    }
  }

  static String _formatDate(DateTime value) {
    final local = value.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} $hour:$minute';
  }
}

