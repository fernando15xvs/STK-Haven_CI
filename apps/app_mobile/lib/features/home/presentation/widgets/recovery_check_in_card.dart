import 'package:gym_tracker/core/theme/components/app_rating_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/features/recovery/application/recovery_history.dart';
import 'package:core/features/recovery/application/recovery_performance_correlation.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';

import 'recovery_history_sheet.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:core/features/recovery/application/adaptive_recovery.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';

enum RecoveryCheckInTiming { planned, active, completed }

class RecoveryCheckInCard extends ConsumerWidget {
  const RecoveryCheckInCard({
    super.key,
    this.compact = false,
    this.trainingContext = RecoveryCheckInTiming.planned,
  });

  final bool compact;
  final RecoveryCheckInTiming trainingContext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checkIn = ref.watch(recoveryProvider);
    final history = compact ? const <RecoveryCheckIn>[] : ref.watch(recoveryHistoryProvider);
    final snapshot = RecoveryHistorySnapshot.fromEntries(history);
    final onHistory = compact || history.isEmpty
        ? null
        : () {
            showRecoveryHistorySheet(context, history, ref.read(recoveryPerformanceProvider),
              sleep: ref.read(sleepDiaryProvider));
          };

    return PremiumCard(
      padding: compact ? AppUiTokens.of(context).compactCardInsets : null,
      onTap: () => _showCheckInSheet(context, ref, checkIn),
      borderColor: _statusColor(context, checkIn).withValues(alpha: 0.32),
      child: checkIn == null
          ? _EmptyRecoveryState(
              onHistory: onHistory,
              compact: compact,
              trainingContext: trainingContext,
            )
          : _RecoverySummary(
              checkIn: checkIn,
              history: snapshot,
              onHistory: onHistory,
              compact: compact,
            ),
    );
  }

  Future<void> _showCheckInSheet(BuildContext context,WidgetRef ref,RecoveryCheckIn? current) {
    final now=DateTime.now();
    return showRecoveryCheckInSheet(context,now,current:current!=null&&SleepDiary.dayKey(current.date)==SleepDiary.dayKey(now)?current:null);
  }

  static Color _statusColor(BuildContext context, RecoveryCheckIn? checkIn) {
    if (checkIn == null) return AppColors.of(context).primary;
    return switch (checkIn.status) {
      RecoveryStatus.ready => AppColors.of(context).success,
      RecoveryStatus.moderate => AppColors.of(context).warning,
      RecoveryStatus.low => AppColors.of(context).error,
    };
  }
}

class _EmptyRecoveryState extends StatelessWidget {
  final VoidCallback? onHistory;
  final bool compact;
  final RecoveryCheckInTiming trainingContext;

  const _EmptyRecoveryState({
    this.onHistory,
    this.compact = false,
    this.trainingContext = RecoveryCheckInTiming.planned,
  });

  @override
  Widget build(BuildContext context) {
    if (compact) {
      final hint = switch (trainingContext) {
        RecoveryCheckInTiming.active => 'Revisa cómo te sientes durante tu sesión.',
        RecoveryCheckInTiming.completed => 'Registra cómo te sientes después de entrenar.',
        RecoveryCheckInTiming.planned => 'Check-in rápido · 20 segundos',
      };
      return Row(
        children: [
          Icon(Icons.favorite_border_rounded,
              size: 24, color: AppColors.of(context).primary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '¿Cómo está tu cuerpo hoy?',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyMedium.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  hint,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.of(context).textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (onHistory != null)
            IconButton(
              tooltip: 'Ver historial de recuperación',
              onPressed: onHistory,
              icon: Icon(Icons.insights_outlined,
                  color: AppColors.of(context).primary),
            )
          else
            Icon(Icons.chevron_right,
                color: AppColors.of(context).textSecondary),
        ],
      );
    }
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppColors.of(context).primaryFaded,
            borderRadius: AppRadius.md_,
          ),
          child: Icon(
            Icons.favorite_outline,
            color: AppColors.of(context).primary,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '¿Cómo llega tu cuerpo hoy?',
                style: AppTypography.headlineMedium,
              ),
              const SizedBox(height: 3),
              Text(
                'Haz un check-in de 20 segundos antes de entrenar.',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.of(context).textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (onHistory != null)
          IconButton(
            tooltip: 'Ver historial de recuperación',
            onPressed: onHistory,
            icon: Icon(
              Icons.insights_outlined,
              color: AppColors.of(context).primary,
            ),
          )
        else
          Icon(Icons.chevron_right, color: AppColors.of(context).textSecondary),
      ],
    );
  }
}

class _RecoverySummary extends StatelessWidget {
  final RecoveryCheckIn checkIn;
  final RecoveryHistorySnapshot history;
  final VoidCallback? onHistory;
  final bool compact;

