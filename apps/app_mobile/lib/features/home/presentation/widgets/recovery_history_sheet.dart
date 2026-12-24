import 'package:gym_tracker/core/theme/components/app_summary_controls.dart';
import 'package:core/features/recovery/application/recovery_history.dart';
import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/features/recovery/application/recovery_performance_correlation.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'recovery_history_filter.dart';
import 'recovery_check_in_card.dart';
import 'recovery_private_note.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:core/features/recovery/application/adaptive_recovery.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';

Future<void> showRecoveryHistorySheet(
  BuildContext context,
  List<RecoveryCheckIn> entries,
  RecoveryPerformanceInsight performance, {
  SleepDiary? sleep,
}) async {
  await Navigator.of(context).push<void>(MaterialPageRoute<void>(builder:(_)=>const RecoveryHistoryPage()));
}

class RecoveryHistoryPage extends ConsumerStatefulWidget {
  const RecoveryHistoryPage({super.key});
  @override
  ConsumerState<RecoveryHistoryPage> createState()=>_RecoveryHistoryPageState();
}
class _RecoveryHistoryPageState extends ConsumerState<RecoveryHistoryPage>{
  int? days=30;
  DateTimeRange? custom;
  int visible=30,chartPage=0;
  @override
  Widget build(BuildContext context){
    final now=DateTime.now();
    final all=ref.watch(recoveryHistoryProvider);
    final ui=AppUiTokens.of(context);
    final filter=RecoveryHistoryFilter(now:now,days:days,custom:custom,
      earliest:all.isEmpty?null:all.last.date,
      onDays:(value)=>setState((){days=value;custom=null;visible=30;chartPage=0;}),
      onCustom:(value)=>setState((){custom=value;visible=30;chartPage=0;}));
    final history=RecoveryHistorySnapshot.fromEntries(all.where((e)=>filter.range.contains(e.date)),limit:null);
    final performance=ref.watch(recoveryPerformanceForRangeProvider(filter.range));
    final chartRows=history.entries.skip(chartPage*30).take(30).toList();
    final chartHistory=RecoveryHistorySnapshot.fromEntries(chartRows,limit:null);
    return Scaffold(appBar:AppBar(title:const Text('Recuperación')),body:ListView(
      padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
        filter,
        SizedBox(height:ui.sectionGap),
        if(history.isEmpty)const _EmptyHistory() else ...[
          _SummaryStrip(history:history),
          if(AdaptiveRecovery.persistentFatigue(all,now))...[
            SizedBox(height:ui.itemGap),
            ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.battery_alert,color:AppColors.of(context).warning),
              title:const Text('Revisa la exigencia de la semana'),
              subtitle:const Text('Has registrado energía baja o fatiga elevada en días recientes. Considera revisar la planificación.')),
          ],
          SizedBox(height:ui.sectionGap),
          _ScoreChart(history:chartHistory,maxPoints:30),
          if(history.entries.length>30)Text('Registros ${chartPage*30+1}–${chartPage*30+chartRows.length} de ${history.entries.length}',style:AppTypography.bodySmall),
          if(history.entries.length>30)Row(children:[
            TextButton(onPressed:chartPage>0?()=>setState(()=>chartPage--):null,child:const Text('Más recientes')),
            const Spacer(),
            TextButton(onPressed:(chartPage+1)*30<history.entries.length?()=>setState(()=>chartPage++):null,child:const Text('Más antiguos')),
          ]),
        ],
        SizedBox(height:ui.sectionGap),
        _PerformanceCorrelationCard(insight:performance),
        if(performance.points.any((p)=>p.sleepMinutes!=null||p.rirChange!=null))...[
          SizedBox(height:ui.itemGap),
          ExpansionTile(tilePadding:EdgeInsets.zero,title:const Text('Contexto de sesiones comparables'),children:[
            for(final point in performance.points.where((p)=>p.sleepMinutes!=null||p.rirChange!=null).take(visible))
              ListTile(contentPadding:EdgeInsets.zero,title:Text('${_compactDate(point.date)} · ${point.routineName}'),
                subtitle:Text([if(point.sleepMinutes!=null)'Sueño: ${FitnessFormatter.formatDurationMinutes(point.sleepMinutes!)}',
                  if(point.rirChange!=null)'Cambio RIR medio: ${point.rirChange!.toStringAsFixed(1)}'].join(' · '))),
          ]),
        ],
        SizedBox(height:ui.sectionGap),
        Text('Registros diarios',style:AppTypography.headlineMedium),
        SizedBox(height:ui.itemGap),
        for(final entry in history.entries.take(visible))Padding(padding:EdgeInsets.only(bottom:ui.itemGap),
          child:PremiumCard(child:ExpansionTile(tilePadding:EdgeInsets.zero,
            title:Text(_dateLabel(entry.date)),subtitle:Text('${recoveryDisplayLabel(entry.status)} · ${entry.score}/100'),
            children:[_HistoryEntryCard(entry:entry),
              TextButton(onPressed:()=>showRecoveryCheckInSheet(context,entry.date,current:entry,edit:true),child:const Text('Editar check-in'))]))),
        if(history.entries.length>visible)TextButton(onPressed:()=>setState(()=>visible+=30),child:const Text('Mostrar más registros')),
      ]));
  }
}

