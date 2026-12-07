import 'package:gym_tracker/core/theme/components/app_section_header.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'dart:math' as math;

import 'package:core/domain/models/body_measurement.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/core/utils/weight_converter.dart';
import '../pages/body_measurement_page.dart';
import 'package:gym_tracker/core/theme/components/metric_tile.dart';
import 'package:core/features/progress/domain/measurement_progress.dart';
import 'package:core/features/progress/domain/body_measurement_history.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/features/progress/application/body_measurement_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:gym_tracker/core/theme/app_palette.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:intl/intl.dart';
import 'progress_timeline.dart';
import 'progress_chart_style.dart';

/// Only actual recorded circumferences are allowed here.
/// A given record may contain only one field: each metric uses its own
/// most recent valid observation (never fabricated interpolations).
class SilhouetteMeasurement {
  final MeasurementMetric metric;
  final double value;
  final DateTime date;
  final double? previous;
  final DateTime? previousDate;
  const SilhouetteMeasurement(this.metric, this.value, this.date,
      this.previous, this.previousDate);
  double? get delta => previous == null ? null : value - previous!;
}

class SilhouetteMeasurementData {
  const SilhouetteMeasurementData._();

  static const metrics = <MeasurementMetric>[
    MeasurementMetric.neck,
    MeasurementMetric.shoulders,
    MeasurementMetric.chest,
    MeasurementMetric.leftArm,
    MeasurementMetric.rightArm,
    MeasurementMetric.leftForearm,
    MeasurementMetric.rightForearm,
    MeasurementMetric.leftLeg,
    MeasurementMetric.rightLeg,
    MeasurementMetric.waist,
    MeasurementMetric.hips,
    MeasurementMetric.leftCalf,
    MeasurementMetric.rightCalf,
  ];

  static SilhouetteMeasurement? latest(
      Iterable<BodyMeasurement> records, MeasurementMetric metric) =>
    fromHistory(BodyMeasurementHistory(records,asOf:DateTime.now()),metric);

  static SilhouetteMeasurement? fromHistory(
      BodyMeasurementHistory history,MeasurementMetric metric) {
    final value=history.latest(metric.value,
      valid:metric==MeasurementMetric.bodyFat?BodyMeasurementHistory.bodyFat:null);
    if(value==null)return null;
    return SilhouetteMeasurement(metric,value.latest.value,value.latest.date,
      value.previous?.value,value.previous?.date);
  }

  static String formatted(SilhouetteMeasurement? value) =>
      value == null ? 'Sin registro' : '${value.value.toStringAsFixed(1).replaceAll('.', ',')} cm';
}

/// Geometry is normalized to the whole image area (transparent PNG).
/// The user's LEFT is on the right when viewed from the FRONT.
class _Callout {
  final MeasurementMetric metric;
  final String shortName;
  final bool labelLeft;
  final double row;
  final Offset anchor;
  const _Callout(this.metric, this.shortName, this.labelLeft,
      this.row, this.anchor);
}

// Independent front/rear tape contours; avoid duplicated measurements.
// Anchors are NORMALIZED TO THE DISPLAYED ANATOMY IMAGE, not the full card.
// Calibrated against the source front/back plates and the user's iPhone
// captures. Each dot names a measurement contour, not an isolated muscle.
// Front is mirrored anatomically: the person's right is image left.
// MeasurementMetric is the authoritative contorno identifier; never invent
// measurements named "Espalda" or "Glúteos" from illustration labels.
const _front = <_Callout>[
  _Callout(MeasurementMetric.neck, 'Cuello', true, .085, Offset(.50, .166)),
  _Callout(MeasurementMetric.shoulders, 'Hombros', false, .160, Offset(.82, .190)),
  _Callout(MeasurementMetric.chest, 'Tórax', true, .265, Offset(.50, .245)),
  _Callout(MeasurementMetric.rightArm, 'Brazo der.', true, .410, Offset(.215, .300)),
  _Callout(MeasurementMetric.leftArm, 'Brazo izq.', false, .405, Offset(.785, .300)),
  _Callout(MeasurementMetric.rightLeg, 'Muslo der.', true, .720, Offset(.415, .535)),
  _Callout(MeasurementMetric.leftLeg, 'Muslo izq.', false, .720, Offset(.585, .535)),
];

