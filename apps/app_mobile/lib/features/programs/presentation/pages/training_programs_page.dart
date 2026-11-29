import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'dart:async';

import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/programs/application/program_plan_insights.dart';
import 'package:core/features/programs/application/program_week_plan.dart';
import 'package:core/features/programs/application/program_adaptation_policy.dart';
import 'package:core/features/programs/application/program_rotation_coordinator.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/domain/models/program_adaptation.dart';
import 'package:core/features/programs/application/program_schedule_projector.dart';
import 'package:core/features/programs/application/program_routine_order_policy.dart';
import 'package:core/features/programs/application/program_duration_choices.dart';
import 'package:core/features/programs/application/youth_training_guidance.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String _friendlyProgramName(String value) {
  return value == 'Upper / Lower (4 Días)'
      ? 'Upper / Lower continuo'
      : value;
}

String _friendlyProgramNote(String value) {
  final note = value.trim();
  if (note.startsWith('Instalado desde onboarding ·')) {
    return 'Programa recomendado según tu configuración inicial.';
  }
  return note;
}

String _weekdayAndDate(DateTime value) {
  const weekdays = <int, String>{
    DateTime.monday: 'Lunes',
    DateTime.tuesday: 'Martes',
    DateTime.wednesday: 'Miércoles',
    DateTime.thursday: 'Jueves',
    DateTime.friday: 'Viernes',
    DateTime.saturday: 'Sábado',
    DateTime.sunday: 'Domingo',
  };
  return '${weekdays[value.weekday]} · ${value.day}/${value.month}';
}

class TrainingProgramsPage extends ConsumerStatefulWidget {
  const TrainingProgramsPage({super.key, this.templatesOnly = false});

  /// Opens only reusable plan templates from Entrenar > Plantillas.
  final bool templatesOnly;

  @override
  ConsumerState<TrainingProgramsPage> createState() =>
      _TrainingProgramsPageState();
}

class _TrainingProgramsPageState extends ConsumerState<TrainingProgramsPage> {
  bool _reconcileScheduled = false;

