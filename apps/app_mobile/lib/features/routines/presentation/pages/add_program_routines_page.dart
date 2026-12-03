import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/routine_template.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/routines/application/routine_template_service.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/action_navigation_group.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:gym_tracker/core/theme/components/app_search_field.dart';
import 'package:gym_tracker/features/routines/presentation/pages/create_routine_page.dart';
import 'package:uuid/uuid.dart';

/// Contextual entry point: no full program editor and no unconfirmed writes.
class AddProgramRoutinesPage extends ConsumerStatefulWidget {
  const AddProgramRoutinesPage({super.key, required this.program, required this.templates});
  final TrainingProgram program;
  final bool templates;
  static bool _opening = false;

  static Future<void> show(BuildContext context, WidgetRef ref, TrainingProgram program) async {
    if (_opening) return;
    if (ref.read(activeWorkoutProvider).isActive) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Finaliza o descarta la sesión antes de cambiar el programa.')));
      return;
    }
    _opening = true;
    try {
      final choice = await BottomActionSheet.open<String>(context: context, showClose: true,
        builder: (ctx) => Padding(
          padding: AppUiTokens.of(ctx).compactCardInsets,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Añadir rutina', style: AppTypography.headlineLarge),
              Text('Programa: ${program.name}'),
              const SizedBox(height: AppSpacing.sm),
              ActionNavigationGroup(children: [
                ActionNavigationTile(icon: Icons.add_circle_outline, title: 'Crear nueva rutina',
                  subtitle: 'Configurar desde cero', onTap: () => Navigator.pop(ctx, 'new')),
                ActionNavigationTile(icon: Icons.folder_open, title: 'Añadir rutina existente',
                  subtitle: 'Seleccionar rutinas guardadas', onTap: () => Navigator.pop(ctx, 'existing')),
                ActionNavigationTile(icon: Icons.layers_outlined, title: 'Usar una plantilla',
                  subtitle: 'Añadir una copia editable', onTap: () => Navigator.pop(ctx, 'template')),
              ]),
            ])));
      if (choice == null || !context.mounted) return;
      if (choice == 'new') {
        final routine = await Navigator.of(context).push<Routine>(MaterialPageRoute(
          builder: (_) => const CreateRoutinePage(draftOnly: true)));
        if (routine == null || !context.mounted) return;
        await _confirmAndSave(context, ref, program, const [], [routine]);
      } else {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) =>
          AddProgramRoutinesPage(program: program, templates: choice == 'template')));
      }
    } finally {
      _opening = false;
    }
  }

  static Future<bool> _confirmAndSave(BuildContext context, WidgetRef ref,
      TrainingProgram program, List<String> ids, List<Routine> drafts) async {
    final latest = ref.read(activeTrainingProgramProvider);
    if (latest == null || latest.id != program.id) return false;
    final all = {for (final routine in ref.read(routineListProvider)) routine.id: routine,
      for (final routine in drafts) routine.id: routine};
    final selected = [...ids, ...drafts.map((r) => r.id)];
    final choice = await showDialog<_Placement>(context: context, builder: (ctx) =>
      _PlacementDialog(program: latest, selected: selected, routines: all));
    if (choice == null || !context.mounted) return false;
    try {
      await ref.read(trainingProgramListProvider.notifier).appendRoutinesToActiveProgram(
        programId: program.id, existingIds: ids, drafts: drafts,
        expectedProgram: latest, insertionIndex: choice.index, assignments: choice.assignments);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rutinas añadidas al programa.')));
      return true;
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No se pudieron añadir las rutinas. Comprueba el programa activo y la sesión en curso.')));
      return false;
    }
  }

  @override
  ConsumerState<AddProgramRoutinesPage> createState() => _AddProgramRoutinesPageState();
}

