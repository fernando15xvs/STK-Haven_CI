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
    final scale =
        (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0);
    // Two separate values may require a full row each at 320px or 160%
    // text; never abbreviate real figures to maintain a rigid two-column UI.
    final minTileWidth = 148.0 * scale;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            (constraints.maxWidth >= minTileWidth * 2 + AppSpacing.sm)
                ? 2 : 1;
        final tileWidth = columns == 2
            ? (constraints.maxWidth - AppSpacing.sm) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            SizedBox(
              key: const ValueKey('consistency_weekly_tile'),
              width: tileWidth,
              child: CompactMetricValue(
                label: 'ENTRENOS / SEM',
                spokenLabel: 'Entrenamientos por semana',
                value: workoutsPerWeek.toStringAsFixed(1).replaceAll('.', ','),
              ),
            ),
            SizedBox(
              key: const ValueKey('consistency_duration_tile'),
              width: tileWidth,
              child: Tooltip(
                message: 'Promedio de duración registrada, incluidas pausas y '
                    'tiempo de una sesión abierta. No equivale a esfuerzo activo.',
                child: CompactMetricValue(
                  label: 'MEDIA REGISTRADA',
                  spokenLabel: 'Duración media registrada',
                  spokenValue: hasRecordedDuration ? '${averageSessionMinutes.round()} minutos' : 'Sin duración registrada',
                  value: hasRecordedDuration ? '${averageSessionMinutes.round()} min' : '—',
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