  @override
  Widget build(BuildContext context) {
    if (!_reconcileScheduled) {
      _reconcileScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          ref.read(trainingProgramListProvider.notifier).reconcileActive(),
        );
      });
    }
    final allPrograms = ref.watch(trainingProgramListProvider);
    final programs = widget.templatesOnly
        ? allPrograms.where((program) => program.isTemplate).toList(growable: false)
        : allPrograms;
    final routines = ref.watch(routineListProvider);
    final history = ref.watch(workoutHistoryProvider);
    final now = ref.watch(trainingDayClockProvider);
    final profile=ref.watch(userExperienceProfileProvider).value;
    final isMinor=(profile?.ageAt(DateTime.now()) ?? 99)<18;
    final youthGuidance=YouthTrainingGuidance.forProfile(
      profile,DateTime.now());
    final routineById = <String, Routine>{
      for (final routine in routines) routine.id: routine,
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.templatesOnly
            ? 'Plantillas de programas'
            : 'Administrar programas'),
        actions: [
          if (!widget.templatesOnly)
            IconButton(
              key: const ValueKey('create_training_plan'),
              tooltip: 'Nuevo plan',
              onPressed: routines.isEmpty
                  ? null
                  : () => _showEditor(context, ref, routines, null),
              icon: const Icon(Icons.add_rounded),
            ),
        ],
      ),
      body: Column(children:[
        if(youthGuidance!=null)
          Padding(
            padding:AppUiTokens.of(context).pageInsets(bottom:0),
            child:Card(
              key:ValueKey(isMinor?'training_youth_guidance':
                'training_age_unknown_guidance'),
              child:Padding(
                padding:EdgeInsets.all(AppUiTokens.of(context).cardPadding),
                child:Column(
                  crossAxisAlignment:CrossAxisAlignment.start,
                  children:[
                    Row(children:[
                      Icon(Icons.health_and_safety_outlined,
                        color:Theme.of(context).colorScheme.primary),
                      const SizedBox(width:8),
                      Expanded(child:Text(isMinor?'Entrenar con buena técnica':
                        'Entrena a tu ritmo',
                        style:Theme.of(context).textTheme.titleMedium)),
                    ]),
                    const SizedBox(height:6),
                    Text(youthGuidance,
                      key:const ValueKey('training_age_safety_guidance'),
                      style:Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height:4),
                    Text(isMinor
                      ?'Tus rutinas anteriores se conservan; '
                        'no instalamos automáticamente un programa adulto.'
                      :'Tu historial y tus rutinas se conservan; '
                        'no se instalará un programa automáticamente.',
                      style:Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ),
          ),
        Expanded(child:programs.isEmpty
          ? widget.templatesOnly
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Aún no tienes plantillas de programas. '
                      'Puedes guardar uno como plantilla desde Administrar.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : _EmptyPrograms(hasRoutines: routines.isNotEmpty)
          : ListView.builder(
              padding: SecondaryScreenInsets.scrollPadding(context, AppUiTokens.of(context).pageInsets(top:16,bottom:32)),
              itemCount: programs.length,
              itemBuilder: (context, index) {
                final stored = programs[index];
                final program = stored.isActive && !stored.isTemplate
                    ? ProgramAdaptationPolicy.prepare(ProgramRotationCoordinator.reconcile(stored,history),routines,now)
                    : stored;
                final insights = ProgramPlanInsights.calculate(
                  program: program,
                  routines: routines,
                  now: now,
                );
                return Padding(
                  padding: EdgeInsets.only(bottom: AppUiTokens.of(context).itemGap),
                  child: _ProgramCard(
                    now: now,
                    program: program,
                    routineById: routineById,
                    plannedSessions: insights.weekPlan?.slots ?? const [],
                    insights: insights,
                    onActivate: () => ref
                        .read(trainingProgramListProvider.notifier)
                        .activate(program.id),
                    onEdit: () =>
                        _showEditor(context, ref, routines, program),
                    onDuplicate: () => ref
                        .read(trainingProgramListProvider.notifier)
                        .duplicate(program.id),
                    onSaveTemplate: program.isTemplate
                        ? null
                        : () => ref
                            .read(trainingProgramListProvider.notifier)
                            .saveAsTemplate(program.id),
                    onUseTemplate: program.isTemplate
                        ? () => ref
                            .read(trainingProgramListProvider.notifier)
                            .createFromTemplate(program.id)
                        : null,
                    onPause: program.isActive && !program.isTemplate && insights.weekPlan?.isPaused != true
                        ? () => _changeProgramPause(context, ref, program.id, true) : null,
                    onResume: !program.isTemplate && (!program.isActive || insights.weekPlan?.isPaused == true)
                        ? () => program.isActive
                            ? _changeProgramPause(context, ref, program.id, false)
                            : ref.read(trainingProgramListProvider.notifier).resume(program.id)
                        : null,
                    onDelete: () => _confirmDelete(context, ref, program),
                  ),
                );
              },
            ),
        ),
      ]),
    );
  }



  static Future<void> _showEditor(
    BuildContext context,
    WidgetRef ref,
    List<Routine> routines,
    TrainingProgram? existing,
  ) async {
    final name = TextEditingController(
      text: existing == null ? 'Mi plan' : _friendlyProgramName(existing.name),
    );
    final notes = TextEditingController(
      text: existing == null ? '' : _friendlyProgramNote(existing.notes),
    );
    var durationWeeks = existing?.durationWeeks ?? 8;
    var routineIds = List<String>.from(existing?.routineIds ?? const []);
    var scheduleMode =
        existing?.scheduleMode ?? ProgramScheduleMode.continuous;
    var sequencePolicy = existing?.sequencePolicy ?? ProgramSequencePolicy.rolling;
    var weeklySlots = List<String>.from(existing?.weeklySequence ?? const []);
    if (existing != null && !existing.repeatsWeekly) {
      weeklySlots = List<String>.from(existing.weeklySequenceRoutineIds);
    }
    var targetSessionsPerWeek =
        existing == null
            ? 3
            : ProgramScheduleProjector.effectiveTargetSessionsPerWeek(
                existing,
                routines,
              );
    var trainingWeekdays = existing == null
        ? ProgramScheduleProjector.recommendedTrainingWeekdays(
            targetSessionsPerWeek,
          )
        : ProgramScheduleProjector.effectiveTrainingWeekdays(
            existing,
            routines,
          );
    var fixedWeekdayRoutineIds = Map<int, String>.from(
      existing?.fixedWeekdayRoutineIds ?? const <int, String>{},
    );
    var deloadWeeks = Set<int>.from(existing?.deloadWeeks ?? const {});
    final currentWeek = existing?.weekAt(DateTime.now()) ?? 1;

    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final byId = <String, Routine>{
            for (final routine in routines) routine.id: routine,
          };

          void reorderRoutines(int oldIndex, int newIndex) {
            setDialogState(() {
              var adjustedNewIndex = newIndex;
              if (adjustedNewIndex > oldIndex) {
                adjustedNewIndex -= 1;
              }
              final next = List<String>.from(routineIds);
              final moved = next.removeAt(oldIndex);
              next.insert(adjustedNewIndex, moved);
              routineIds = next;
            });
          }

          void useRoutineSchedulesForFixedWeek() {
            final next = <int, String>{};
            for (final routineId in routineIds) {
              final routine = byId[routineId];
              if (routine == null) continue;
              for (final day in routine.scheduledDays) {
                next.putIfAbsent(day, () => routineId);
              }
            }
            setDialogState(() {
              fixedWeekdayRoutineIds = next;
              targetSessionsPerWeek = next.length;
            });
          }

          final repeats = scheduleMode != ProgramScheduleMode.fixed &&
              sequencePolicy == ProgramSequencePolicy.weekly;
          final slotCount = scheduleMode == ProgramScheduleMode.continuous
              ? trainingWeekdays.length : targetSessionsPerWeek.clamp(1, 7).toInt();
          if (repeats) weeklySlots = ProgramRoutineOrderPolicy.normalizeWeeklySlots(
              routineIds, weeklySlots, slotCount);
          final preview = ProgramRoutineOrderPolicy.previewWeeks(
              routineIds, weeklySlots, slotCount, sequencePolicy);
          final scheduleIsValid = switch (scheduleMode) {
            ProgramScheduleMode.continuous => trainingWeekdays.isNotEmpty,
            ProgramScheduleMode.fixed => fixedWeekdayRoutineIds.isNotEmpty,
            ProgramScheduleMode.flexible => targetSessionsPerWeek > 0,
          };

          return AlertDialog(
            title: Text(existing == null ? 'Crear plan' : 'Editar plan'),
            content: SizedBox(
              width: 620,
              child: SingleChildScrollView(
                keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: name,
                      textInputAction:TextInputAction.done,
                      textCapitalization:TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Nombre'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: durationWeeks,
                      decoration: const InputDecoration(
                        labelText: 'Duración del mesociclo',
                      ),
                      items: ProgramDurationChoices.forSelected(durationWeeks)
                          .map(
                            (weeks) => DropdownMenuItem(
                              value: weeks,
                              child: Text('$weeks semanas'),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => durationWeeks = value);
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Cómo quieres programar el plan',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<ProgramScheduleMode>(
                      value: scheduleMode,
                      decoration: const InputDecoration(
                        labelText: 'Modo de programación',
                      ),
                      items: ProgramScheduleMode.values
                          .map(
                            (mode) => DropdownMenuItem(
                              value: mode,
                              child: Text(mode.label),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (mode) {
                        if (mode == null) return;
                        setDialogState(() {
                          scheduleMode = mode;
                          if (mode == ProgramScheduleMode.continuous) {
                            if (trainingWeekdays.isEmpty) {
                              trainingWeekdays =
                                  ProgramScheduleProjector
                                      .recommendedTrainingWeekdays(
                                targetSessionsPerWeek.clamp(1, 7).toInt(),
                              );
                            }
                            targetSessionsPerWeek =
                                trainingWeekdays.length;
                          } else if (mode == ProgramScheduleMode.fixed) {
                            targetSessionsPerWeek =
                                fixedWeekdayRoutineIds.length;
                          } else if (targetSessionsPerWeek <= 0) {
                            targetSessionsPerWeek = 3;
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 14),
                    if (scheduleMode == ProgramScheduleMode.continuous) ...[
                      Text(
                        '¿Qué días entrenas normalmente?',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Marca los días en los que sueles entrenar. La app calcula automáticamente tu frecuencia semanal y continúa la rotación sin reiniciarla.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: const [
                          (DateTime.monday, 'L'),
                          (DateTime.tuesday, 'M'),
                          (DateTime.wednesday, 'X'),
                          (DateTime.thursday, 'J'),
                          (DateTime.friday, 'V'),
                          (DateTime.saturday, 'S'),
                          (DateTime.sunday, 'D'),
                        ].map((entry) {
                          final day = entry.$1;
                          final label = entry.$2;
                          return FilterChip(
                            label: Text(label),
                            selected: trainingWeekdays.contains(day),
                            onSelected: (selected) =>
                                setDialogState(() {
                              final next =
                                  Set<int>.from(trainingWeekdays);
                              if (selected) {
                                next.add(day);
                              } else {
                                next.remove(day);
                              }
                              trainingWeekdays = next;
                              targetSessionsPerWeek =
                                  trainingWeekdays.length;
                            }),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      _EditorFrequencySummary(
                        sessions: trainingWeekdays.length,
                        text: trainingWeekdays.isEmpty
                            ? 'Selecciona al menos un día.'
                            : trainingWeekdays.length == 7
                                ? '7 sesiones/semana · una oportunidad cada día. Puedes dejar días sin marcar si quieres días libres.'
                                : '${trainingWeekdays.length} ${trainingWeekdays.length == 1 ? 'sesión' : 'sesiones'} por semana',
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Ejemplo: si marcas L, M, J, V y S, tu frecuencia será 5 sesiones/semana aunque tengas solo 4 rutinas.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ] else if (scheduleMode ==
                        ProgramScheduleMode.fixed) ...[
                      Text(
                        'Semana fija',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Asigna una rutina concreta a cada día. Esta programación pertenece al plan y tiene prioridad sobre los días opcionales guardados en las rutinas.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      for (final entry in const [
                        (DateTime.monday, 'Lunes'),
                        (DateTime.tuesday, 'Martes'),
                        (DateTime.wednesday, 'Miércoles'),
                        (DateTime.thursday, 'Jueves'),
                        (DateTime.friday, 'Viernes'),
                        (DateTime.saturday, 'Sábado'),
                        (DateTime.sunday, 'Domingo'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: DropdownButtonFormField<String>(
                            value:
                                fixedWeekdayRoutineIds[entry.$1] ?? '__rest__',
                            decoration: InputDecoration(
                              labelText: entry.$2,
                            ),
                            items: [
                              const DropdownMenuItem<String>(
                                value: '__rest__',
                                child: Text('Descanso'),
                              ),
                              ...routineIds.map(
                                (routineId) => DropdownMenuItem<String>(
                                  value: routineId,
                                  child: Text(
                                    byId[routineId]?.name ??
                                        'Rutina eliminada',
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (routineId) =>
                                setDialogState(() {
                              final next = Map<int, String>.from(
                                fixedWeekdayRoutineIds,
                              );
                              if (routineId == null ||
                                  routineId == '__rest__') {
                                next.remove(entry.$1);
                              } else {
                                next[entry.$1] = routineId;
                              }
                              fixedWeekdayRoutineIds = next;
                              targetSessionsPerWeek = next.length;
                            }),
                          ),
                        ),
                      TextButton.icon(
                        onPressed: routineIds.isEmpty
                            ? null
                            : useRoutineSchedulesForFixedWeek,
                        icon: const Icon(Icons.download_outlined),
                        label: const Text(
                          'Usar la programación opcional de mis rutinas',
                        ),
                      ),
                      const SizedBox(height: 8),
                      _EditorFrequencySummary(
                        sessions: fixedWeekdayRoutineIds.length,
                        text: fixedWeekdayRoutineIds.isEmpty
                            ? 'Asigna al menos una rutina a un día.'
                            : '${fixedWeekdayRoutineIds.length} ${fixedWeekdayRoutineIds.length == 1 ? 'sesión' : 'sesiones'} por semana · calculado desde tu semana fija',
                      ),
                    ] else ...[
                      Text(
                        'Horario flexible',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Elige cuántas sesiones quieres completar sin días obligatorios.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<int>(
                        value: targetSessionsPerWeek.clamp(1, 7).toInt(),
                        decoration: const InputDecoration(
                          labelText: '¿Cuántas veces quieres entrenar por semana?',
                          helperText:
                              'Ejemplo: 5 significa completar 5 sesiones durante la semana, sin importar qué días.',
                        ),
                        items: List.generate(
                          7,
                          (index) => DropdownMenuItem(
                            value: index + 1,
                            child: Text(
                              '${index + 1} ${index == 0 ? 'sesión' : 'sesiones'} / semana',
                            ),
                          ),
                        ),
                        onChanged: (value) {
                          if (value == null) return;
                          setDialogState(() {
                            targetSessionsPerWeek = value;
                          });
                        },
                      ),
                    ],
                    if (scheduleMode != ProgramScheduleMode.fixed) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<ProgramSequencePolicy>(
                        key: const ValueKey('program_sequence_policy'),
                        value: sequencePolicy,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Secuencia'),
                        items: const [
                          DropdownMenuItem(value: ProgramSequencePolicy.rolling,
                            child: Text('Rotación por sesiones')),
                          DropdownMenuItem(value: ProgramSequencePolicy.weekly,
                            child: Text('Repetir cada semana')),
                        ],
                        onChanged: (value) {
                          if (value != null) setDialogState(() => sequencePolicy = value);
                        },
                      ),
                      const SizedBox(height: 4),
                      Text(repeats
                        ? 'Cada semana vuelve a la primera posición.'
                        : 'La próxima semana continúa donde terminaste.',
                        style: Theme.of(context).textTheme.bodySmall),
                    ],
                    const SizedBox(height: 12),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Semana $currentWeek de descarga'),
                      subtitle: const Text(
                        'Opcional y manual. No cambia la identidad de las rutinas.',
                      ),
                      value: deloadWeeks.contains(currentWeek),
                      onChanged: (enabled) {
                        setDialogState(() {
                          final next = Set<int>.from(deloadWeeks);
                          if (enabled) {
                            next.add(currentWeek);
                          } else {
                            next.remove(currentWeek);
                          }
                          deloadWeeks = next;
                        });
                      },
                    ),
                    const Divider(),
                    Text(
                      scheduleMode == ProgramScheduleMode.fixed
                          ? 'Rutinas del plan'
                          : 'Rotación',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      scheduleMode == ProgramScheduleMode.fixed
                          ? 'Estas son las rutinas disponibles para asignar a la semana fija. El orden se conserva por si luego cambias a rotación continua o flexible.'
                          : repeats ? 'Estas son las rutinas que podrás asignar a las posiciones semanales.'
                            : 'La secuencia continúa entre semanas según el orden de las rutinas.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    if (routineIds.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('Añade al menos una rutina.'),
                      )
                    else ...[
                      Row(
                        children: [
                          Icon(
                            Icons.drag_indicator_rounded,
                            size: 18,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Arrastra el asa para cambiar el orden de la rotación.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ReorderableListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        buildDefaultDragHandles: false,
                        itemCount: routineIds.length,
                        onReorder: reorderRoutines,
                        proxyDecorator: (child, index, animation) => Material(
                          elevation: 8,
                          borderRadius: BorderRadius.circular(14),
                          child: child,
                        ),
                        itemBuilder: (context, index) {
                          final routineId = routineIds[index];
                          final routine = byId[routineId];
                          return Container(
                            key: ValueKey('program-routine-$routineId'),
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest
                                  .withValues(alpha: 0.28),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: ListTile(
                              contentPadding:
                                  const EdgeInsets.fromLTRB(10, 2, 4, 2),
                              leading: ReorderableDragStartListener(
                                index: index,
                                child: Tooltip(
                                  message: 'Arrastrar para reordenar',
                                  child: Container(
                                    width: 42,
                                    height: 42,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surface,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      Icons.drag_indicator_rounded,
                                    ),
                                  ),
                                ),
                              ),
                              title: Text(
                                routine?.name ?? 'Rutina eliminada',
                              ),
                              subtitle: Text(
                                'Posición ${index + 1} en la rotación',
                              ),
                              trailing: IconButton(
                                tooltip: 'Quitar del plan',
                                onPressed: () => setDialogState(() {
                                  final next = List<String>.from(routineIds)
                                    ..removeAt(index);
                                  routineIds = next;
                                  fixedWeekdayRoutineIds =
                                      Map<int, String>.from(
                                        fixedWeekdayRoutineIds,
                                      )
                                        ..removeWhere(
                                          (_, value) => value == routineId,
                                        );
                                  if (scheduleMode ==
                                      ProgramScheduleMode.fixed) {
                                    targetSessionsPerWeek =
                                        fixedWeekdayRoutineIds.length;
                                  }
                                }),
                                icon: const Icon(Icons.close_rounded),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Añadir rutina'),
                      children: routines
                          .where((routine) => !routineIds.contains(routine.id))
                          .map(
                            (routine) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(routine.name),
                              trailing: const Icon(Icons.add_rounded),
                              onTap: () => setDialogState(() {
                                routineIds = [...routineIds, routine.id];
                              }),
                            ),
                          )
                          .toList(),
                    ),
                    if (repeats && weeklySlots.isNotEmpty) ...[
                      const Divider(),
                      Text('Secuencia semanal', style: Theme.of(context).textTheme.titleMedium),
                      const Text('Puedes utilizar una misma rutina en varias posiciones.'),
                      for (var i = 0; i < weeklySlots.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('weekly_slot_$i:${weeklySlots[i]}'),
                            isExpanded: true,
                            value: weeklySlots[i],
                            decoration: InputDecoration(labelText: 'Sesión ${i + 1}'),
                            items: [
                              for (final id in routineIds)
                                DropdownMenuItem(value: id,
                                  child: Text(byId[id]?.name ?? 'Rutina no disponible')),
                            ],
                            onChanged: (value) {
                              if (value != null) setDialogState(() {
                                weeklySlots = List<String>.from(weeklySlots)..[i] = value;
                              });
                            },
                          ),
                        ),
                    ],
                    if (scheduleMode != ProgramScheduleMode.fixed && routineIds.isNotEmpty && slotCount > 0) ...[
                      const SizedBox(height: 12),
                      Text('Vista previa de la secuencia · dos semanas', style: Theme.of(context).textTheme.titleSmall),
                      for (var week = 0; week < preview.length; week++)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text('Semana ${week + 1}: ${preview[week]
                            .map((id) => byId[id]?.name ?? 'Rutina').join(' → ')}'),
                        ),
                      if (existing != null)
                        const Text('Los cambios se aplican a sesiones futuras; se conserva tu historial.'),
                    ],
                    if (existing != null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => setDialogState(() {
                            durationWeeks = ProgramDurationChoices.addWeek(durationWeeks);
                          }),
                          icon: const Icon(Icons.copy_all_outlined),
                          label: const Text('Añadir una semana al plan'),
                        ),
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: notes,
                      keyboardType:TextInputType.multiline,
                      textInputAction:TextInputAction.newline,
                      textCapitalization:TextCapitalization.sentences,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(labelText: 'Notas'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: routineIds.isEmpty || !scheduleIsValid
                    ? null
                    : () { MobileKeyboard.dismiss(); Navigator.pop(dialogContext, true); },
                child: Text(existing == null ? 'Crear y activar' : 'Guardar'),
              ),
            ],
          );
        },
      ),
    );

    try {
    if (save == true && context.mounted) {
      final normalizedTargetSessions = switch (scheduleMode) {
        ProgramScheduleMode.continuous => trainingWeekdays.length,
        ProgramScheduleMode.fixed => fixedWeekdayRoutineIds.length,
        ProgramScheduleMode.flexible =>
            targetSessionsPerWeek.clamp(1, 7).toInt(),
      };

      if (existing == null) {
        await ref.read(trainingProgramListProvider.notifier).create(
              name: name.text,
              routineIds: routineIds,
              durationWeeks: durationWeeks,
              scheduleMode: scheduleMode,
              sequencePolicy: sequencePolicy,
              weeklySequenceRoutineIds: weeklySlots,
              targetSessionsPerWeek: normalizedTargetSessions,
              trainingWeekdays: trainingWeekdays,
              fixedWeekdayRoutineIds: fixedWeekdayRoutineIds,
              deloadWeeks: deloadWeeks,
              notes: notes.text,
              activate: true,
            );
      } else {
        // A reorder changes positions, never the identity of the pending
        // workout. Historical completions are preserved unchanged.
        final safeNext = ProgramRoutineOrderPolicy.nextIndexAfterEdit(
          existing: existing,
          updatedRoutineIds: routineIds,
        );
        final edited = existing.copyWith(
                name: name.text.trim().isEmpty
                    ? existing.name
                    : name.text.trim(),
                notes: notes.text.trim(),
                durationWeeks: durationWeeks,
                routineIds: routineIds,
                scheduleMode: scheduleMode,
                sequencePolicy: sequencePolicy,
                weeklySequenceRoutineIds: weeklySlots,
                targetSessionsPerWeek: normalizedTargetSessions,
                trainingWeekdays: trainingWeekdays,
                fixedWeekdayRoutineIds: fixedWeekdayRoutineIds,
                deloadWeeks: deloadWeeks,
                nextRotationIndex: safeNext,
              );
        if (existing.adaptation != null && ProgramRoutineOrderPolicy.scheduleChanged(existing,edited)) {
          final proceed = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
            title:const Text('Actualizar planificación'),
            content:const Text('Se conservará tu historial. Los cambios compatibles mantienen las sesiones pendientes; los cambios de estructura pueden reconstruir el orden, intercambios y posposiciones. Las pausas se conservan.'),
            actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
              FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirmar'))]));
          if(proceed!=true||!context.mounted)return;
        }
        await ref.read(trainingProgramListProvider.notifier).save(edited);
      }
    }

    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No se guardó el plan. Revisa la secuencia o finaliza la sesión activa.')));
      }
    } finally {
      name.dispose();
      notes.dispose();
    }
  }

  static Future<void> _changeProgramPause(BuildContext context, WidgetRef ref,
      String id, bool pause) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(pause ? 'Pausar programa' : 'Reanudar programa'),
      content: const Text('Tu historial y progreso se conservan.'),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('Confirmar'))],
    ));
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(trainingProgramListProvider.notifier).adaptActive((p,r,n) {
        if (p.id != id) throw StateError('El programa activo cambió.');
        return pause ? ProgramAdaptationPolicy.pause(p,r,n) : ProgramAdaptationPolicy.resume(p,n);
      });
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo cambiar la pausa.')));
    }
  }

  static Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    TrainingProgram program,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar plan'),
        content: Text(
          'Se eliminará “${program.name}”. Sus rutinas y entrenamientos históricos se conservan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(trainingProgramListProvider.notifier)
          .delete(program.id);
    }
  }
}

class _ProgramCard extends StatelessWidget {
  const _ProgramCard({
    required this.now,
    required this.program,
    required this.routineById,
    required this.plannedSessions,
    required this.insights,
    required this.onActivate,
    required this.onEdit,
    required this.onDuplicate,
    required this.onSaveTemplate,
    required this.onUseTemplate,
    required this.onPause,
    required this.onResume,
    required this.onDelete,
  });

  final DateTime now;
  final TrainingProgram program;
  final Map<String, Routine> routineById;
  final List<ProgramWeekSlot> plannedSessions;
  final ProgramPlanInsights insights;
  final VoidCallback onActivate;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback? onSaveTemplate;
  final VoidCallback? onUseTemplate;
  final VoidCallback? onPause;
  final VoidCallback? onResume;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final week = program.weekAt(now);
    final nextRoutine = routineById[insights.nextScheduledRoutineId];
    final progress = program.durationWeeks <= 0
        ? 0.0
        : (week / program.durationWeeks).clamp(0.0, 1.0).toDouble();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(AppUiTokens.of(context).cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  program.isActive
                      ? Icons.play_circle_fill_rounded
                      : Icons.layers_outlined,
                  color: program.isActive
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _friendlyProgramName(program.name),
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        program.isTemplate
                            ? '${program.routineIds.length} rutinas · '
                                '${program.durationWeeks} semanas · reutilizable'
                            : '${program.scheduleMode.label} · '
                                '${ProgramScheduleProjector.effectiveTargetSessionsPerWeek(
                                  program,
                                  routineById.values,
                                )}x/sem · '
                                'Semana $week/${program.durationWeeks} · '
                                '${program.completions.length} completadas',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (program.isTemplate)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: Chip(label: Text('Plantilla')),
                  ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'activate') return onActivate();
                    if (value == 'edit') return onEdit();
                    if (value == 'duplicate') return onDuplicate();
                    if (value == 'template') return onSaveTemplate?.call();
                    if (value == 'use_template') return onUseTemplate?.call();
                    if (value == 'pause') return onPause?.call();
                    if (value == 'resume') return onResume?.call();
                    if (value == 'delete') return onDelete();
                  },
                  itemBuilder: (context) => [
                    if (!program.isTemplate && !program.isActive)
                      const PopupMenuItem(
                        value: 'activate',
                        child: Text('Activar'),
                      ),
                    if (onPause != null)
                      const PopupMenuItem(
                        value: 'pause',
                        child: Text('Pausar plan'),
                      ),
                    if (onResume != null)
                      const PopupMenuItem(
                        value: 'resume',
                        child: Text('Reanudar plan'),
                      ),
                    const PopupMenuItem(value: 'edit', child: Text('Editar')),
                    if (!program.isTemplate)
                      const PopupMenuItem(
                        value: 'duplicate',
                        child: Text('Duplicar plan'),
                      ),
                    if (onSaveTemplate != null)
                      const PopupMenuItem(
                        value: 'template',
                        child: Text('Guardar como plantilla'),
                      ),
                    if (onUseTemplate != null)
                      const PopupMenuItem(
                        value: 'use_template',
                        child: Text('Crear plan desde plantilla'),
                      ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Eliminar'),
                    ),
                  ],
                ),
              ],
            ),
            if (!program.isTemplate) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 14),
              _PlanOverview(
                program: program,
                nextRoutine: nextRoutine,
                routineById: routineById,
                insights: insights,
              ),
            ] else ...[
              const SizedBox(height: 12),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.library_books_outlined),
                title: Text('Plantilla reutilizable'),
                subtitle: Text(
                  'Al usarla se crea un programa nuevo con rotación e historial independientes.',
                ),
              ),
            ],
            if (_friendlyProgramNote(program.notes).isNotEmpty)
              Text(_friendlyProgramNote(program.notes)),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.reorder_rounded),
              title: Text(
                program.scheduleMode == ProgramScheduleMode.fixed
                    ? 'Rutinas de la semana fija'
                    : 'Rotación del programa',
              ),
              subtitle: Text(
                (program.repeatsWeekly ? program.weeklySequence : program.routineIds)
                    .map((id) => routineById[id]?.name ?? 'Eliminada')
                    .join(' → '),
              ),
            ),
            if (plannedSessions.isNotEmpty && !program.isTemplate)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  program.scheduleMode == ProgramScheduleMode.flexible
                      ? 'Secuencia estimada de esta semana'
                      : 'Plan de esta semana',
                ),
                subtitle: Text(
                  plannedSessions
                      .map(
                        (item) =>
                            routineById[item.routineId]?.name ?? 'Rutina eliminada',
                      )
                      .join(' → '),
                ),
                children: plannedSessions
                    .map(
                      (item) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event_available_outlined),
                        title: Text(
                          routineById[item.routineId]?.name ??
                              'Rutina eliminada',
                        ),
                        subtitle: Text(
                          [if (item.date != null) _weekdayAndDate(item.date!),
                            if (item.isCompleted) 'Completada'
                            else if (item.status == PlanOccurrenceStatus.omitted) 'Omitida'
                            else if (item.isPaused) 'Pausada'
                            else 'Pendiente'].join(' · '),
                        ),
                      ),
                    )
                    .toList(),
              ),
            if (insights.next14SessionCount > 0)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(program.adaptation == null ? 'Próximos 14 días' : 'Resto de esta semana y próxima'),
                subtitle: Text(
                  program.scheduleMode == ProgramScheduleMode.flexible
                      ? '${insights.next14SessionCount} sesiones estimadas por frecuencia · distribución por rutina'
                      : '${insights.next14SessionCount} sesiones previstas · distribución por rutina',
                ),
                children: [
                  for (final routineId in program.routineIds)
                    if ((insights.next14RoutineCounts[routineId] ?? 0) > 0)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.repeat_rounded),
                        title: Text(
                          routineById[routineId]?.name ?? 'Rutina eliminada',
                        ),
                        trailing: Text(
                          '×${insights.next14RoutineCounts[routineId]}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                ],
              ),
          ],
        ),
      ),
    );
  }

}

