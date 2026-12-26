import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/metric_tile.dart';

/// Resumen: frequency and duration only. Active days live in the calendar.
class ProgressConsistencyMetrics extends StatelessWidget {
  const ProgressConsistencyMetrics({
    super.key,
    required this.workoutsPerWeek,
    required this.averageSessionMinutes,
    this.hasRecordedDuration = true,
  });

  final double workoutsPerWeek;
  final double averageSessionMinutes;
  final bool hasRecordedDuration;

  @override
  Widget build(BuildContext context) {
    return AppMetricGroup(
      minTileWidth: 148, gap: AppSpacing.sm.toDouble(),
      children: [
        SizedBox(
          key: const ValueKey('consistency_weekly_tile'),
          child: CompactMetricValue(
            label: 'Sesiones por semana',
            spokenLabel: 'Entrenamientos por semana',
            value: workoutsPerWeek.toStringAsFixed(1).replaceAll('.', ','),
          ),
        ),
        SizedBox(
          key: const ValueKey('consistency_duration_tile'),
          child: Tooltip(
            message: 'Promedio de duración registrada, incluidas pausas y '
                'tiempo de una sesión abierta. No equivale a esfuerzo activo.',
            child: CompactMetricValue(
              label: 'Duración media registrada',
              spokenLabel: 'Duración media registrada',
              spokenValue: hasRecordedDuration ? '${averageSessionMinutes.round()} minutos' : 'Sin duración registrada',
              value: hasRecordedDuration ? '${averageSessionMinutes.round()} min' : '—',
            ),
          ),
        ),
      ],
    );
  }
}

