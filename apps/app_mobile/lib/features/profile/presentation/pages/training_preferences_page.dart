import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/core/utils/weight_converter.dart';
import 'package:gym_tracker/features/profile/presentation/widgets/profile_section_card.dart';
import 'package:core/features/profile/application/unilateral_rest_choices.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class TrainingPreferencesPage extends ConsumerWidget {
  const TrainingPreferencesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final tokens = AppUiTokens.of(context);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Entrenamiento y unidades')),
      body: ListView(
        padding: SecondaryScreenInsets.scrollPadding(context, tokens.pageInsets()),
        children: [
          ProfileSectionCard(
            title: 'Unidades y progresión',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Unidad de peso'),
                subtitle: const Text(
                  'Se usa en entrenamientos, progresión y registros.',
                ),
                trailing: DropdownButton<WeightUnit>(
                  value: settings.weightUnit,
                  items: WeightUnit.values
                      .map(
                        (unit) => DropdownMenuItem(
                          value: unit,
                          child: Text(unit.label.toUpperCase()),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (unit) {
                    if (unit != null) notifier.setWeightUnit(unit);
                  },
                ),
              ),
              const Divider(height: 1),
              Builder(
                builder: (context) {
                  final unit = settings.weightUnit;
                  final options = unit == WeightUnit.kg
                      ? const [1.25, 2.5, 5.0]
                      : const [2.5, 5.0, 10.0];
                  final current = WeightConverter.displayWeight(
                    settings.defaultIncrement,
                    unit,
                  );
                  final selected = options.reduce(
                    (a, b) => (a - current).abs() < (b - current).abs() ? a : b,
                  );

                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Incremento por defecto'),
                    subtitle: const Text(
                      'Sugerencia de aumento en los motores de progresión.',
                    ),
                    trailing: DropdownButton<double>(
                      value: selected,
                      items: options
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(
                                '${value % 1 == 0 ? value.toInt() : value} '
                                '${unit.label}',
                              ),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (value) {
                        if (value != null) {
                          notifier.setDefaultIncrement(value, unit);
                        }
                      },
                    ),
                  );
                },
              ),
            ],
          ),
          SizedBox(height: tokens.sectionGap),
          ProfileSectionCard(
            title: 'Registro y memoria',
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Registrar RIR'),
                subtitle: const Text(
                  'Muestra RIR en series de trabajo y lo usa como evidencia de progresión.',
                ),
                value: settings.isRirEnabled,
                onChanged: notifier.setRirEnabled,
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Precargar última ejecución'),
                subtitle: const Text(
                  'Copia peso, reps y RIR desde Exercise Memory; conserva objetivos y descansos de la rutina actual.',
                ),
                value: settings.prefillExerciseMemoryByDefault,
                onChanged: notifier.setPrefillExerciseMemoryByDefault,
              ),
            ],
          ),
          SizedBox(height: tokens.sectionGap),
          ProfileSectionCard(
            title: 'Descanso y feedback',
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Descanso automático'),
                subtitle: const Text(
                  'Inicia el temporizador correspondiente al completar trabajo válido.',
                ),
                value: settings.autoRestEnabled,
                onChanged: notifier.setAutoRestEnabled,
              ),
              ListTile(
                title: const Text('Tiempo de descanso según'),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButton<RestTimingMode>(
                      isExpanded: true,
                      value: settings.restTimingMode,
                      items: const [
                        DropdownMenuItem(
                          value: RestTimingMode.completedSet,
                          child: Text('La serie completada'),
                        ),
                        DropdownMenuItem(
                          value: RestTimingMode.nextSet,
                          child: Text('La siguiente serie'),
                        ),
                      ],
                      onChanged: settings.autoRestEnabled
                          ? (value) {
                              if (value != null)
                                notifier.setRestTimingMode(value);
                            }
                          : null,
                    ),
                    const Text(
                      'Siguiente serie: usa su descanso, incluso al cambiar de ejercicio. Sigue el orden de la sesión. Las superseries mantienen el descanso por ronda; entre lados se usa su tiempo propio.',
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Vibración'),
                subtitle: Text(
                  kIsWeb
                      ? 'La preferencia se conserva para Android/iOS.'
                      : 'Feedback al registrar series/lados y en el aviso de descanso.',
                ),
                value: settings.vibrationEnabled,
                onChanged: kIsWeb ? null : notifier.setVibrationEnabled,
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Sonido STK al terminar descanso'),
                subtitle: Text(
                  kIsWeb
                      ? 'La preferencia se conserva para Android/iOS.'
                      : 'Un tono breve, una sola vez al finalizar. Los demás avisos usan el sonido del sistema.',
                ),
                value: settings.timerSoundEnabled,
                onChanged: kIsWeb ? null : notifier.updateTimerSound,
              ),
            ],
          ),
          SizedBox(height: tokens.sectionGap),
          ProfileSectionCard(
            title: 'Unilateral Pro · predeterminados',
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Descanso entre lados por defecto'),
                subtitle: const Text(
                  'Se aplica al añadir un ejercicio unilateral nuevo. '
                  'Cada ejercicio puede sobrescribirlo.',
                ),
                trailing: DropdownButton<int>(
                  value: settings.unilateralSideRestSeconds,
                  items: UnilateralRestChoices.forSelected(
                        settings.unilateralSideRestSeconds,
                      ).map(
                        (seconds) => DropdownMenuItem(
                          value: seconds,
                          child: Text(
                            seconds == 0 ? 'Cambio directo' : '${seconds}s',
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (seconds) {
                    if (seconds != null) {
                      notifier.setUnilateralSideRestSeconds(seconds);
                    }
                  },
                ),
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Mismo peso para ambos lados'),
                subtitle: const Text(
                  'El segundo lado hereda la carga del primero; reps y RIR siguen siendo independientes.',
                ),
                value: settings.unilateralSameWeightByDefault,
                onChanged: notifier.setUnilateralSameWeightByDefault,
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Lado inicial por defecto'),
                subtitle: const Text(
                  'Guía visual para ejercicios nuevos; cada ejercicio puede '
                  'elegir Izquierda, Derecha o Automático.',
                ),
                trailing: DropdownButton<PreferredWorkoutSide>(
                  value: settings.preferredUnilateralStartSide,
                  items: PreferredWorkoutSide.values
                      .map(
                        (side) => DropdownMenuItem(
                          value: side,
                          child: Text(side.label),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (side) {
                    if (side != null) {
                      notifier.setPreferredUnilateralStartSide(side);
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

