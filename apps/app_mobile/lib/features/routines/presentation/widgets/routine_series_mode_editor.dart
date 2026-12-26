import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:core/domain/models/routine.dart';
import 'package:flutter/material.dart';

/// Presentation only: Core defines the slots, defaults and valid overrides.
class RoutineSeriesModeEditor extends StatelessWidget {
  const RoutineSeriesModeEditor({
    super.key,
    required this.exercise,
    required this.onChanged,
  });

  final RoutineExercise exercise;
  final ValueChanged<Map<String, SeriesRecordingMode>> onChanged;

  static String modeLabel(SeriesRecordingMode mode) =>
      mode == SeriesRecordingMode.bilateral ? 'Bilateral' : 'Unilateral';

  static String _typeLabel(String type) => switch (type) {
        'warmup' => 'Calentamiento',
        'approach' => 'Aproximación',
        'mobility' => 'Movilidad',
        'stretching' => 'Estiramiento',
        _ => 'Efectiva',
      };

  @override
  Widget build(BuildContext context) {
    final defaults = exercise.copyWith(seriesModes: const {});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Modalidad por serie'),
        const SizedBox(height: 8),
        const Text('Usa el valor predeterminado o elige una modalidad para cada serie. Solo afecta a esta rutina.'),
        const SizedBox(height: 12),
        for (final group in exercise.plannedSeriesCounts.entries)
          for (var ordinal = 0; ordinal < group.value; ordinal++) ...[
            AppSelectFormField<String>(
              key: ValueKey('series_mode_${group.key}_${ordinal}_${exercise.seriesModes['${group.key}:$ordinal']?.name ?? 'default'}_${defaults.modeForSeries(group.key, ordinal).name}'),
              isExpanded: true,
              initialValue: exercise.seriesModes['${group.key}:$ordinal']?.name ?? 'default',
              decoration: InputDecoration(labelText: '${_typeLabel(group.key)} ${ordinal + 1}'),
              items: [
                DropdownMenuItem(value: 'default', child: Text(
                  'Predet. · ${modeLabel(defaults.modeForSeries(group.key, ordinal))}',
                  overflow: TextOverflow.ellipsis,
                )),
                for (final mode in SeriesRecordingMode.values)
                  DropdownMenuItem(value: mode.name, child: Text(modeLabel(mode))),
              ],
              onChanged: (value) {
                if (value == null) return;
                final key = '${group.key}:$ordinal';
                final next = Map<String, SeriesRecordingMode>.of(exercise.seriesModes);
                final mode = SeriesRecordingMode.parse(value);
                if (mode == null) {
                  next.remove(key);
                } else {
                  next[key] = mode;
                }
                onChanged(next);
              },
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}
