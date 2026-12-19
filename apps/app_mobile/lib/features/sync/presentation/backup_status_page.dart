import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/features/sync/application/cloud_backup_allowance_provider.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/features/identity/presentation/account_entry_page.dart';
import 'package:core/features/identity/application/device_data_ownership.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/features/profile/presentation/widgets/profile_section_card.dart';
import 'package:core/core/services/backup_activity_service.dart';
import 'package:core/core/services/backup_file_service.dart';
import 'package:core/core/services/backup_service.dart';
import 'package:core/core/services/legacy_hive_import_service.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/features/profile/application/data_export_service.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/programs/data/training_program_repository.dart';
import 'package:core/features/sync/application/cloud_sync_provider.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/features/progress/presentation/pages/anatomy_audit_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

final _backupService = BackupService();
final _backupFileService = BackupFileService();

class BackupStatusPage extends ConsumerStatefulWidget {
  const BackupStatusPage({super.key});

  @override
  ConsumerState<BackupStatusPage> createState() => _BackupStatusPageState();
}

class _BackupStatusPageState extends ConsumerState<BackupStatusPage> {
  bool _localBusy = false;

  Future<void> _runLocal(Future<void> Function() operation) async {
    if (_localBusy || ref.read(cloudSyncProvider).busy) return;
    setState(() => _localBusy = true);
    try {
      await operation();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo completar la operación de datos.')));
    } finally {
      if (mounted) setState(() => _localBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloud = ref.watch(cloudSyncProvider);
    final allowance=cloud.signedIn?ref.watch(cloudBackupAllowanceProvider):null;
    final policy=allowance!=null&&!allowance.isLoading&&!allowance.hasError?allowance.value:null;
    final syncNotifier = ref.read(cloudSyncProvider.notifier);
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
            padding: SecondaryScreenInsets.scrollPadding(context, AppUiTokens.of(context).pageInsets()),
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
                title: 'Copia en la nube',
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
                    FilledButton.icon(onPressed:_localBusy||cloud.busy?null:()=>Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>const AccountEntryPage())),icon:const Icon(Icons.person_outline),label:const Text('Gestionar cuenta')),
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
                      trailing: IconButton(tooltip:'Actualizar estado de copia',onPressed:_localBusy||cloud.busy?null:syncNotifier.refreshRemoteMetadata,icon:const Icon(Icons.refresh)),
                    ),
                    const Divider(height: 1),
                    const Text('Copias manuales: tú eliges cuándo subir o restaurar.'),
                    if(allowance?.isLoading==true)const LinearProgressIndicator(),
                    if(policy?.enforced==true)Text(policy!.uploadLimit==null?'Tu cuenta no tiene autorización activa de subida. Puedes restaurar tu copia.':'Subidas utilizadas: ${policy.uploadsUsed}/${policy.uploadLimit}'),
                    if(allowance?.hasError==true)TextButton(onPressed:()=>ref.invalidate(cloudBackupAllowanceProvider),child:const Text('Comprobar límites de la cuenta')),
                    const SizedBox(height:8),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _localBusy || cloud.busy || policy?.canUpload==false
                                ? null
                                : () async {
                                  final uid=ref.read(appIdentityProvider).userId;
                                  if(!await DeviceDataOwnership.canPublish(uid)){
                                    if(context.mounted)await Navigator.of(context).push<void>(MaterialPageRoute(builder:(_)=>const AccountEntryPage()));return;
                                  }
                                  if(!context.mounted)return;
                                  final approved=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('¿Subir copia?'),content:const Text('Se reemplazará la copia anterior de esta cuenta con los datos de este dispositivo.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Subir'))]));
                                  if(approved==true&&context.mounted&&ref.read(appIdentityProvider).userId==uid)await syncNotifier.uploadCurrentDevice();
                                },
                            icon: const Icon(Icons.cloud_upload_outlined),
                            label: const Text('Subir copia'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _localBusy || cloud.busy ||
                                    ref.watch(activeWorkoutProvider).session != null
                                ? null
                                : () async {
                                    await syncNotifier.restoreFromCloud(
                                      confirmPreview: (parsed) async {
                                        if (!context.mounted) return false;
                                        return await _showRestorePreview(context, ref, parsed, cloud: true) == true;
                                      },
                                    );
                                  },
                            icon: const Icon(Icons.cloud_download_outlined),
                            label: const Text('Restaurar copia'),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_localBusy || cloud.busy) ...[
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
                    onTap: _localBusy || cloud.busy ? null : () => _runLocal(() async {
                      try {
                        await ref.read(settingsProvider.notifier).flushPendingWrites();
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
                    }),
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
                    onTap: _localBusy || cloud.busy ? null : () => _runLocal(() => _restoreLocalBackup(context, ref)),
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
                    onTap: _localBusy || cloud.busy
                        ? null
                        : () => _runLocal(() => _importLegacyArchives(context, ref)),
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
              const PremiumCard(
                child: Padding(
                  padding: EdgeInsets.zero,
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

    final openingUser=ref.read(appIdentityProvider).userId;
    const importer = LegacyHiveImportService();
    final refreshSettled = ref.read(restoredDataInvalidatorProvider);
    DeviceDataRestoreLease? ownershipLease;
    var refreshed = false;
    try {
      final previewEpoch = WorkoutOperationGuard.captureStorageEpoch();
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

      if(ref.read(appIdentityProvider).userId!=openingUser||ref.read(cloudSyncProvider).busy)return;
      WorkoutOperationGuard.requireStorageEpoch(previewEpoch);
      final lease = await DeviceDataOwnership.beginRestore();
      ownershipLease = lease;
      if(!context.mounted||ref.read(appIdentityProvider).userId!=openingUser||ref.read(activeWorkoutProvider).session!=null||ref.read(cloudSyncProvider).busy)return;
      final result = await importer.importRecognized(
        ownershipLease: lease,
        allowCommit: () => context.mounted &&
            ref.read(appIdentityProvider).userId == openingUser &&
            ref.read(activeWorkoutProvider).session == null &&
            !ref.read(cloudSyncProvider).busy,
      );
      if (result.imported > 0) {
        await TrainingProgramRepository.fromHive().hydrateFromBackupMetadata();
        await BackupActivityService.markRestored(source: 'archivo antiguo');
        ref.read(restoredDataInvalidatorProvider)();
        refreshed = true;
      }
      await DeviceDataOwnership.requireReview(lease);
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
    } finally {
      if (ownershipLease != null) {
        if (!refreshed &&
            DeviceDataOwnership.canRefreshSettledRestore(ownershipLease)) {
          try { refreshSettled(); } catch (_) {}
        }
        DeviceDataOwnership.releaseRestore(ownershipLease);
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

    final openingUser = ref.read(appIdentityProvider).userId;
    final previewEpoch = WorkoutOperationGuard.captureStorageEpoch();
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
    final confirm = await _showRestorePreview(context, ref, parsed, cloud: false);

    if (!context.mounted || confirm != true) return;
    if (ref.read(appIdentityProvider).userId != openingUser || ref.read(cloudSyncProvider).busy) return;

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

    final refreshSettled = ref.read(restoredDataInvalidatorProvider);
    DeviceDataRestoreLease? ownershipLease;
    var refreshed = false;
    try {
      await ref.read(settingsProvider.notifier).flushPendingWrites();
      WorkoutOperationGuard.requireStorageEpoch(previewEpoch);
      final lease = await DeviceDataOwnership.beginRestore();
      ownershipLease = lease;
      await _backupService.restoreBackup(
        parsed,
        schemaVersion: result.schemaVersion ??
            BackupService.currentBackupSchemaVersion,
        ownershipLease: lease,
        allowCommit: () => context.mounted && ref.read(appIdentityProvider).userId == openingUser &&
            ref.read(activeWorkoutProvider).session == null && !ref.read(cloudSyncProvider).busy,
      );
      await TrainingProgramRepository.fromHive().hydrateFromBackupMetadata();
      // Record a restore only after Hive/program hydration succeeds.
      await BackupActivityService.markRestored(source: 'local');
      ref.read(restoredDataInvalidatorProvider)();
      refreshed = true;
      await DeviceDataOwnership.requireReview(lease);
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
    } finally {
      if (ownershipLease != null) {
        if (!refreshed &&
            DeviceDataOwnership.canRefreshSettledRestore(ownershipLease)) {
          try { refreshSettled(); } catch (_) {}
        }
        DeviceDataOwnership.releaseRestore(ownershipLease);
      }
    }
  }

  static Future<bool?> _showRestorePreview(BuildContext context, WidgetRef ref, Map<String, dynamic> parsed, {required bool cloud}) {
    final routines = (parsed['routines'] as List?)?.length ?? 0;
    final workouts = (parsed['workouts'] as List?)?.length ?? 0;
    final exercises = (parsed['exercises'] as List?)?.length ?? 0;
    final prs = (parsed['personalRecords'] as List?)?.length ?? 0;
    final openingUser = ref.read(appIdentityProvider).userId;
    var exporting = false;
    String? exportMessage;
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, update) => PopScope(
        canPop: !exporting,
        child: AlertDialog(
          title: Text(cloud ? 'Restaurar copia de la nube' : 'Restaurar copia local'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Contenido de la copia:\n$routines rutinas\n$workouts entrenamientos\n$exercises ejercicios\n$prs récords personales'),
              const SizedBox(height: 12),
              const Text('Reemplazará los datos actuales. Puedes exportar una copia preventiva antes de continuar.'),
              if (exportMessage != null) Text(exportMessage!),
              if (exporting) const LinearProgressIndicator(),
            ],
          )),
          actions: [
            TextButton(onPressed: exporting ? null : () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
            TextButton(onPressed: exporting ? null : () async {
              update(() { exporting = true; exportMessage = null; });
              try {
                if (!context.mounted || ref.read(appIdentityProvider).userId != openingUser || ref.read(activeWorkoutProvider).session != null) throw StateError('Context changed');
                await ref.read(settingsProvider.notifier).flushPendingWrites();
                if (!context.mounted || ref.read(appIdentityProvider).userId != openingUser || ref.read(activeWorkoutProvider).session != null) throw StateError('Context changed');
                await _backupFileService.exportFile(_backupService.createBackup());
                if (dialogContext.mounted) update(() => exportMessage = 'Comprueba que el archivo se guardó fuera de la app.');
              } catch (_) {
                if (dialogContext.mounted) update(() => exportMessage = 'No se pudo exportar. Puedes cancelar y volver a intentar.');
              } finally {
                if (dialogContext.mounted) update(() => exporting = false);
              }
            }, child: const Text('Exportar copia actual')),
            FilledButton(onPressed: exporting ? null : () => Navigator.pop(dialogContext, true), child: const Text('Restaurar')),
          ],
        ),
      )),
    );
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

