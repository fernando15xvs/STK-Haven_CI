import 'package:gym_tracker/features/profile/presentation/widgets/profile_section_card.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/faith/data/bible_public_domain_source.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PlatformSettingsPage extends ConsumerWidget {
  const PlatformSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final tokens = AppUiTokens.of(context);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('App y dispositivo')),
      body: ListView(
        padding: SecondaryScreenInsets.scrollPadding(context, tokens.pageInsets()),
        children: [
          ProfileSectionCard(
            title: 'Rendimiento y accesibilidad',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.speed_outlined),
                title: const Text('Modo rendimiento'),
                subtitle: Text(
                  switch (settings.performanceMode) {
                    PerformanceMode.automatic =>
                      'Equilibra presentación, batería y preferencias del sistema.',
                    PerformanceMode.quality =>
                      'Prioriza la presentación visual cuando el dispositivo puede sostenerla.',
                    PerformanceMode.savings =>
                      'Reduce animaciones y coste gráfico antes de reducir funcionalidad.',
                  },
                ),
              ),
              DropdownButton<PerformanceMode>(
                  isExpanded: true,
                  value: settings.performanceMode,
                  items: PerformanceMode.values
                      .map(
                        (mode) => DropdownMenuItem(
                          value: mode,
                          child: Text(mode.label),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value != null) notifier.setPerformanceMode(value);
                  },
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reducir movimiento'),
                subtitle: const Text(
                  'Reduce transiciones y efectos para una interfaz más estable.',
                ),
                value: settings.reduceMotion,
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
                  kIsWeb
                      ? 'El contador de pasos está disponible en la app móvil.'
                      : 'STK Haven usa el contador nativo del dispositivo y actualiza el progreso automáticamente.',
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

