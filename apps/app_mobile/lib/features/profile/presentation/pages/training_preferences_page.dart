import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/layout/keyboard_field_navigation.dart' show NumericDraftFormatter;
import 'package:core/core/utils/weight_converter.dart';
import 'package:core/core/utils/numeric_input.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/features/profile/presentation/widgets/profile_section_card.dart';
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
              ListTile(
                contentPadding:EdgeInsets.zero,
                title:const Text('Incremento de carga'),
                subtitle:const Text('Valor general; cada ejercicio puede usar su propio salto.'),
                trailing:Text('${WeightConverter.displayWeight(settings.defaultIncrement,settings.weightUnit).toStringAsFixed(2).replaceFirst(RegExp(r"0+$"),"").replaceFirst(RegExp(r"\.$"),"")} ${settings.weightUnit.label}'),
                onTap:()=>_editIncrement(context,ref,settings),
              ),
            ],
          ),
          SizedBox(height: tokens.sectionGap),
          ProfileSectionCard(
            title: 'Registro y memoria',
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Registrar RIR'),
                subtitle: const Text(
                  'Muestra RIR en series de trabajo y lo usa como evidencia de progresión.',
                ),
                value: settings.isRirEnabled,
                onChanged: notifier.setRirEnabled,
              ),
              const Divider(height: 1),
              SwitchListTile(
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Descanso automático'),
                subtitle: const Text(
                  'Inicia el temporizador correspondiente al completar trabajo válido.',
                ),
                value: settings.autoRestEnabled,
                onChanged: notifier.setAutoRestEnabled,
              ),
              if(settings.autoRestEnabled) ListTile(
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
                      'Las superseries mantienen el descanso por ronda; entre lados se usa su tiempo propio.',
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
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
              SwitchListTile(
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
        ],
      ),
    );
  }
  Future<void> _editIncrement(BuildContext context,WidgetRef ref,SettingsState settings)async{
    final unit=settings.weightUnit;
    final initial=WeightConverter.displayWeight(settings.defaultIncrement,unit).toStringAsFixed(2);
    final controller=TextEditingController(text:initial);
    String? error;
    try{
      final value=await BottomActionSheet.show<double>(context:context,title:'Incremento de carga',
        contentBuilder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>Column(children:[
          TextField(controller:controller,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            inputFormatters:const [NumericDraftFormatter()],decoration:InputDecoration(labelText:'Incremento (${unit.label})',errorText:error)),
          SizedBox(height:AppUiTokens.of(ctx).itemGap),
          FilledButton(onPressed:(){
            final typed=NumericInput.parseDecimal(controller.text);
            if(typed==null||!typed.isFinite||typed<=0||WeightConverter.toCanonicalKg(typed,unit)>100){
              update(()=>error='Introduce un incremento positivo válido.');return;
            }
            Navigator.pop(ctx,typed);
          },child:const Text('Guardar')),
        ])));
      if(value!=null&&context.mounted&&value!=double.tryParse(initial)){
        ref.read(settingsProvider.notifier).setDefaultIncrement(value,unit);
      }
    }finally{controller.dispose();}
  }

}