class _PlanOverview extends StatelessWidget {
  const _PlanOverview({
    required this.program,
    required this.nextRoutine,
    required this.routineById,
    required this.insights,
  });

  final TrainingProgram program;
  final Routine? nextRoutine;
  final Map<String, Routine> routineById;
  final ProgramPlanInsights insights;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final nextDate = insights.nextScheduledDate;
    final nextName = insights.nextScheduledRoutineId == null
        ? nextRoutine?.name
        : routineById[insights.nextScheduledRoutineId!]?.name ??
            nextRoutine?.name;
    final statusColor = insights.pendingDue > 0
        ? colors.error
        : colors.primary;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                insights.pendingDue > 0
                    ? Icons.schedule_rounded
                    : Icons.check_circle_outline_rounded,
                color: statusColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  insights.paceLabel,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              if (program.isDeloadWeekAt(DateTime.now()))
                const Chip(label: Text('Descarga')),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _InsightMetric(
                icon: Icons.repeat_rounded,
                label: program.scheduleMode == ProgramScheduleMode.flexible
                    ? 'Frecuencia objetivo'
                    : 'Frecuencia semanal',
                value:
                    '${ProgramScheduleProjector.effectiveTargetSessionsPerWeek(
                                  program,
                                  routineById.values,
                                )} sesiones/sem',
              ),
              _InsightMetric(
                icon: Icons.calendar_view_week_outlined,
                label: 'Programación',
                value: program.scheduleMode.label,
              ),
              _InsightMetric(
                icon: Icons.event_available_outlined,
                label: 'Esta semana',
                value:
                    '${insights.completedThisWeek}/${insights.plannedThisWeek} sesiones',
              ),
              _InsightMetric(
                icon: Icons.skip_next_rounded,
                label: 'Próxima',
                value: insights.weekPlan?.isPaused == true ? 'Programa en pausa'
                    : insights.weeklyGoalReached ? 'Objetivo cumplido'
                    : nextName == null ? 'Sin sesión disponible'
                    : nextDate == null ? nextName : '${_shortDate(nextDate)} · $nextName',
              ),
              _InsightMetric(
                icon: Icons.flag_outlined,
                label: 'Fin estimado',
                value: _shortDate(insights.estimatedEndDate),
              ),
            ],
          ),
          if (insights.trainingWeekdays.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Días de entrenamiento',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 7),
            Wrap(
              spacing: 6,
              children: [
                for (final entry in const [
                  (DateTime.monday, 'L'),
                  (DateTime.tuesday, 'M'),
                  (DateTime.wednesday, 'X'),
                  (DateTime.thursday, 'J'),
                  (DateTime.friday, 'V'),
                  (DateTime.saturday, 'S'),
                  (DateTime.sunday, 'D'),
                ])
                  _DayBadge(
                    label: entry.$2,
                    active: insights.trainingWeekdays.contains(entry.$1),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _shortDate(DateTime date) {
    const months = [
      'ene',
      'feb',
      'mar',
      'abr',
      'may',
      'jun',
      'jul',
      'ago',
      'sep',
      'oct',
      'nov',
      'dic',
    ];
    return '${date.day} ${months[date.month - 1]}';
  }
}

class _InsightMetric extends StatelessWidget {
  const _InsightMetric({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 138, maxWidth: 220),
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DayBadge extends StatelessWidget {
  const _DayBadge({
    required this.label,
    required this.active,
  });

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: 15,
      backgroundColor:
          active ? colors.primary : colors.surfaceContainerHighest,
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: active ? colors.onPrimary : colors.onSurfaceVariant,
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}

class _EditorFrequencySummary extends StatelessWidget {
  const _EditorFrequencySummary({
    required this.sessions,
    required this.text,
  });

  final int sessions;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.24),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.repeat_rounded,
            size: 20,
            color: colors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              sessions <= 0 ? text : 'Frecuencia: $text',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyPrograms extends StatelessWidget {
  const _EmptyPrograms({required this.hasRoutines});

  final bool hasRoutines;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.layers_outlined, size: 56),
            const SizedBox(height: 14),
            Text(
              'Todavía no tienes un plan de entrenamiento',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              hasRoutines
                  ? 'Crea una rotación usando tus rutinas existentes y elige los días en que entrenas.'
                  : 'Primero crea una rutina y luego podrás organizarla dentro de un plan.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