const _rear = <_Callout>[
  // Viewed from behind, the person's right side is on the image right.
  _Callout(MeasurementMetric.leftForearm, 'Ant. izq.', true, .260, Offset(.19, .385)),
  _Callout(MeasurementMetric.rightForearm, 'Ant. der.', false, .270, Offset(.81, .385)),
  _Callout(MeasurementMetric.waist, 'Cintura', true, .490, Offset(.50, .360)),
  _Callout(MeasurementMetric.hips, 'Cadera', false, .535, Offset(.54, .460)),
  _Callout(MeasurementMetric.leftCalf, 'Pant. izq.', true, .790, Offset(.40, .730)),
  _Callout(MeasurementMetric.rightCalf, 'Pant. der.', false, .790, Offset(.60, .730)),
];

/// Stable side-by-side packing of visible measurement labels.
/// Labels on the same side never overlap, regardless of text scaling.
/// Original anatomical anchors are untouched; only the label slots move.
@visibleForTesting
List<double> resolveMeasurementCalloutTops({
  required List<double> desiredRows,
  required List<bool> onLeft,
  required double canvasHeight,
  required double badgeHeight,
  double gap = 8,
  double inset = 4,
}) {
  assert(desiredRows.length == onLeft.length);
  final result = List<double>.filled(desiredRows.length, 0);
  final maxTop = math.max(inset, canvasHeight - inset - badgeHeight);
  for (final side in [true, false]) {
    final indices = <int>[
      for (var i = 0; i < desiredRows.length; i++)
        if (onLeft[i] == side) i,
    ]..sort((a, b) => desiredRows[a].compareTo(desiredRows[b]));
    if (indices.isEmpty) continue;
    // Forward pass: keep the natural locations when they already fit.
    for (var j = 0; j < indices.length; j++) {
      final i = indices[j];
      final desired = (desiredRows[i] * canvasHeight)
          .clamp(inset, maxTop).toDouble();
      result[i] = j == 0
          ? desired
          : math.max(desired, result[indices[j - 1]] + badgeHeight + gap);
    }
    // Backward pass: fit the last label and distribute upstream only if
    // necessary, without changing the order of labels on each side.
    result[indices.last] = math.min(result[indices.last], maxTop);
    for (var j = indices.length - 2; j >= 0; j--) {
      final current = indices[j];
      final next = indices[j + 1];
      result[current] = math.min(
        result[current], result[next] - badgeHeight - gap);
    }
    // The canvas is sized for the maximum badges per side, so this should
    // normally be a no-op. It also protects against negative top offsets.
    if (result[indices.first] < inset) {
      final correction = inset - result[indices.first];
      for (final index in indices) result[index] += correction;
    }
  }
  return result;
}

/// A single authentic anatomical PNG, side labels and leader-lines.
/// Nothing (including cm values) is baked into the PNG asset.
class BodyMeasurementSilhouette extends StatefulWidget {
  final List<BodyMeasurement> measurements;
  final MeasurementMetric selected;
  final ValueChanged<MeasurementMetric> onSelected;
  final VoidCallback? onAddMeasurement;
  final VoidCallback? onHistory;
  final bool live;

  const BodyMeasurementSilhouette({
    super.key,
    required this.measurements,
    required this.selected,
    required this.onSelected,
    this.onAddMeasurement,
    this.onHistory,
    this.live=false,
  });

  @override
  State<BodyMeasurementSilhouette> createState() =>
      _BodyMeasurementSilhouetteState();
}

class _BodyMeasurementSilhouetteState extends State<BodyMeasurementSilhouette> {
  bool _back = false;

