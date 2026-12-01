import 'package:gym_tracker/core/theme/app_palette.dart';
import 'package:intl/intl.dart';
import 'package:core/features/progress/domain/measurement_progress.dart';
import 'body_measurement_silhouette.dart';
import 'package:core/core/utils/fitness_formatter.dart';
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
  final bool live;
  const BodyMeasurementSummary({
    super.key,
    required this.measurements,
    required this.weightUnit,
    this.live=false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final history=BodyMeasurementHistory(measurements,asOf:DateTime.now());
    final weight=MeasurementSummaryData.fromHistory(history,(m)=>m.weightKg);
    final fat=MeasurementSummaryData.fromHistory(history,(m)=>m.bodyFatPercentage,
      valid:BodyMeasurementHistory.bodyFat);
    final ratio=MeasurementSummaryData.fromHistory(history,BodyMeasurementHistory.waistHipRatio);
    final height=MeasurementSummaryData.fromHistory(history,(m)=>m.heightCm);

    void open(MeasurementMetric metric)=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>MeasurementMuscleDetailPage(metric:metric,measurements:measurements,weightUnit:weightUnit,live:live)));
    String date(SummaryObservation? v)=>v==null?'Sin registro':DateFormat('dd/MM/yyyy').format(v.date.toLocal());
    String weightValue(SummaryObservation? v) => v == null
        ? '—'
        : FitnessFormatter.formatMeasuredWeight(v.value,weightUnit,includeUnit:false);
    String change(SummaryObservation? v, {required String unit}) {
      if (v?.difference == null) return 'Sin comparación';
      final delta = v!.difference!;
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
              Expanded(child: Text('Datos corporales',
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
                    onTap:()=>open(MeasurementMetric.weight),
                    icon: Icons.monitor_weight_outlined,
                    title: 'Peso',
                    value: weightValue(weight),
                    suffix: weight == null ? '' : weightUnit.label,
                    supporting: weight == null
                      ? 'Sin registro'
                      : weight.difference == null
                          ? 'Sin comparación'
                          : FitnessFormatter.formatWeightChange(weight.difference!,weightUnit),
                    dateLabel:date(weight),
                    colors: colors,
                  ),
                  _SummaryTile(
                    testKey: 'summary_fat',
                    dateLabel:date(fat),
                    onTap:()=>open(MeasurementMetric.bodyFat),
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
                    dateLabel:date(ratio),
                    icon: Icons.accessibility_new_rounded,
                    title: 'Relación cintura/cadera',
                    value: ratio == null ? '—' : ratio.value.toStringAsFixed(2).replaceAll('.', ','),
                    suffix: '',
                    supporting: ratio == null
                        ? 'Registra ambas juntas' : 'Índice sin unidad · misma fecha',
                    colors: colors,
                  ),
                  _SummaryTile(
                    testKey: 'summary_height',
                    dateLabel:date(height),
                    onTap:()=>open(MeasurementMetric.height),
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
              'Relación cintura/cadera = cintura ÷ cadera, sin unidad. Solo se calcula con ambas medidas del mismo registro.',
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
  final String dateLabel;
  final VoidCallback? onTap;
  final AppColors colors;
  const _SummaryTile({
    required this.testKey,
    required this.icon,
    required this.title,
    required this.value,
    required this.suffix,
    required this.supporting,
    required this.dateLabel,
    this.onTap,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    // Equal-height rows grow naturally with the selected text size.
    final spokenValue = value == '—'
        ? 'Sin registro'
        : '$value${suffix.isEmpty ? '' : ' $suffix'}';
    return Semantics(
      container: true,button:onTap!=null,onTap:onTap,
      label: '$title. $spokenValue. $supporting. $dateLabel',
      child: ExcludeSemantics(
        child: InkWell(onTap:onTap,child:Container(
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
          Text(dateLabel,style:AppTypography.labelSmall),
          Text(supporting,style:AppTypography.labelSmall.copyWith(
            color:colors.textSecondary)),

        ],
      ),
    )),
    ),
    );
  }
}
