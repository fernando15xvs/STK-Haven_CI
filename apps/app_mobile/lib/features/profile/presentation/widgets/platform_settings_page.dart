import 'package:gym_tracker/features/profile/presentation/widgets/profile_section_card.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/faith/data/bible_public_domain_source.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gym_tracker/platform/workout/mobile_workout_notification_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PlatformSettingsPage extends ConsumerStatefulWidget {
  const PlatformSettingsPage({super.key});

  @override
  ConsumerState<PlatformSettingsPage> createState() => _PlatformSettingsPageState();
}

class _PlatformSettingsPageState extends ConsumerState<PlatformSettingsPage> with WidgetsBindingObserver {
  late Future<({String version, String motion, bool? notifications})> _diagnostics;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _diagnostics = _readDiagnostics();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() => _diagnostics = _readDiagnostics());
    }
  }

  Future<({String version, String motion, bool? notifications})> _readDiagnostics() async {
    String version = 'No disponible';
    String motion = 'No se pudo comprobar';
    bool? notifications;
    try {
      final data = await const MethodChannel('stk_haven/device_diagnostics').invokeMapMethod<String, String>('read');
      final name = data?['version'];
      final build = data?['build'];
      if (name != null && name.isNotEmpty) version = build == null || build.isEmpty ? name : '$name ($build)';
      motion = switch (data?['motion']) {
        'authorized' => 'Permiso concedido',
        'not_granted' => 'Permiso no concedido',
        'not_required' => 'No requiere permiso en esta versión del sistema',
        'restricted' => 'Restringido por el sistema',
        'not_determined' => 'Todavía no solicitado',
        'unavailable' => 'No disponible en este dispositivo',
        _ => 'No se pudo comprobar',
      };
    } catch (_) {}
    try {
      notifications = await MobileWorkoutNotificationService.notificationPermissionStatus();
    } catch (_) {}
    return (version: version, motion: motion, notifications: notifications);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final tokens = AppUiTokens.of(context);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('App y dispositivo')),
      body: ListView(
        padding: SecondaryScreenInsets.scrollPadding(context, tokens.pageInsets()),
        children: [
          ProfileSectionCard(
            title: 'Accesibilidad',
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reducir movimiento'),
                subtitle: const Text(
                  'Reduce transiciones y efectos para una interfaz más estable.',
                ),
                value: settings.reduceMotion || settings.performanceMode==PerformanceMode.savings,
                onChanged: notifier.setReduceMotion,
              ),
              const Divider(height: 1),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.accessibility_new_outlined),
                title: Text('Preferencias del sistema'),
                subtitle: Text(
                  'STK Haven también respeta las preferencias de accesibilidad del sistema operativo.',
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.sectionGap),
          ProfileSectionCard(
            title: 'Funciones del dispositivo',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.directions_walk_outlined),
                title: const Text('Movimiento y pasos'),
                subtitle: Text(
                  kIsWeb ? 'Disponible en Android y iOS.' : 'Permiso del sistema; no garantiza que el sensor esté registrando pasos.',
                ),
              ),
              const Divider(height: 1),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.storage_outlined),
                title: Text('Datos locales'),
                subtitle: Text(
                  'La app es local-first. Las copias y la sincronización se administran desde “Datos y sincronización”.',
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.sectionGap),
          ProfileSectionCard(
            title: 'Diagnóstico del dispositivo',
            children: [
              FutureBuilder<({String version, String motion, bool? notifications})>(
                future: _diagnostics,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
                  final data = snapshot.data;
                  return Column(children: [
                    ListTile(contentPadding: EdgeInsets.zero, title: const Text('Notificaciones del sistema'),
                      subtitle: Text(data?.notifications == true ? 'Permiso concedido' : data?.notifications == false ? 'Permiso no concedido' : 'No se pudo comprobar')),
                    const Divider(height: 1),
                    ListTile(contentPadding: EdgeInsets.zero, title: const Text('Permiso de movimiento'), subtitle: Text(data?.motion ?? 'No se pudo comprobar')),
                    const Divider(height: 1),
                    ListTile(contentPadding: EdgeInsets.zero, title: const Text('Versión instalada'), subtitle: Text(data?.version ?? 'No disponible')),
                  ]);
                },
              ),
              TextButton.icon(
                onPressed: () => setState(() => _diagnostics = _readDiagnostics()),
                icon: const Icon(Icons.refresh), label: const Text('Volver a comprobar'),
              ),
            ],
          ),
          SizedBox(height: tokens.sectionGap),
          ProfileSectionCard(
            title: 'Acerca de',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.menu_book_outlined),
                title: const Text('Contenido bíblico'),
                subtitle: const Text(
                  '${BiblePublicDomainSource.translationName} · '
                  '${BiblePublicDomainSource.licenseName}',
                ),
                trailing: const Icon(Icons.info_outline),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Fuente del contenido bíblico'),
                    content: const Text(
                      'Traducción: ${BiblePublicDomainSource.translationName}\n'
                      'Fuente: ${BiblePublicDomainSource.sourceName}\n'
                      'Snapshot: ${BiblePublicDomainSource.sourceTag}\n'
                      'Licencia: ${BiblePublicDomainSource.licenseName}\n\n'
                      'La Biblia solo se prepara cuando el módulo Fe está habilitado.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: const Text('Cerrar'),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.description_outlined),
                title: const Text('Licencias de software'),
                subtitle: const Text(
                  'Consulta los avisos de Flutter y de las dependencias incluidas.',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'STK Haven',
                  // Do not display a hard-coded version that can differ from the installed build.
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

