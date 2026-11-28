import 'package:gym_tracker/core/theme/app_palette.dart';
import 'package:core/core/utils/weight_converter.dart';
import 'package:core/domain/models/body_measurement.dart';
import 'package:core/features/progress/domain/body_measurement_history.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';

/// Independent latest observation for partial records. Historical measurements
/// are never interpreted as zero and future measurements are not invented.
class SummaryObservation {
  final double value;
  final DateTime date;
  final double? previous;
  const SummaryObservation(this.value, this.date, this.previous);

  double? get difference => previous == null ? null : value - previous!;
}

class MeasurementSummaryData {
  const MeasurementSummaryData._();

  static SummaryObservation? latest(
    Iterable<BodyMeasurement> measurements,
    BodyValueSelector valueOf, {
    BodyValueValidator? valid,
  }) => fromHistory(BodyMeasurementHistory(measurements), valueOf, valid: valid);

  static SummaryObservation? fromHistory(BodyMeasurementHistory history,
      BodyValueSelector valueOf,{BodyValueValidator? valid}) {
    final value=history.latest(valueOf,valid:valid);
    return value==null?null:SummaryObservation(value.latest.value,
      value.latest.date,value.previous?.value);
  }

  static SummaryObservation? weight(Iterable<BodyMeasurement> values) =>
      latest(values, (m) => m.weightKg);
  static SummaryObservation? fat(Iterable<BodyMeasurement> values) =>
      latest(values, (m) => m.bodyFatPercentage,valid:BodyMeasurementHistory.bodyFat);
  static SummaryObservation? height(Iterable<BodyMeasurement> values) =>
      latest(values, (m) => m.heightCm);
  static SummaryObservation? waistHipRatio(Iterable<BodyMeasurement> values) =>
      latest(values, BodyMeasurementHistory.waistHipRatio);
}

/// Reference-style dashboard beneath the front/back muscle figure.
/// Secondary compact summary: the map remains the main visual on phones.
 /// Four metrics retain their real values and accessibility descriptions.