class _PerformanceCorrelationCard extends StatelessWidget {
  final RecoveryPerformanceInsight insight;

  const _PerformanceCorrelationCard({required this.insight});

  @override
  Widget build(BuildContext context) {
    final color = _associationColor(context, insight.association);
    final minimum = RecoveryPerformanceInsight.minimumComparableSessions;

    return PremiumCard(decorativeBorder:true,borderColor:color.withValues(alpha:0.3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: AppRadius.md_,
                ),
                child: Icon(Icons.compare_arrows_rounded, color: color),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recuperación vs rendimiento',
                      style: AppTypography.headlineSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Volumen con los mismos ejercicios y repeticiones registradas. Se excluyen sesiones adaptadas identificadas.',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.of(context).textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (!insight.hasEnoughData) ...[
            Text('Días con recuperación previa y sesión identificable: ${insight.matchedWorkoutDays}.',style:AppTypography.bodySmall),
            const SizedBox(height:AppSpacing.xs),
            const Text('Una comparación requiere una sesión anterior equivalente, mismos ejercicios y repeticiones, series de trabajo y recuperación registrada antes de comenzar. Las sesiones adaptadas se excluyen.'),
            Text(
              insight.comparableSessions >= minimum
                  ? 'Aún no hay variación suficiente para estimar una asociación.'
                  : 'Se necesitan al menos $minimum comparaciones y recuperación registrada antes de entrenar.',
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.of(context).textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(
              value: (insight.comparableSessions / minimum).clamp(0.0, 1.0).toDouble(),
              minHeight: 7,
              borderRadius: BorderRadius.circular(99),
              backgroundColor: AppColors.of(context).surfaceBorder,
              color: color,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${insight.comparableSessions}/$minimum comparaciones · faltan ${insight.missingComparisons}',
              style: AppTypography.labelSmall.copyWith(color: color),
            ),
          ] else ...[
            Text(
              _associationLabel(insight.association),
              style: AppTypography.labelLarge.copyWith(color: color),
            ),
            const SizedBox(height: 4),
            Text(
              _associationSummary(insight.association),
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.of(context).textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                _CorrelationMetric(
                  label: 'COEFICIENTE',
                  value: 'r ${(insight.coefficient ?? 0).toStringAsFixed(2)}',
                  color: color,
                ),
                _CorrelationMetric(
                  label: 'CAMBIO MEDIO',
                  value: _signedPercent(insight.averageVolumeChangePercent),
                  color: AppColors.of(context).info,
                ),
                _CorrelationMetric(
                  label: 'COMPARACIONES',
                  value: '${insight.comparableSessions}',
                  color: AppColors.of(context).textSecondary,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ...insight.points
                .take(3)
                .map(
                  (point) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_compactDate(point.date)} · ${point.routineName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.bodySmall,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          '${point.recoveryScore}/100',
                          style: AppTypography.labelSmall.copyWith(
                            color: _statusColor(context, point.recoveryStatus),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          _signedPercent(point.volumeChangePercent),
                          style: AppTypography.labelSmall.copyWith(
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
          const SizedBox(height: AppSpacing.sm),
          const AppDecorativeDivider(),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Asociación descriptiva, no demuestra causa. No recomienda aumentar carga ni entrenar con dolor.',
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.of(context).textDisabled,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _CorrelationMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _CorrelationMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AppRadius.sm_,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        '$label · $value',
        style: AppTypography.labelSmall.copyWith(color: color),
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  final RecoveryHistorySnapshot history;

  const _SummaryStrip({required this.history});

  @override
  Widget build(BuildContext context) {
    final cards=[
      _MetricCard(label:'PROMEDIO',value:'${history.averageScore}',color:_scoreColor(context,history.averageScore)),
      _MetricCard(label:'FAVORABLES',value:'${history.countFor(RecoveryStatus.ready)}',color:AppColors.of(context).success),
      _MetricCard(label:'REGISTROS',value:'${history.completedDays}',color:AppColors.of(context).info),
    ];
    final gap=AppUiTokens.of(context).itemGap;
    return LayoutBuilder(builder:(context,constraints){
      final compact=constraints.maxWidth<300||MediaQuery.textScalerOf(context).scale(14)>20;
      return compact?Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        for(var i=0;i<cards.length;i++)...[
          if(i>0)SizedBox(height:gap),cards[i],
        ],
      ]):Row(children:[for(var i=0;i<cards.length;i++)...[
        if(i>0)SizedBox(width:gap),Expanded(child:cards[i]),
      ]]);
    });
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return PremiumCard(padding:AppUiTokens.of(context).compactCardInsets,decorativeBorder:true,borderColor:color.withValues(alpha:0.28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTypography.labelSmall),
          const SizedBox(height: 2),
          Text(value, style: AppTypography.monoLarge.copyWith(color: color)),
        ],
      ),
    );
  }
}

class _ScoreChart extends StatelessWidget {
  final RecoveryHistorySnapshot history;
  final int maxPoints;

  const _ScoreChart({required this.history, required this.maxPoints});

  @override
  Widget build(BuildContext context) {
    final allPoints = history.chronological;
    final start = allPoints.length > maxPoints
        ? allPoints.length - maxPoints
        : 0;
    final points = allPoints.sublist(start);

    return PremiumCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Puntaje por check-in', style: AppTypography.headlineSmall),
          const SizedBox(height: AppSpacing.md),
          SingleChildScrollView(scrollDirection:Axis.horizontal,child:SizedBox(
            width:points.length*64.0,height: 190+MediaQuery.textScalerOf(context).scale(24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: points
                  .map((entry) {
                    final color = _statusColor(context, entry.status);
                    final barHeight = entry.score * 1.2;
                    return Expanded(
                      child: Tooltip(
                        message:
                            '${_dateLabel(entry.date)} · ${entry.score}/100',
                        child: Semantics(
                          label:
                              '${_dateLabel(entry.date)}, recuperación ${entry.score} de 100',
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  '${entry.score}',
                                  style: AppTypography.labelSmall.copyWith(
                                    color: color,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                AnimatedContainer(
                                  duration: AppMotion.standard,
                                  curve: AppMotion.curve,
                                  width: double.infinity,
                                  height: barHeight,
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.78),
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(AppRadius.xs),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  _compactDate(entry.date),
                                  maxLines: 1,
                                  style: AppTypography.labelSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  })
                  .toList(growable: false),
            ),
          )),
          const SizedBox(height: AppSpacing.sm),
          _StatusLegend(history: history),
        ],
      ),
    );
  }
}

class _StatusLegend extends StatelessWidget {
  final RecoveryHistorySnapshot history;

  const _StatusLegend({required this.history});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: RecoveryStatus.values
          .map((status) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _statusColor(context, status),
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  '${_shortStatus(status)} ${history.countFor(status)}',
                  style: AppTypography.bodySmall,
                ),
              ],
            );
          })
          .toList(growable: false),
    );
  }
}