  const _RecoverySummary({
    required this.checkIn,
    required this.history,
    this.onHistory,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = switch (checkIn.status) {
      RecoveryStatus.ready => AppColors.of(context).success,
      RecoveryStatus.moderate => AppColors.of(context).warning,
      RecoveryStatus.low => AppColors.of(context).error,
    };
    final trends = <(String, RecoveryMetricTrend?)>[
      ('Energía', history.energyTrend),
      ('Sueño', history.sleepTrend),
      ('Estrés', history.stressTrend),
      ('Molestia', history.sorenessTrend),
    ];
    final visibleTrends = trends.where((item) => item.$2 != null).toList();

    // The Home overview is a single status row; full trend/recommendation
    // detail remains available through recovery's original paths.
    if (compact) {
      return Row(
        children: [
          Icon(Icons.favorite_rounded, size: 24, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Recuperación de hoy',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium.copyWith(
                      fontWeight: FontWeight.w600,
                    )),
                Text('${checkIn.status.label} · ${checkIn.score}/100',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.of(context).textSecondary,
                    )),
              ],
            ),
          ),
          if (onHistory != null)
            IconButton(
              tooltip: 'Ver historial de recuperación',
              onPressed: onHistory,
              icon: Icon(Icons.insights_outlined,
                  color: AppColors.of(context).primary),
            )
          else
            Icon(Icons.chevron_right,
                color: AppColors.of(context).textSecondary),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 52,
              height: 52,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: checkIn.score / 100,
                    strokeWidth: 5,
                    backgroundColor: AppColors.of(context).surfaceBorder,
                    color: color,
                  ),
                  Text(
                    '${checkIn.score}',
                    style: AppTypography.labelLarge.copyWith(color: color),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'RECUPERACIÓN DE HOY',
                    style: AppTypography.labelMedium.copyWith(color: color),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    checkIn.status.label,
                    style: AppTypography.headlineMedium,
                  ),
                ],
              ),
            ),
            if (onHistory != null)
              IconButton(
                tooltip: 'Ver historial de recuperación',
                onPressed: onHistory,
                icon: Icon(
                  Icons.insights_outlined,
                  color: AppColors.of(context).primary,
                ),
              )
            else
              Icon(Icons.tune, color: AppColors.of(context).textSecondary),
          ],
        ),
        SizedBox(height: compact ? AppSpacing.sm : AppSpacing.md),
        Text(
          checkIn.recommendation,
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.of(context).textSecondary,
            height: 1.45,
          ),
        ),
        if (!compact && visibleTrends.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Divider(color: AppColors.of(context).surfaceBorder),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'TENDENCIA RECIENTE',
            style: AppTypography.labelSmall.copyWith(
              color: AppColors.of(context).textSecondary,
            ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: visibleTrends
                .map((item) => _TrendChip(label: item.$1, trend: item.$2!))
                .toList(growable: false),
          ),
        ],
      ],
    );
  }
}

class _TrendChip extends StatelessWidget {
  const _TrendChip({required this.label, required this.trend});

  final String label;
  final RecoveryMetricTrend trend;

  @override
  Widget build(BuildContext context) {
    final delta = trend.delta;
    final symbol = trend.isStable
        ? '→'
        : delta > 0
        ? '↑'
        : '↓';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.of(context).surfaceHigh,
        borderRadius: AppRadius.sm_,
        border: Border.all(color: AppColors.of(context).surfaceBorder),
      ),
      child: Text(
        '$label $symbol ${trend.recentAverage.toStringAsFixed(1)}/5',
        style: AppTypography.labelSmall,
      ),
    );
  }
}