  void _open(MeasurementMetric metric) {
    widget.onSelected(metric);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MeasurementMuscleDetailPage(
          metric: metric,
          measurements: widget.measurements,
          live:widget.live,
        ),
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    final accent = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionHeader(
          title:'Medidas corporales',
          trailing: widget.onAddMeasurement != null && widget.measurements.isNotEmpty
              ? TextButton.icon(
                  key: const Key('measurement_add_button'),
                  onPressed: widget.onAddMeasurement,
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const Text('Nueva'),
                ) : null,
        ),
        if(widget.measurements.isEmpty&&widget.onAddMeasurement!=null)...[
          SizedBox(height:AppUiTokens.of(context).itemGap),
          AppEmptyState(key:const ValueKey('progress_measurements_empty'),icon:Icons.straighten,
            title:'Registra tu punto de partida',description:'Añade tus medidas para seguir tu evolución corporal.',
            actionKey:const Key('measurement_add_button'),actionLabel:'Nueva medida',onAction:widget.onAddMeasurement),
        ],
        const SizedBox(height: AppSpacing.sm),
          SegmentedButton<bool>(
            key: const Key('measurement_view_switch'),
            segments: const [
              ButtonSegment(value:false,label:Text('Frente')),
              ButtonSegment(value:true,label:Text('Espalda')),
            ],
            selected: {_back},
            onSelectionChanged: (values) {
              final nextBack = values.first;
              setState(() => _back = nextBack);
              final positions = nextBack ? _rear : _front;
              if (!positions.any((entry) => entry.metric == widget.selected)) {
                widget.onSelected(nextBack
                    ? MeasurementMetric.waist : MeasurementMetric.chest);
              }
            },
            showSelectedIcon: false,
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? accent.primaryFaded : accent.surfaceHigh),
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? accent.primary : accent.textPrimary),
            ),
          ),
          SizedBox(height: AppUiTokens.of(context).itemGap),
          // The anatomy and individual badges float directly on the page.
          // Do not paint a rectangular surface behind the entire map:
          // that creates a visible slab in OLED / dark / light themes.
          KeyedSubtree(
            key: Key(_back ? 'silhouette_back' : 'silhouette_front'),
            child: LayoutBuilder(builder: (context, limits) {
              // The anatomical PNG has a 0.4 width/height ratio. Reserve
              // generous outer margins for readable left/right callouts.
              final w = limits.maxWidth;
              // Callouts must grow with accessibility text instead of
              // clipping two rows in a hard-coded 42px badge. Increase
              // canvas height enough to avoid same-side overlap at 320px.
              final scaler = MediaQuery.textScalerOf(context);
              final scale = scaler.scale(14) / 14;
              // At accessibility sizes allow the label name to wrap; never
              // shrink Outfit or obscure the numeric measurement.
              final nameLines = scale > 1.4 ? 2 : 1;
              final labelHeight = math.max(
                48.0,
                scaler.scale(AppTypography.labelSmall.fontSize!) *
                    AppTypography.labelSmall.height! * nameLines +
                    scaler.scale(AppTypography.bodySmall.fontSize!) *
                    AppTypography.bodySmall.height! +
                    AppSpacing.xxs * 2 + AppSpacing.xs,
              );
              // Four is the maximum number of callouts on either side.
              // Reserve actual reading space instead of inflating the
              // canvas from a fixed percentage of screen height.
              final h = math.max(
                math.max(405.0, labelHeight * 4 + 5 * 8.0),
                math.min(570.0, w * 1.43),
              );
              // Keep the actual PNG coordinate space at its intrinsic 0.4
              // width/height ratio. Previously the Image used BoxFit.contain
              // while dots used the full, stretched slot: at 160% text the
              // empty letterbox grew and markers drifted off the anatomy.
              const anatomyAspect = .4;
              final figureWidth = math.min(w * .57, h * .95 * anatomyAspect);
              final figureHeight = figureWidth / anatomyAspect;
              final figureLeft = (w - figureWidth) / 2;
              final figureTop = (h - figureHeight) / 2;
              final positions = _back ? _rear : _front;
              final history=BodyMeasurementHistory(widget.measurements,asOf:DateTime.now());
              final values={for(final c in positions) c.metric:SilhouetteMeasurementData.fromHistory(history,c.metric)};
              // Only draw leader lines for labels that really exist.
              // Every anatomical point remains interactive, even without data.
              final visible = [
                for (var i = 0; i < positions.length; i++)
                  if (values[positions[i].metric] != null) i,
              ];
              final ink = accent.primary;
              // Compact screens need wider labels when the user requests
              // larger accessibility text, without shrinking Outfit glyphs.
              final badgeWidth = w * (scale > 1.4 ? .33 : (w < 360 ? .30 : .265));
              final anchors = [
                for (final c in positions)
                  Offset(figureLeft + c.anchor.dx * figureWidth,
                    figureTop + c.anchor.dy * figureHeight),
              ];
              final labelTops = resolveMeasurementCalloutTops(
                desiredRows: [for (final i in visible) positions[i].row],
                onLeft: [for (final i in visible) positions[i].labelLeft],
                canvasHeight: h,
                badgeHeight: labelHeight,
              );
              final ends = [
                for (var j = 0; j < visible.length; j++)
                  Offset(positions[visible[j]].labelLeft
                      ? badgeWidth + 3 : w - badgeWidth - 3,
                    labelTops[j] + labelHeight * .5),
              ];
              return SizedBox(
                height: h,
                child: Stack(children: [
                  Positioned(
                    left:figureLeft, top:figureTop,
                    width:figureWidth,height:figureHeight,
                    child: Image.asset(
                      _back
                        ? 'assets/measurement_anatomy/png/body_back.png'
                        : 'assets/measurement_anatomy/png/body_front.png',
                      key: const Key('measurement_anatomy_png'),
                      fit:BoxFit.contain,
                      filterQuality:FilterQuality.high,
                      semanticLabel: _back
                          ? 'Anatomía muscular posterior'
                          : 'Anatomía muscular frontal',
                    ),
                  ),
                  Positioned.fill(child:IgnorePointer(child:CustomPaint(
                    painter:_LeaderLines(
                      anchors:[for(final i in visible) anchors[i]],
                      ends:ends,color:ink),
                  ))),
                  // Show all recorded contorno values as compact badges;
                  // still allow opening every unrecorded contour via its dot.
                  for (var j = 0; j < visible.length; j++)
                    Positioned(
                      left:positions[visible[j]].labelLeft
                          ? 3 : w-badgeWidth-3,
                      top:labelTops[j],
                      width:badgeWidth,
                      height:labelHeight,
                      child: _MeasureCalloutBadge(
                        key:Key('measure_chip_${positions[visible[j]].metric.name}'),
                        metric:positions[visible[j]].metric,
                        shortName:positions[visible[j]].shortName,
                        value:values[positions[visible[j]].metric],
                        selected:widget.selected == positions[visible[j]].metric,
                        onPressed:()=>_open(positions[visible[j]].metric),
                      ),
                    ),
                  for(var i=0;i<positions.length;i++)
                    Positioned(
                      key: Key('map_${_back?'back':'front'}_${positions[i].metric.name}'),
                      left:anchors[i].dx-22,top:anchors[i].dy-22,
                      width:44,height:44,
                      child:Semantics(
                        button:true,
                        label:'${positions[i].metric.label}, '
                          '${SilhouetteMeasurementData.formatted(values[positions[i].metric])}',
                        child:InkResponse(
                          radius:22,
                          onTap:()=>_open(positions[i].metric),
                          child:Center(child:Container(
                            width:widget.selected==positions[i].metric?13:10,
                            height:widget.selected==positions[i].metric?13:10,
                            decoration:BoxDecoration(
                              shape:BoxShape.circle,
                              color:ink,
                              border:Border.all(color:accent.surface,width:1.6),
                              
                            ),
                          )),
                        ),
                      ),
                    ),
                ]),
              );
            }),
          ),
          if (widget.onHistory != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.center,
              child: TextButton.icon(
                key: const Key('measurement_history_button'),
                onPressed: widget.onHistory,
                icon: const Icon(Icons.history_rounded),
                label: const Text('Ver historial'),
              ),
            ),
          ],
          Text(
            'Toca cualquier punto para consultar su perímetro, '
            'aunque todavía no tenga registros.',
            style: AppTypography.bodySmall.copyWith(
              color: accent.textSecondary),
          ),
        ],
      );

  }
}