class BodyMeasurementSummary extends StatelessWidget {
  final List<BodyMeasurement> measurements;
  final WeightUnit weightUnit;
  const BodyMeasurementSummary({
    super.key,
    required this.measurements,
    required this.weightUnit,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final history=BodyMeasurementHistory(measurements);
    final weight=MeasurementSummaryData.fromHistory(history,(m)=>m.weightKg);
    final fat=MeasurementSummaryData.fromHistory(history,(m)=>m.bodyFatPercentage,
      valid:BodyMeasurementHistory.bodyFat);
    final ratio=MeasurementSummaryData.fromHistory(history,BodyMeasurementHistory.waistHipRatio);
    final height=MeasurementSummaryData.fromHistory(history,(m)=>m.heightCm);

    String weightValue(SummaryObservation? v) => v == null
        ? '—'
        : WeightConverter.displayWeight(v.value, weightUnit)
            .toStringAsFixed(1).replaceAll('.', ',');
    String change(SummaryObservation? v, {double Function(double)? convert, required String unit}) {
      if (v?.difference == null) return 'Sin comparación';
      final delta = convert == null ? v!.difference! : convert(v!.difference!);
      if (delta.abs()<0.05) return 'Sin cambio';
      return '${delta > 0 ? '+' : ''}${delta.toStringAsFixed(1).replaceAll('.', ',')} $unit';
    }

    return PremiumCard(
      key: const Key('measurement_summary'),
      padding: AppUiTokens.of(context).compactCardInsets,
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text('Resumen de medidas',
                style: AppTypography.headlineSmall.copyWith(
                  color: colors.textPrimary, fontWeight: FontWeight.w700))),
              Icon(Icons.insights_outlined, size: 20, color: colors.primary),
            ]),
            const SizedBox(height: AppSpacing.sm),
            LayoutBuilder(builder: (context, constraints) {
              final gap = AppSpacing.sm;
              final scale=MediaQuery.textScalerOf(context).scale(14)/14;
              final columns=constraints.maxWidth >= 236*scale ? 2 : 1;
              final tiles = <Widget>[
                  _SummaryTile(
                    testKey: 'summary_weight',
                    icon: Icons.monitor_weight_outlined,
                    title: 'Peso',
                    value: weightValue(weight),
                    suffix: weight == null ? '' : weightUnit.label,
                    supporting: weight == null
                      ? 'Sin registro'
                      : weight.difference == null
                          ? 'Sin comparación'
                          : change(weight,unit:weightUnit.label,
                                convert: (v) => WeightConverter.displayWeight(v, weightUnit)),
                    colors: colors,
                  ),
                  _SummaryTile(
                    testKey: 'summary_fat',
                    icon: Icons.percent_rounded,
                    title: 'Grasa corporal',
                    value: fat == null ? '—' : fat.value.toStringAsFixed(1).replaceAll('.', ','),
                    suffix: fat == null ? '' : '%',
                    supporting: fat == null ? 'Sin registro'
                      : fat.difference == null
                          ? 'Sin comparación'
                          : change(fat,unit:'puntos'),
                    colors: colors,
                  ),
                  _SummaryTile(
                    testKey: 'summary_waist_hip',
                    icon: Icons.accessibility_new_rounded,
                    title: 'Cintura / cadera',
                    value: ratio == null ? '—' : ratio.value.toStringAsFixed(2).replaceAll('.', ','),
                    suffix: '',
                    supporting: ratio == null
                        ? 'Registra ambas juntas' : 'Misma fecha',
                    colors: colors,
                  ),
                  _SummaryTile(
                    testKey: 'summary_height',
                    icon: Icons.height_rounded,
                    title: 'Altura',
                    value: height == null ? '—' : height.value.toStringAsFixed(1).replaceAll('.', ','),
                    suffix: height == null ? '' : 'cm',
                    supporting: height == null
                      ? 'Agrégala en Nueva medida' : 'Última altura registrada',
                    colors: colors,
                  ),
                ];
              return Column(children:[
                for(var i=0;i<tiles.length;i+=columns)...[
                  if(i>0)SizedBox(height:gap),
                  IntrinsicHeight(child:Row(
                    crossAxisAlignment:CrossAxisAlignment.stretch,
                    children:[
                      for(var j=i;j<i+columns && j<tiles.length;j++)...[
                        if(j>i)SizedBox(width:gap),
                        Expanded(child:tiles[j]),
                      ],
                    ],
                  )),
                ],
              ]);
            }),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Datos reales de tus registros. La relación cintura/cadera '
              'solo aparece cuando ambas medidas se guardaron juntas.',
              style: AppTypography.bodySmall.copyWith(
                color: colors.textSecondary),
            ),
          ],
        ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final String testKey;
  final IconData icon;
  final String title;
  final String value;
  final String suffix;
  final String supporting;
  final AppColors colors;
  const _SummaryTile({
    required this.testKey,
    required this.icon,
    required this.title,
    required this.value,
    required this.suffix,
    required this.supporting,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    // Equal-height rows grow naturally with the selected text size.
    final spokenValue = value == '—'
        ? 'Sin registro'
        : '$value${suffix.isEmpty ? '' : ' $suffix'}';
    return Semantics(
      container: true,
      label: '$title. $spokenValue. $supporting',
      child: ExcludeSemantics(
        child: Container(
          key: Key(testKey),
          padding: EdgeInsets.all(AppUiTokens.of(context).compactPadding.clamp(8.0,12.0).toDouble()),
          decoration: BoxDecoration(
            color: colors.surfaceHigh,
            borderRadius: BorderRadius.circular(AppUiTokens.of(context).buttonRadius),
            border: Border.all(color: colors.surfaceBorder),
          ),
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, color: colors.primary, size: 18),
            const SizedBox(width: AppSpacing.xxs),
            Expanded(child: Text(title,
              style: AppTypography.labelMedium.copyWith(
                color: colors.textSecondary),
            )),
          ]),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '$value${suffix.isEmpty ? '' : ' $suffix'}',
            softWrap: true,
            style: AppTypography.monoLarge.copyWith(
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(supporting,style:AppTypography.labelSmall.copyWith(
            color:colors.textSecondary)),

        ],
      ),
    ),
    ),
    );
  }
}