class _AddProgramRoutinesPageState extends ConsumerState<AddProgramRoutinesPage> {
  final _search = TextEditingController();
  final _selected = <String>{};
  bool _copy = false;
  bool _saving = false;
  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _save(List<Routine> routines, List<RoutineTemplate> templates) async {
    if (_saving || _selected.isEmpty) return;
    setState(() => _saving = true);
    try {
      final drafts = <Routine>[];
      final ids = <String>[];
      if (widget.templates) {
        for (final template in templates.where((t) => _selected.contains(t.id))) {
          drafts.add(await ref.read(routineTemplateServiceProvider).draftFromTemplate(template));
        }
      } else {
        for (final routine in routines.where((r) => _selected.contains(r.id))) {
          if (_copy) {
            drafts.add(routine.copyWith(id: const Uuid().v4(), name: '${routine.name} (copia)', createdAt: DateTime.now()));
          } else {
            ids.add(routine.id);
          }
        }
      }
      if (!mounted || ids.isEmpty && drafts.isEmpty) return;
      final saved = await AddProgramRoutinesPage._confirmAndSave(context, ref, widget.program, ids, drafts);
      if (saved && mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo preparar la selección.')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = AppUiTokens.of(context);
    final programs = ref.watch(trainingProgramListProvider);
    final current = ref.watch(activeTrainingProgramProvider);
    final valid = current?.id == widget.program.id;
    final routines = ref.watch(routineListProvider).where((r) =>
      !(current?.routineIds ?? widget.program.routineIds).contains(r.id)).toList();
    final templates = widget.templates ? buildRoutineTemplates() : const <RoutineTemplate>[];
    final query = _search.text.trim().toLowerCase();
    final filteredRoutines = routines.where((r) => r.name.toLowerCase().contains(query)).toList();
    final filteredTemplates = templates.where((t) => '${t.name} ${t.sourceProgramName}'.toLowerCase().contains(query)).toList();
    return Scaffold(appBar: AppBar(title: Text(widget.templates ? 'Plantillas de rutinas' : 'Añadir rutinas')),
      body: SafeArea(top: false, child: Column(children: [
        Padding(padding: ui.pageInsets(top: ui.itemGap, bottom: ui.itemGap), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Programa: ${widget.program.name}'),
            AppSearchField(controller: _search, hint: 'Buscar rutina', onChanged: (_) => setState(() {})),
            if (!widget.templates) SwitchListTile(contentPadding: EdgeInsets.zero,
              title: const Text('Añadir como copia'),
              subtitle: const Text('Si está desactivado, las ediciones se comparten entre programas.'),
              value: _copy, onChanged: _saving ? null : (v) => setState(() => _copy = v)),
          ])),
        Expanded(child: ListView(padding: ui.pageInsets(top: 0, bottom: ui.itemGap), children: [
          if (widget.templates && filteredTemplates.isEmpty || !widget.templates && filteredRoutines.isEmpty)
            const Text('No hay rutinas disponibles.'),
          if (widget.templates)
            for (final template in filteredTemplates)
              CheckboxListTile(value: _selected.contains(template.id),
                title: Text(template.name),
                subtitle: Text('${template.sourceProgramName} · ${template.exercises.length} ejercicios'),
                onChanged: _saving ? null : (v) => setState(() { if (v == true) { _selected.add(template.id); } else { _selected.remove(template.id); } })),
          if (!widget.templates)
            for (final routine in filteredRoutines)
              CheckboxListTile(value: _selected.contains(routine.id), title: Text(routine.name),
                subtitle: Text(['${routine.exercises.length} ejercicios',
                  ...programs.where((p) => p.routineIds.contains(routine.id)).map((p) => p.name)].join(' · ')),
                onChanged: _saving ? null : (v) => setState(() { if (v == true) { _selected.add(routine.id); } else { _selected.remove(routine.id); } })),
        ])),
        Padding(padding: ui.pageInsets(top: ui.itemGap, bottom: ui.itemGap), child:
          SizedBox(width: double.infinity, child: FilledButton(
            onPressed: !valid || _saving || _selected.isEmpty ? null : () => _save(routines, templates),
            child: Text(_saving ? 'Guardando…' : 'Añadir (${_selected.length})')))),
      ])));
  }
}

class _Placement {
  const _Placement(this.index, this.assignments);
  final int index;
  final Map<int, String> assignments;
}

class _PlacementDialog extends StatefulWidget {
  const _PlacementDialog({required this.program, required this.selected, required this.routines});
  final TrainingProgram program;
  final List<String> selected;
  final Map<String, Routine> routines;
  @override
  State<_PlacementDialog> createState() => _PlacementDialogState();
}

class _PlacementDialogState extends State<_PlacementDialog> {
  late int _index = widget.program.routineIds.length;
  final _assignments = <int, String>{};
  String name(String id) => widget.routines[id]?.name ?? 'Rutina no disponible';
  static const _days = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];

  @override
  Widget build(BuildContext context) {
    final p = widget.program;
    final fixed = p.scheduleMode == ProgramScheduleMode.fixed;
    final scheduled = fixed || p.repeatsWeekly;
    final slots = fixed
      ? Map<int, String>.fromEntries(p.fixedWeekdayRoutineIds.entries
          .where((e) => e.key >= 1 && e.key <= 7).toList()..sort((a,b) => a.key.compareTo(b.key)))
      : {for (final (i, id) in p.weeklySequence.indexed) i: id};
    return AlertDialog(
      title: Text('Añadir a ${p.name}'),
      scrollable: true,
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.selected.map(name).join(' · ')),
        const SizedBox(height: AppSpacing.sm),
        const Text('Se conservarán el historial, la frecuencia y las sesiones ya planificadas.'),
        const SizedBox(height: AppSpacing.sm),
        if (!scheduled) ...[
          const Text('Posición en la rotación'),
          const SizedBox(height: AppSpacing.xs),
          DropdownButtonFormField<int>(
            initialValue: _index, isExpanded: true,
            items: [for (var i = 0; i <= p.routineIds.length; i++)
              DropdownMenuItem(value: i, child: Text(i == p.routineIds.length
                ? 'Al final' : 'Antes de ${name(p.routineIds[i])}', overflow: TextOverflow.ellipsis))],
            onChanged: (v) { if (v != null) setState(() => _index = v); },
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text('El orden se aplicará a las próximas asignaciones; las sesiones reservadas no cambian.'),
        ] else ...[
          const Text('Asignación desde la próxima semana'),
          const SizedBox(height: AppSpacing.xs),
          const Text('Puedes conservar las asignaciones actuales o sustituir una posición explícitamente. No se añaden días ni se modifica esta semana.'),
          if (slots.isEmpty) const Text('No hay posiciones configuradas. Las rutinas se incorporarán sin asignación.'),
          for (final entry in slots.entries) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(fixed ? _days[entry.key - 1] : 'Sesión ${entry.key + 1}'),
            Text('Actual: ${name(entry.value)}', style: Theme.of(context).textTheme.bodySmall),
            DropdownButtonFormField<String>(
              initialValue: _assignments[entry.key] ?? '',
              isExpanded: true,
              items: [
                const DropdownMenuItem(value: '', child: Text('Conservar actual')),
                for (final id in widget.selected)
                  DropdownMenuItem(value: id, child: Text(name(id), overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() {
                if (v == null || v.isEmpty) { _assignments.remove(entry.key); }
                else { _assignments[entry.key] = v; }
              }),
            ),
          ],
        ],
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(context, _Placement(_index, Map.of(_assignments))),
          child: const Text('Confirmar incorporación')),
      ],
    );
  }
}