class _HistoryEntryCard extends StatelessWidget {
  final RecoveryCheckIn entry;

  const _HistoryEntryCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Wrap(spacing:AppSpacing.xs,runSpacing:AppSpacing.xs,children:[
        _MetricBadge(label:'Energía',value:entry.energy),
        _MetricBadge(label:'Calidad del sueño',value:entry.sleep),
        _MetricBadge(label:'Estrés',value:entry.stress),
        _MetricBadge(label:'Fatiga',value:entry.soreness),
      ]),
      if(entry.fatiguedAreas.isNotEmpty)Text('Zonas: ${entry.fatiguedAreas.join(', ')}'),
      if(entry.painReported)const Text('Dolor o lesión reportada.'),
      SizedBox(height:AppUiTokens.of(context).itemGap),
      Text(entry.recommendation,style:AppTypography.bodySmall),
      if(entry.privateNoteId!=null)RecoveryPrivateNote(id:entry.privateNoteId!),
    ]);
  }
}

class _MetricBadge extends StatelessWidget {
  final String label;
  final int value;

  const _MetricBadge({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.of(context).surfaceHigh,
        borderRadius: AppRadius.sm_,
        border: Border.all(color: AppColors.of(context).surfaceBorder),
      ),
      child: Text('$label $value', style: AppTypography.labelSmall),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    return PremiumCard(
      child: Column(
        children: [
          Icon(
            Icons.insights_outlined,
            size: 42,
            color: AppColors.of(context).textDisabled,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text('Sin check-ins en este período', style: AppTypography.headlineMedium),
          const SizedBox(height: 4),
          Text(
            'Selecciona otro período o completa un check-in.',
            textAlign: TextAlign.center,
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.of(context).textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

Color _scoreColor(BuildContext context, int score) {
  if (score >= 75) return AppColors.of(context).success;
  if (score >= 55) return AppColors.of(context).warning;
  return AppColors.of(context).error;
}

Color _statusColor(BuildContext context, RecoveryStatus status) {
  return switch (status) {
    RecoveryStatus.ready => AppColors.of(context).success,
    RecoveryStatus.moderate => AppColors.of(context).warning,
    RecoveryStatus.low => AppColors.of(context).error,
  };
}

String _shortStatus(RecoveryStatus status) {
  return switch (status) {
    RecoveryStatus.ready => 'Listo',
    RecoveryStatus.moderate => 'Moderado',
    RecoveryStatus.low => 'Bajo',
  };
}

String _compactDate(DateTime date) => '${date.day}/${date.month}';

String _dateLabel(DateTime date) {
  final today = DateTime.now();
  final normalizedToday = DateTime(today.year, today.month, today.day);
  final normalizedDate = DateTime(date.year, date.month, date.day);
  final difference = normalizedToday.difference(normalizedDate).inDays;
  if (difference == 0) return 'Hoy';
  if (difference == 1) return 'Ayer';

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

Color _associationColor(
  BuildContext context,
  RecoveryPerformanceAssociation association,
) {
  return switch (association) {
    RecoveryPerformanceAssociation.insufficient => AppColors.of(
      context,
    ).textSecondary,
    RecoveryPerformanceAssociation.positive => AppColors.of(context).success,
    RecoveryPerformanceAssociation.neutral => AppColors.of(context).info,
    RecoveryPerformanceAssociation.inverse => AppColors.of(context).warning,
  };
}

String _associationLabel(RecoveryPerformanceAssociation association) {
  return switch (association) {
    RecoveryPerformanceAssociation.insufficient => 'Datos insuficientes',
    RecoveryPerformanceAssociation.positive => 'Asociación positiva',
    RecoveryPerformanceAssociation.neutral => 'Sin patrón claro',
    RecoveryPerformanceAssociation.inverse => 'Asociación inversa',
  };
}

String _associationSummary(RecoveryPerformanceAssociation association) {
  return switch (association) {
    RecoveryPerformanceAssociation.insufficient =>
      'Todavía no hay suficientes comparaciones para describir un patrón.',
    RecoveryPerformanceAssociation.positive =>
      'En estos registros, puntajes más altos coincidieron con mayores cambios de volumen.',
    RecoveryPerformanceAssociation.neutral =>
      'En estos registros no aparece una relación consistente entre ambas medidas.',
    RecoveryPerformanceAssociation.inverse =>
      'En estos registros, puntajes más altos coincidieron con menores cambios de volumen.',
  };
}

String _signedPercent(double value) {
  final prefix = value > 0 ? '+' : '';
  return '$prefix${value.toStringAsFixed(1)}%';
}

