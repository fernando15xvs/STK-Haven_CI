import 'package:core/domain/models/activity_review_period.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/theme/components/app_date_picker.dart';
import 'package:gym_tracker/core/theme/components/app_menu_label.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:uuid/uuid.dart';

import 'activity_history_page.dart';

String activityReviewRange(ActivityReviewPeriod period) =>
    '${AppDateText.full(period.fromDay)} – ${AppDateText.full(period.throughDay)}';

class ActivityReviewPeriodsPage extends ConsumerWidget {
  const ActivityReviewPeriodsPage({super.key});

  static Future<void> show(BuildContext context) => Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => const ActivityReviewPeriodsPage()),
  );

  Future<void> _remove(BuildContext context, WidgetRef ref, ActivityReviewPeriod period) async {
    try {
      final epoch = WorkoutOperationGuard.captureStorageEpoch();
      final confirmed = await showDialog<bool>(context: context, builder: (ctx) =>
        AlertDialog(title: const Text('Eliminar período guardado'),
          content: const Text('Tus registros de actividad se conservarán.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
          ]));
      if (confirmed != true || !context.mounted) return;
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      await ref.read(settingsProvider.notifier).removeActivityReviewPeriod(period.id);
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo eliminar el período.')));
    }
  }

  void _edit(BuildContext context, [ActivityReviewPeriod? period]) {
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => _ActivityReviewEditor(period: period),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final periods = ref.watch(settingsProvider.select((s) => s.activityReviewPeriods));
    final ui = AppUiTokens.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Retos')),
      body: ListView(
        padding: SecondaryScreenInsets.scrollPadding(context, ui.pageInsets()),
        children: [
          Text('Períodos de seguimiento', style: AppTypography.headlineSmall),
          SizedBox(height: ui.itemGap),
          const Text('Guarda vistas de fechas ya transcurridas para consultar tus registros. No crean sesiones ni objetivos de entrenamiento.'),
          SizedBox(height: ui.itemGap),
          FilledButton.icon(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add),
            label: const Text('Nuevo período'),
          ),
          SizedBox(height: ui.sectionGap),
          if (periods.isEmpty) const Text('Todavía no hay períodos guardados.'),
          for (final period in periods) ...[
            PremiumCard(
              key: ValueKey('review_period_${period.id}'),
              padding: ui.compactCardInsets,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(period.name),
                subtitle: Text(activityReviewRange(period)),
                onTap: () => ActivityHistoryPage.openPeriod(context, period),
                trailing: AppContextMenu<String>(
                  tooltip: 'Opciones de ${period.name}',
                  onSelected: (value) {
                    if (value == 'edit') _edit(context, period);
                    if (value == 'remove') _remove(context, ref, period);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: AppMenuLabel(icon: Icons.edit_outlined, label: 'Editar')),
                    PopupMenuItem(value: 'remove', child: AppMenuLabel(icon: Icons.delete_outline, label: 'Eliminar', destructive: true)),
                  ],
                ),
              ),
            ),
            SizedBox(height: ui.itemGap),
          ],
        ],
      ),
    );
  }
}

class _ActivityReviewEditor extends ConsumerStatefulWidget {
  const _ActivityReviewEditor({this.period});
  final ActivityReviewPeriod? period;

  @override
  ConsumerState<_ActivityReviewEditor> createState() => _ActivityReviewEditorState();
}

class _ActivityReviewEditorState extends ConsumerState<_ActivityReviewEditor> {
  late final TextEditingController _name;
  late DateTimeRange _range;
  int? _epoch;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final today = ActivityReviewPeriod.day(DateTime.now());
    _name = TextEditingController(text: widget.period?.name ?? '');
    _range = DateTimeRange(start: widget.period?.fromDay ?? today,
      end: widget.period?.throughDay ?? today);
    try {
      _epoch = WorkoutOperationGuard.captureStorageEpoch();
    } on StateError {
      _error = 'Los datos no están disponibles para guardar.';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _selectDates() async {
    final today = ActivityReviewPeriod.day(DateTime.now());
    final earliest = DateTime(1900);
    final range = await AppDateRangePicker.show(context: context,
      firstDate: earliest, lastDate: today, initialDateRange: _range);
    if (range != null && mounted) setState(() => _range = range);
  }

  Future<void> _save() async {
    final epoch = _epoch;
    if (_saving || epoch == null) return;
    final period = ActivityReviewPeriod.create(
      id: widget.period?.id ?? const Uuid().v4(), name: _name.text,
      fromDay: _range.start, throughDay: _range.end, now: DateTime.now());
    if (period == null) {
      setState(() => _error = 'Introduce un nombre y un período de fechas válido.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      // An edit may outlive a restored or removed saved view.
      if (widget.period != null && !ref.read(settingsProvider).activityReviewPeriods
          .any((p) => p.id == widget.period!.id)) {
        throw StateError('El período ya no existe.');
      }
      await ref.read(settingsProvider.notifier).saveActivityReviewPeriod(period);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo guardar el período.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = AppUiTokens.of(context);
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
      appBar: AppBar(title: Text(widget.period == null ? 'Nuevo período' : 'Editar período')),
      body: ListView(
        padding: SecondaryScreenInsets.scrollPadding(context, ui.pageInsets()),
        children: [
          TextField(
            controller: _name, enabled: !_saving, maxLength: 80,
            decoration: const InputDecoration(labelText: 'Nombre del período'),
          ),
          SizedBox(height: ui.itemGap),
          OutlinedButton.icon(
            onPressed: _saving ? null : _selectDates,
            icon: const Icon(Icons.date_range),
            label: Text('${AppDateText.short(_range.start)} – ${AppDateText.short(_range.end)}'),
          ),
          if (_error != null) ...[
            SizedBox(height: ui.itemGap),
            Text(_error!, style: TextStyle(color: AppColors.of(context).error)),
          ],
          SizedBox(height: ui.sectionGap),
          FilledButton(
            onPressed: _saving || _epoch == null ? null : _save,
            child: Text(_saving ? 'Guardando…' : 'Guardar'),
          ),
        ],
      ),
    ));
  }
}