class _MeasureCalloutBadge extends StatelessWidget {
  final MeasurementMetric metric;
  final String shortName;
  final SilhouetteMeasurement? value;
  final bool selected;
  final VoidCallback onPressed;
  const _MeasureCalloutBadge({
    super.key,required this.metric,required this.shortName,
    required this.value,required this.selected,
    required this.onPressed,
  });
  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final foreground = selected ? palette.onPrimary : palette.textPrimary;
    return Semantics(
      button: true,
      label: '${metric.label}: ${SilhouetteMeasurementData.formatted(value)}',
      child: Material(
        color: selected ? palette.primary : palette.surfaceHigh,
        borderRadius: AppRadius.sm_,
        child: InkWell(
          borderRadius: AppRadius.sm_,
          onTap: onPressed,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: AppRadius.sm_,
              border: Border.all(
                color: selected ? palette.primary : palette.surfaceBorder,
              ),
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xxs,
              vertical: AppSpacing.xxs,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  shortName,
                  maxLines: MediaQuery.textScalerOf(context).scale(14) / 14 > 1.4
                      ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTypography.labelSmall.copyWith(color: foreground),
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  value == null ? '—' : '${value!.value.toStringAsFixed(1).replaceAll('.', ',')} cm',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall.copyWith(
                    fontWeight: FontWeight.w700,
                    fontVariations: const [FontVariation('wght', 700)],
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: selected ? palette.onPrimary : palette.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LeaderLines extends CustomPainter {
  final List<Offset> anchors,ends;
  final Color color;
  const _LeaderLines({required this.anchors,
    required this.ends,required this.color});
  @override
  void paint(Canvas canvas,Size size){
    final pen=Paint()
      ..color=color.withValues(alpha:.90)
      ..strokeWidth=1.7
      ..strokeCap=StrokeCap.round
      ..style=PaintingStyle.stroke;
    for(var i=0;i<anchors.length;i++) {
      final a=anchors[i],e=ends[i];
      final knee=Offset(e.dx+(a.dx-e.dx)*.43,e.dy);
      canvas.drawPath(Path()..moveTo(e.dx,e.dy)
        ..lineTo(knee.dx,knee.dy)
        ..lineTo(a.dx,a.dy),pen);
    }
  }
  @override
  bool shouldRepaint(covariant _LeaderLines old) =>
    old.anchors!=anchors||old.ends!=ends||old.color!=color;
}

/// Dedicated page: PNG muscle crop, exact recorded values, recent entries
/// and a chart in the currently selected app theme/accent.
class MeasurementMuscleDetailPage extends StatefulWidget {
  final MeasurementMetric metric;
  final List<BodyMeasurement> measurements;
  const MeasurementMuscleDetailPage({
    super.key,required this.metric,required this.measurements,this.weightUnit=WeightUnit.kg,this.live=false,
  });

  final WeightUnit weightUnit;
  final bool live;
  @override
  State<MeasurementMuscleDetailPage> createState()=>_MeasurementMuscleDetailPageState();
}
class _MeasurementMuscleDetailPageState extends State<MeasurementMuscleDetailPage>{
  int? _months;
  @override
  Widget build(BuildContext context) {
    if(widget.live)return Consumer(builder:(context,ref,_)=>_build(context,ref.watch(bodyMeasurementProvider),ref.watch(settingsProvider).weightUnit));
    return _build(context,widget.measurements,widget.weightUnit);
  }
  Widget _build(BuildContext context,List<BodyMeasurement> measurements,WeightUnit weightUnit){
    final metric=widget.metric;
    final now=DateTime.now();
    final monthEnd=_months==null?null:DateTime(now.year,now.month-_months!+1,0).day;
    final from=_months==null?null:DateTime(now.year,now.month-_months!,math.min(now.day,monthEnd!));
    final value=SilhouetteMeasurementData.fromHistory(
      BodyMeasurementHistory(measurements,asOf:now),metric);
    final progress=MeasurementProgress(measurements,metric,asOf:now,from:from);
    final ui=AppUiTokens.of(context);
    double display(double v)=>metric==MeasurementMetric.weight?WeightConverter.displayWeight(v,weightUnit):v;
    final unit=metric==MeasurementMetric.weight?weightUnit.label:metric.unit;
    String format(double? v)=>v==null?'Sin registro':'${display(v).toStringAsFixed(1).replaceAll('.',',')} $unit';
    String delta(double? v)=>v==null?'Sin comparación':display(v).abs()<.05?'Sin cambio':'${v>0?'+':''}${format(v)}';
    final chartPoints=progress.points.map((p)=>MeasurementPoint(p.date,display(p.value))).toList();
    final records=chartPoints.reversed.toList();
    return Scaffold(appBar:AppBar(title:Text(metric.label)),
      body:ListView(padding:ui.pageInsets(),children:[
        if(SilhouetteMeasurementData.metrics.contains(metric)||metric==MeasurementMetric.calves)
          _MeasurementDetailArtwork(metric:metric),
        SizedBox(height:ui.itemGap),
        const AppSectionHeader(title:'Último registro'),
        Text(format(value?.value),key:const Key('measurement_detail_value'),style:AppTypography.headlineLarge),
        if(value!=null) ...[
          Text('Registrado el ${DateFormat('dd/MM/yyyy').format(value.date.toLocal())}',style:AppTypography.bodySmall),
          SizedBox(height:ui.itemGap),
          AppMetricGroup(minTileWidth:126,children:[
            CompactMetricValue(label:'Medida anterior',spokenLabel:'Medida anterior',value:format(value.previous)),
            CompactMetricValue(key:const Key('measurement_detail_delta'),label:'Cambio vs. anterior',spokenLabel:'Cambio vs. anterior',value:delta(value.delta)),
          ]),
        ]else const Text('Sin registros todavía.'),
        SizedBox(height:ui.sectionGap),
        const AppSectionHeader(title:'Evolución',subtitle:'Registros del período seleccionado.'),
        SizedBox(height:ui.itemGap),
        AppFilterField<int?>(controlKey:const Key('measurement_detail_period'),compact:true,label:'Período',value:_months,options:const [
          DropdownMenuItem<int?>(value:null,child:Text('Todo')),
          DropdownMenuItem<int?>(value:1,child:Text('1 mes')),
          DropdownMenuItem<int?>(value:3,child:Text('3 meses')),
          DropdownMenuItem<int?>(value:12,child:Text('1 año')),
        ],onChanged:(v)=>setState(()=>_months=v)),
        if(progress.canCompare)_MeasurementHistoryChart(key:ValueKey(_months),points:chartPoints,unit:unit)
        else if(progress.points.isEmpty) const Text('Sin registros en este período.')
        else const Text('No hay dos fechas distintas para comparar en este período.'),
        SizedBox(height:ui.sectionGap),
        const AppSectionHeader(title:'Registros recientes'),
        if(records.isEmpty) const Text('No hay registros que mostrar.'),
        for(final record in records.take(12))
          ListTile(dense:true,contentPadding:EdgeInsets.zero,
            title:Text('${record.value.toStringAsFixed(1).replaceAll('.',',')} $unit'),
            subtitle:Text(DateFormat('dd/MM/yyyy').format(record.date.toLocal()))),
        if(widget.live&&measurements.isNotEmpty)
          TextButton.icon(onPressed:()=>Navigator.of(context).push(MaterialPageRoute<void>(
            builder:(_)=>MeasurementHistoryPage(initialMetric:metric))),
            icon:const Icon(Icons.history),label:const Text('Ver historial completo')),
        SizedBox(height:ui.itemGap),
        Text(_measureInstructions(metric),style:AppTypography.bodyMedium),
        if(SilhouetteMeasurementData.metrics.contains(metric))
          Text('Un perímetro no mide un músculo aislado ni confirma ganancia muscular.',style:AppTypography.bodySmall),
      ]));
  }
}

/// Full original front/back plates; no crop, no separate PNG with baked
/// colors. The guide is rendered in normalized source coordinates.
class _MeasurementDetailArtwork extends StatelessWidget {
  final MeasurementMetric metric;
  const _MeasurementDetailArtwork({required this.metric});

  @override
  Widget build(BuildContext context) {
    final palette=AppColors.of(context);
    final region=_MeasurementArtworkRegion.forMetric(metric);
    Widget plate(bool back){
      final anchor=Offset(back==region.back?region.anchor.dx:1-region.anchor.dx,region.anchor.dy);
      return Column(children:[
        Text(back?'Posterior':'Frontal',style:AppTypography.labelSmall),
        AspectRatio(aspectRatio:.4,child:Stack(fit:StackFit.expand,children:[
          Image.asset(back?'assets/measurement_anatomy/png/body_back.png':'assets/measurement_anatomy/png/body_front.png',
            fit:BoxFit.contain,filterQuality:FilterQuality.high,
            semanticLabel:'Anatomía ${back?'posterior':'frontal'} · ${metric.label}'),
          IgnorePointer(child:LayoutBuilder(builder:(context,box)=>CustomPaint(
            painter:_CircumferenceGuidePainter(center:Offset(box.maxWidth*anchor.dx,box.maxHeight*anchor.dy),
              rx:box.maxWidth*region.radiusX,ry:box.maxHeight*region.radiusY*.35,color:palette.primary,chest:metric==MeasurementMetric.chest,back:back)))),
        ])),
      ]);
    }
    return LayoutBuilder(builder:(context,box){
      final width=math.min(100.0,(box.maxWidth-AppSpacing.sm)/2);
      return Row(key:const Key('measurement_detail_anatomy'),mainAxisAlignment:MainAxisAlignment.center,
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          SizedBox(width:width,child:plate(false)),
          const SizedBox(width:AppSpacing.sm),
          SizedBox(width:width,child:plate(true)),
        ]);
    });
  }
}

class _MeasurementArtworkRegion {
  final bool back;
  final Offset anchor;
  final double radiusX;
  final double radiusY;
  const _MeasurementArtworkRegion(this.back, this.anchor,
    this.radiusX, this.radiusY);

  static _MeasurementArtworkRegion forMetric(MeasurementMetric metric) =>
      switch (metric) {
        MeasurementMetric.chest =>
          const _MeasurementArtworkRegion(false,Offset(.50,.245),.30,.10),
        MeasurementMetric.neck =>
          const _MeasurementArtworkRegion(false, Offset(.50, .166), .14, .055),
        MeasurementMetric.shoulders =>
          const _MeasurementArtworkRegion(false, Offset(.50, .190), .36, .07),
        MeasurementMetric.leftArm =>
          const _MeasurementArtworkRegion(false, Offset(.785, .300), .11, .065),
        MeasurementMetric.rightArm =>
          const _MeasurementArtworkRegion(false, Offset(.215, .300), .11, .065),
        MeasurementMetric.leftForearm =>
          const _MeasurementArtworkRegion(true, Offset(.19, .385), .09, .055),
        MeasurementMetric.rightForearm =>
          const _MeasurementArtworkRegion(true, Offset(.81, .385), .09, .055),
        MeasurementMetric.waist =>
          const _MeasurementArtworkRegion(true, Offset(.50, .360), .25, .055),
        MeasurementMetric.hips =>
          const _MeasurementArtworkRegion(true, Offset(.54, .460), .32, .07),
        // Individual tape rings must stay on ONE limb. The source PNG uses
        // image-right for anatomical left in front, image-left behind.
        // A radius of .15 on thighs spanned the inter-leg gap; narrowing and
        // moving laterally prevents falsely highlighting both thighs.
        MeasurementMetric.leftLeg =>
          const _MeasurementArtworkRegion(false, Offset(.625, .535), .095, .07),
        MeasurementMetric.rightLeg =>
          const _MeasurementArtworkRegion(false, Offset(.375, .535), .095, .07),
        MeasurementMetric.leftCalf =>
          const _MeasurementArtworkRegion(true, Offset(.33, .730), .085, .06),
        MeasurementMetric.rightCalf =>
          const _MeasurementArtworkRegion(true, Offset(.67, .730), .085, .06),
        // Historical general calf records are NOT attributed to either side.
        MeasurementMetric.calves =>
          const _MeasurementArtworkRegion(true, Offset(.50, .730), .28, .06),
        _ =>
          const _MeasurementArtworkRegion(false, Offset(.50, .245), .30, .20),
      };
}

class _CircumferenceGuidePainter extends CustomPainter {
  final Offset center;
  final double rx, ry;
  final Color color;
  final bool chest,back;
  const _CircumferenceGuidePainter({
    required this.center, required this.rx,
    required this.ry, required this.color, this.chest=false,this.back=false,
  });
  @override
  void paint(Canvas canvas, Size size) {
    if(chest){
      // Approximate bilateral chest/dorsal regions at tape height, using the
      // same coordinate space as the full original plates.
      for(final sign in [-1.0,1.0]){
        Offset p(double x,double y)=>Offset(size.width*(.5+sign*x),size.height*y);
        final path=Path()..moveTo(p(.035,.209).dx,p(.035,.209).dy)
          ..quadraticBezierTo(p(.20,.193).dx,p(.20,.193).dy,p(.245,.226).dx,p(.245,.226).dy)
          ..quadraticBezierTo(p(.23,back ? .305 : .272).dx,p(.23,back ? .305 : .272).dy,p(.065,back ? .31 : .274).dx,p(.065,back ? .31 : .274).dy)
          ..close();
        canvas.drawPath(path,Paint()..color=color.withValues(alpha:.30));
      }
    }
    final rect = Rect.fromCenter(
      center: center, width: rx * 2, height: ry * 2);
    // A thin tape-position guide, not a filled muscle heatmap.
    canvas.drawOval(rect, Paint()
      ..color = color.withValues(alpha: .12)
      ..style = PaintingStyle.fill);
    canvas.drawOval(rect, Paint()
      ..color = color.withValues(alpha: .92)
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(covariant _CircumferenceGuidePainter old) =>
    old.center != center || old.rx != rx ||
    old.ry != ry || old.color != color || old.chest!=chest || old.back!=back;
}

/// Tappable, chronological measurement history; selection never changes
/// the underlying recorded observations or their order.
class _MeasurementHistoryChart extends StatefulWidget {
  final List<MeasurementPoint> points;
  final String unit;
  const _MeasurementHistoryChart({super.key,required this.points,required this.unit});

  @override
  State<_MeasurementHistoryChart> createState() =>
      _MeasurementHistoryChartState();
}

class _MeasurementHistoryChartState extends State<_MeasurementHistoryChart> {
  DateTime? _selectedDate;

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final match=points.indexWhere((p)=>p.date==_selectedDate);
    final index=match<0?points.length-1:match;
    final selected = points[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder:(context, limits){
          final geometry=ProgressTimelineGeometry(
            [for(final p in points)(date:p.date,value:p.value)],
            leftInset:ProgressTimelineGeometry.leftInsetFor(context));
          return GestureDetector(
            behavior:HitTestBehavior.opaque,
            onTapUp:(details)=>setState(()=>_selectedDate=points[geometry.nearest(
              details.localPosition,Size(limits.maxWidth,150))].date),
            child:SizedBox(height:150,width:limits.maxWidth,
              child:CustomPaint(
                key:const Key('measurement_detail_chart'),
                painter:ProgressTimelinePainter(geometry:geometry,
                  lineColor:AppColors.of(context).primary,
                  gridColor:ProgressChartStyle.gridColor(context),
                  surface:AppColors.of(context).surface,
                  axisStyle:ProgressChartStyle.axisText(context).copyWith(fontSize:12),
                  scaler:MediaQuery.textScalerOf(context),selectedPointIndex:index),
              )),
          );
        }),
        Wrap(
          spacing: 8,
          runSpacing: 3,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(DateFormat('dd/MM/yyyy').format(points.first.date),
              style: AppTypography.labelSmall),
            Text(DateFormat('dd/MM/yyyy').format(points.last.date),
              style: AppTypography.labelSmall),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '${selected.value.toStringAsFixed(1).replaceAll('.', ',')} ${widget.unit} · ${DateFormat('dd/MM/yyyy').format(selected.date)}',
          key: const Key('measurement_chart_selected_record'),
          style: AppTypography.labelMedium,
          textAlign: TextAlign.end,
        ),
      ],
    );
  }
}

/// A tape records full contours, not the size of individual muscles.
String _measureInstructions(MeasurementMetric metric) => switch (metric) {
  MeasurementMetric.neck => 'Mide el cuello por debajo de la laringe sin comprimir la cinta.',
  MeasurementMetric.shoulders => 'Rodea deltoides y espalda alta; no mide trapecios por separado.',
  MeasurementMetric.chest => 'Tórax: rodea pecho y espalda a la altura del pecho, tras exhalar normalmente.',
  MeasurementMetric.leftArm || MeasurementMetric.rightArm => 'Mide a mitad entre hombro y codo con el brazo relajado.',
  MeasurementMetric.leftForearm || MeasurementMetric.rightForearm => 'Mide el contorno máximo del antebrazo, sin contraerlo.',
  MeasurementMetric.leftLeg || MeasurementMetric.rightLeg => 'Mide a mitad del muslo; incluye cuádriceps, isquios y aductores.',
  MeasurementMetric.waist => 'Mide la cintura siempre en el mismo punto, sin apretar la cinta.',
  MeasurementMetric.hips => 'Mide la máxima circunferencia de caderas y glúteos.',
  MeasurementMetric.leftCalf || MeasurementMetric.rightCalf => 'Mide la circunferencia máxima de cada pantorrilla, por separado.',
  MeasurementMetric.calves => 'Dato antiguo general de gemelos, sin distinción de lado.',
  _ => 'Registra bajo condiciones similares; no equivale a tamaño de músculo.',
};