/// Single editor used for today's and historical check-ins. The rating is
/// persisted only with the recovery record; legacy standalone ratings can
/// prefill the field but are not written back to the sleep diary.
Future<void> showRecoveryCheckInSheet(BuildContext context,DateTime date,{RecoveryCheckIn? current}) async {
  await BottomActionSheet.open<void>(context:context,
    builder:(_)=>_CheckInEditor(date:date,current:current));
}
class _CheckInEditor extends ConsumerStatefulWidget {
  const _CheckInEditor({required this.date,this.current});
  final DateTime date;
  final RecoveryCheckIn? current;
  @override
  ConsumerState<_CheckInEditor> createState()=>_CheckInEditorState();
}
class _CheckInEditorState extends ConsumerState<_CheckInEditor>{
  late final Object? storage;
  late int? energy,sleep,stress,soreness;
  bool? pain;
  late Set<String> areas;
  bool busy=false,dirty=false,closing=false;
  String? error;
  @override
  void initState(){
    super.initState();
    storage=ref.read(recoveryProvider.notifier).storageIdentity;
    final current=widget.current;
    energy=current?.energy;stress=current?.stress;soreness=current?.soreness;
    sleep=current?.sleep??ref.read(sleepDiaryProvider).qualityFor(widget.date);
    pain=current?.painReported;areas={...?current?.fatiguedAreas};
  }
  void change(VoidCallback update){if(!busy)setState((){update();dirty=true;});}
  Future<void> close()async{
    if(busy||closing)return;
    closing=true;
    final discard=!dirty||await showDialog<bool>(context:context,builder:(dialog)=>AlertDialog(
      title:const Text('¿Descartar cambios?'),content:const Text('Tu check-in guardado no cambiará.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('Seguir editando')),
        FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const Text('Descartar'))]))==true;
    closing=false;
    if(mounted&&discard)Navigator.pop(context);
  }
  Future<void> save()async{
    if(busy||closing||pain==null||[energy,sleep,stress,soreness].contains(null))return;
    setState((){busy=true;error=null;});
    try{
      await ref.read(recoveryProvider.notifier).save(date:widget.date,expectedStorage:storage,
        energy:energy!,sleep:sleep!,stress:stress!,soreness:soreness!,
        fatiguedAreas:soreness!>=2?areas.toList():const [],painReported:pain!);
      if(mounted)Navigator.pop(context);
    }catch(_){if(mounted)setState((){busy=false;error='No se pudo guardar. Comprueba tu sesión e inténtalo otra vez.';});}
  }
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final completed=[energy,sleep,stress,soreness].whereType<int>().length;
    return PopScope(canPop:!busy&&!dirty,onPopInvokedWithResult:(didPop,_) {if(!didPop)close();},
      child:AppSheetFrame(title:'Check-in diario',onClose:busy?null:close,closeTooltip:'Cerrar check-in',
        scrollKey:const ValueKey('recovery_check_in_body'),
        content:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text('¿Cómo te sientes? · ${widget.date.day}/${widget.date.month}',style:AppTypography.bodySmall),
          SizedBox(height:ui.itemGap),
          AppRatingSelector(icon:Icons.bolt_outlined,label:'Energía',low:'Muy baja',high:'Excelente',value:energy,enabled:!busy,onChanged:(v)=>change(()=>energy=v)),
          SizedBox(height:ui.itemGap),
          AppRatingSelector(icon:Icons.bedtime_outlined,label:'Calidad del sueño',low:'Poco reparador',high:'Muy reparador',value:sleep,enabled:!busy,onChanged:(v)=>change(()=>sleep=v)),
          SizedBox(height:ui.itemGap),
          AppRatingSelector(icon:Icons.psychology_alt_outlined,label:'Estrés',low:'Bajo',high:'Muy alto',reverse:true,value:stress,enabled:!busy,onChanged:(v)=>change(()=>stress=v)),
          SizedBox(height:ui.itemGap),
          AppRatingSelector(icon:Icons.accessibility_new_outlined,label:'Fatiga muscular',low:'Mínima',high:'Muy alta',reverse:true,value:soreness,enabled:!busy,onChanged:(v)=>change(()=>soreness=v)),
          if((soreness??0)>=2)ExpansionTile(tilePadding:EdgeInsets.zero,title:const Text('Zonas fatigadas (opcional)'),
            children:[Wrap(spacing:ui.itemGap,runSpacing:ui.itemGap,children:[
              for(final area in AdaptiveRecovery.areas)FilterChip(label:Text(area),selected:areas.contains(area),
                onSelected:busy?null:(v)=>change((){if(v){areas.add(area);}else{areas.remove(area);}})),
            ])]),
          if(error!=null)Text(error!,style:TextStyle(color:AppColors.of(context).error)),
        ]),
        footer:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text('¿Tienes dolor o alguna lesión?',style:AppTypography.bodyMedium),
          Wrap(spacing:ui.itemGap,children:[
            ChoiceChip(label:const Text('No'),selected:pain==false,onSelected:busy?null:(_)=>change(()=>pain=false)),
            ChoiceChip(label:const Text('Sí'),selected:pain==true,onSelected:busy?null:(_)=>change(()=>pain=true)),
          ]),
          if(pain==true)Text('Evita movimientos que provoquen dolor. Busca valoración profesional si es intenso o persistente.',style:AppTypography.bodySmall),
          if(completed!=4)Text('$completed de 4 respuestas',textAlign:TextAlign.center,style:AppTypography.bodySmall),
          SizedBox(height:ui.itemGap),
          FilledButton(onPressed:busy||completed!=4||pain==null?null:save,child:Text(busy?'Guardando…':widget.current==null?'Guardar check-in':'Actualizar check-in')),
        ]),
      ));
  }
}
