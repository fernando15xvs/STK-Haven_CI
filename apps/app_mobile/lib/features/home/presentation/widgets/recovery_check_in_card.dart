import 'package:gym_tracker/core/theme/components/app_summary_controls.dart';
import 'package:gym_tracker/core/theme/components/app_rating_selector.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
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
import '../../data/recovery_note_repository.dart';
import 'recovery_private_note.dart';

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
    final saved = ref.watch(recoveryProvider);
    final checkIn = saved != null && SleepDiary.dayKey(saved.date) == SleepDiary.dayKey(DateTime.now()) ? saved : null;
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
      decorativeBorder: true,
      borderColor: checkIn != null && checkIn.status != RecoveryStatus.ready
          ? _statusColor(context, checkIn).withValues(alpha: 0.32) : null,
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
      RecoveryStatus.ready => AppColors.of(context).primary,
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
      RecoveryStatus.ready => AppColors.of(context).primary,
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
          Icon(Icons.favorite_border_rounded, size: 24, color: AppColors.of(context).primary),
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
                Text('${recoveryDisplayLabel(checkIn.status)} · ${checkIn.score}/100',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.of(context).textSecondary,
                    )),
                if(checkIn.privateNoteId!=null) RecoveryPrivateNote(id:checkIn.privateNoteId!,compact:true),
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
                    recoveryDisplayLabel(checkIn.status),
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
        if(checkIn.privateNoteId!=null) RecoveryPrivateNote(id:checkIn.privateNoteId!,compact:true),
        if (!compact && visibleTrends.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          const AppDecorativeDivider(),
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

/// A subjective score is not clearance for exercise.
String recoveryDisplayLabel(RecoveryStatus status) => switch (status) {
  RecoveryStatus.ready => 'Recuperación favorable',
  RecoveryStatus.moderate => 'Recuperación moderada',
  RecoveryStatus.low => 'Recuperación baja',
};

/// Single editor used for today's and historical check-ins. The rating is
/// persisted only with the recovery record; legacy standalone ratings can
/// prefill the field but are not written back to the sleep diary.
Future<void> showRecoveryCheckInSheet(BuildContext context,DateTime date,{RecoveryCheckIn? current,bool edit=false}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final owner = RecoveryNoteRepository.scope;
  final storage = container.read(recoveryProvider.notifier).storageIdentity;
  var record = current != null && SleepDiary.dayKey(current.date) == SleepDiary.dayKey(date)
      ? current : null;
  var editing = edit || record == null;
  while (context.mounted && owner == RecoveryNoteRepository.scope &&
      container.read(recoveryProvider.notifier).matchesStorage(storage)) {
    if (editing) {
      final result = await BottomActionSheet.open<String>(context: context,
        builder: (_) => _CheckInEditor(date: date, current: record, edit: true, owner: owner, storage: storage));
      if (!context.mounted || owner != RecoveryNoteRepository.scope ||
          !container.read(recoveryProvider.notifier).matchesStorage(storage)) return;
      if (result == 'saved') {
        record = container.read(recoveryProvider.notifier).recent(limit: null)
          .where((entry) => SleepDiary.dayKey(entry.date) == SleepDiary.dayKey(date)).firstOrNull;
      } else if (result != 'cancel' || record == null) {
        return;
      }
      if (record == null) return;
      editing = false;
    } else {
      final result = await BottomActionSheet.open<String>(context: context, readOnly: true,
        builder: (ctx) => _RecoveryReadOnlySheet(record: record!, owner: owner, storage: storage));
      if (!context.mounted || owner != RecoveryNoteRepository.scope ||
          !container.read(recoveryProvider.notifier).matchesStorage(storage)) return;
      if (result == 'history') {
        await Navigator.of(context).push<void>(MaterialPageRoute<void>(
          builder: (_) => const RecoveryHistoryPage()));
        return;
      }
      if (result != 'edit') return;
      record = container.read(recoveryProvider.notifier).recent(limit:null)
        .where((entry)=>SleepDiary.dayKey(entry.date)==SleepDiary.dayKey(date)).firstOrNull;
      if (record == null) return;
      editing = true;
    }
  }
}

class _RecoveryReadOnlySheet extends ConsumerWidget {
  const _RecoveryReadOnlySheet({required this.record, required this.owner, required this.storage});
  final RecoveryCheckIn record;
  final String owner;
  final Object? storage;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scope = ref.watch(recoveryNoteScopeProvider).asData?.value;
    ref.watch(recoveryProvider);
    if ((scope != null && scope != owner) || owner != RecoveryNoteRepository.scope ||
        !ref.read(recoveryProvider.notifier).matchesStorage(storage)) {
      return const AppSheetFrame(title: 'Recuperación', onClose: null, showCloseButton: false,
        content: Text('La cuenta cambió. Cierra y vuelve a abrir el registro.'));
    }
    final latest = ref.read(recoveryProvider.notifier).recent(limit:null)
        .where((entry)=>SleepDiary.dayKey(entry.date)==SleepDiary.dayKey(record.date)).firstOrNull;
    if (latest == null) {
      return const AppSheetFrame(title:'Recuperación',onClose:null,showCloseButton:false,
        content:Text('El registro ya no está disponible.'));
    }
    return _RecoveryRecordSummary(record: latest,
      onEdit: () => Navigator.pop(context, 'edit'),
      onHistory: () => Navigator.pop(context, 'history'));
  }
}
class _CheckInEditor extends ConsumerStatefulWidget {
  const _CheckInEditor({required this.date,required this.owner,required this.storage,this.current,this.edit=false});
  final DateTime date;
  final RecoveryCheckIn? current;
  final bool edit;
  final String owner;
  final Object? storage;
  @override
  ConsumerState<_CheckInEditor> createState()=>_CheckInEditorState();
}
class _CheckInEditorState extends ConsumerState<_CheckInEditor>{
  late final Object? storage;
  late final String owner;
  RecoveryCheckIn? _record;
  late bool editing;
  late final bool openedToday;
  int noteGeneration=0;
  late int? energy,sleep,stress,soreness;
  bool? pain;
  late Set<String> areas;
  final note=TextEditingController();
  int step=0;
  bool busy=false,dirty=false,closing=false,noteDirty=false,noteLoading=false,noteUnavailable=false,sessionChanged=false;
  String? error;
  bool get firstComplete=>energy!=null&&sleep!=null;
  bool get secondComplete=>stress!=null&&soreness!=null;
  bool get canSave=>firstComplete&&secondComplete&&pain!=null&&!busy&&!closing&&!sessionChanged&&!noteLoading;
  @override
  void initState(){
    super.initState();
    storage=widget.storage;
    owner=widget.owner;
    openedToday = SleepDiary.dayKey(widget.date)==SleepDiary.dayKey(DateTime.now());
    _record = widget.current != null && SleepDiary.dayKey(widget.current!.date)==SleepDiary.dayKey(widget.date)
      ? widget.current : null;
    editing = _record == null || widget.edit;
    _resetDraft();
    if(editing && _record?.privateNoteId!=null)loadNote();
  }
  void _resetDraft() {
    final current=_record;
    energy=current?.energy;stress=current?.stress;soreness=current?.soreness;
    sleep=current?.sleep??ref.read(sleepDiaryProvider).qualityFor(widget.date);
    pain=current?.painReported;areas={...?current?.fatiguedAreas};
    noteGeneration++;note.clear();step=0;dirty=false;noteDirty=false;noteUnavailable=false;noteLoading=false;error=null;
  }
  @override
  void dispose(){note.dispose();super.dispose();}
  Future<void> loadNote() async {
    final id=_record?.privateNoteId;
    final generation=++noteGeneration;
    if(id==null)return;
    setState((){noteLoading=true;noteUnavailable=false;});
    try {
      final text=await ref.read(recoveryNoteRepositoryProvider).read(id,owner);
      if(!mounted||sessionChanged||owner!=RecoveryNoteRepository.scope||generation!=noteGeneration||!editing)return;
      setState((){note.text=text??'';noteUnavailable=text==null;noteLoading=false;});
    }catch(_){if(mounted&&generation==noteGeneration&&editing)setState((){noteLoading=false;noteUnavailable=true;});}
  }
  void change(VoidCallback update){if(!busy&&!sessionChanged)setState((){update();dirty=true;error=null;});}
  void go(int target) {
    if(busy||sessionChanged)return;
    FocusScope.of(context).unfocus();
    setState((){step=target;error=null;});
  }
  Future<void> close()async{
    if(busy||closing)return;
    closing=true;
    final discard=!dirty||await showDialog<bool>(context:context,builder:(dialog)=>AlertDialog(
      title:const Text('¿Descartar cambios?'),content:const Text('Tu check-in guardado no cambiará.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('Seguir editando')),
        FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const Text('Descartar'))]))==true;
    closing=false;
    if(mounted&&discard){
      FocusScope.of(context).unfocus();
      Navigator.pop(context, _record != null && !sessionChanged ? 'cancel' : null);
    }
  }
  Future<void> save()async{
    if(!canSave || (_record!=null && !dirty))return;
    if(openedToday && SleepDiary.dayKey(widget.date)!=SleepDiary.dayKey(DateTime.now())){
      setState(()=>error='Cambió el día. Cierra y vuelve a abrir el check-in.');return;
    }
    FocusScope.of(context).unfocus();
    setState((){busy=true;error=null;});
    final repo=ref.read(recoveryNoteRepositoryProvider);
    final prior=_record?.privateNoteId;
    final replace=noteDirty&&!noteUnavailable;
    String? created;
    bool committed=false;
    try{
      if(owner!=RecoveryNoteRepository.scope)throw StateError('La cuenta cambió.');
      if(replace&&note.text.trim().isNotEmpty)created=await repo.create(note.text,owner);
      if(!mounted||owner!=RecoveryNoteRepository.scope)throw StateError('La cuenta cambió.');
      await ref.read(recoveryProvider.notifier).save(date:widget.date,expectedStorage:storage,
        energy:energy!,sleep:sleep!,stress:stress!,soreness:soreness!,
        fatiguedAreas:soreness!>=2?areas.toList():const [],painReported:pain!,
        replacePrivateNote:replace,privateNoteId:created);
      committed=true;
      if(replace&&prior!=null){
        try{await repo.delete(prior,owner);}
        catch(_){
          if(mounted)ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
            content:Text('Check-in guardado. No se pudo limpiar la versión anterior de la nota.')));
        }
      }
      if(!mounted)return;
      if(owner!=RecoveryNoteRepository.scope || sessionChanged){
        setState((){busy=false;sessionChanged=true;note.clear();});return;
      }
      final saved = ref.read(recoveryProvider.notifier).recent(limit:null).where((e)=>
        SleepDiary.dayKey(e.date)==SleepDiary.dayKey(widget.date)).firstOrNull;
      if(saved==null){Navigator.pop(context);return;}
      Navigator.pop(context, 'saved');
    }catch(_){
      if(!committed&&created!=null){
        try{await repo.delete(created,owner);}catch(_){/* Unlinked protected text is never displayed. */}
      }
      if(mounted)setState((){busy=false;error='No se pudo guardar. Comprueba tu sesión e inténtalo otra vez.';});
    }
  }
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    ref.listen(recoveryNoteScopeProvider,(_,next){
      final value=next.asData?.value;
      if(value!=null&&value!=owner&&!sessionChanged&&mounted){
        setState((){sessionChanged=true;note.clear();noteLoading=false;error='La cuenta cambió. Cierra y vuelve a abrir el check-in.';});
      }
    });
    if(sessionChanged || owner!=RecoveryNoteRepository.scope ||
        !ref.read(recoveryProvider.notifier).matchesStorage(storage)){
      return PopScope(canPop: false, child: AppSheetFrame(title:'Check-in diario',onClose:null,showCloseButton:false,
        content:const Text('La cuenta cambió. Cierra y vuelve a abrir el check-in.'),
        footer: TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Cerrar'))));
    }
    final enabled=!busy&&!sessionChanged;
    final finalStep=step==2;
    return PopScope(canPop:false,
      child:AppSheetFrame(title:'Check-in diario',onClose:null,showCloseButton:false,
        headerAction:step == 0 ? null : IconButton(tooltip:'Paso anterior', onPressed:enabled?()=>go(step-1):null,
          icon:const Icon(Icons.arrow_back)),
        maxHeightFraction:.80,
        scrollKey:ValueKey('recovery_check_in_body_$step'),
        content:Column(key:ValueKey(step),mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text('${AppDateText.medium(widget.date)} · Paso ${step+1} de 3',style:AppTypography.bodySmall),
          SizedBox(height:ui.itemGap/2),
          Semantics(label:'Paso ${step+1} de 3',child:LinearProgressIndicator(value:(step+1)/3,minHeight:6,borderRadius:BorderRadius.circular(AppRadius.full))),
          SizedBox(height:ui.itemGap),
          if(step==0)...[
            AppRatingSelector(icon:Icons.bolt_outlined,label:'Energía',low:'Muy baja',high:'Excelente',value:energy,enabled:enabled,onChanged:(v)=>change(()=>energy=v)),
            SizedBox(height:ui.itemGap),
            AppRatingSelector(icon:Icons.bedtime_outlined,label:'Calidad del sueño',low:'Poco reparador',high:'Muy reparador',value:sleep,enabled:enabled,onChanged:(v)=>change(()=>sleep=v)),
          ],
          if(step==1)...[
            AppRatingSelector(icon:Icons.psychology_alt_outlined,label:'Estrés',low:'Bajo',high:'Muy alto',reverse:true,value:stress,enabled:enabled,onChanged:(v)=>change(()=>stress=v)),
            SizedBox(height:ui.itemGap),
            AppRatingSelector(icon:Icons.accessibility_new_outlined,label:'Fatiga muscular',low:'Mínima',high:'Muy alta',reverse:true,value:soreness,enabled:enabled,onChanged:(v)=>change(()=>soreness=v)),
            if((soreness??0)>=2)ExpansionTile(tilePadding:EdgeInsets.zero,title:const Text('Zonas fatigadas (opcional)'),
              children:[Wrap(spacing:ui.itemGap,runSpacing:ui.itemGap,children:[
                for(final area in AdaptiveRecovery.areas)FilterChip(label:Text(area),selected:areas.contains(area),
                  onSelected:!enabled?null:(v)=>change((){if(v){areas.add(area);}else{areas.remove(area);}})),
              ])]),
          ],
          if(finalStep)...[
            Text('¿Tienes dolor o alguna lesión?',style:AppTypography.bodyMedium),
            SizedBox(height:ui.itemGap/2),
            Wrap(spacing:ui.itemGap,children:[
              ChoiceChip(label:const Text('No'),selected:pain==false,onSelected:!enabled?null:(_)=>change(()=>pain=false)),
              ChoiceChip(label:const Text('Sí'),selected:pain==true,onSelected:!enabled?null:(_)=>change(()=>pain=true)),
            ]),
            if(pain==true)Padding(padding:EdgeInsets.only(top:ui.itemGap/2),
              child:Text('Evita movimientos que provoquen dolor. Busca valoración profesional si es intenso o persistente.',style:AppTypography.bodySmall)),
            SizedBox(height:ui.itemGap),
            if(noteLoading)const LinearProgressIndicator()
            else if(noteUnavailable)...[
              const Text('La nota anterior no está disponible en esta cuenta o dispositivo. Se conservará su vínculo.'),
              TextButton(onPressed:enabled?loadNote:null,child:const Text('Reintentar lectura')),
            ]else...[
              TextField(controller:note,enabled:enabled,maxLength:RecoveryNoteRepository.maxLength,
                minLines:2,maxLines:4,decoration:const InputDecoration(
                  labelText:'Nota privada (opcional)',hintText:'¿Algo que quieras registrar?',prefixIcon:Icon(Icons.lock_outline)),
                onChanged:(_)=>change(()=>noteDirty=true)),
              Text('Solo en este dispositivo. No se comparte con Coach ni se incluye el texto en respaldos.',style:AppTypography.bodySmall),
            ],
          ],
          if(error!=null)Padding(padding:EdgeInsets.only(top:ui.itemGap),child:Text(error!,style:TextStyle(color:AppColors.of(context).error))),
        ]),
        footer:Row(children:[
          Expanded(child:OutlinedButton(onPressed:busy?null:close,
            child:const Text('Cancelar'))),
          SizedBox(width:ui.itemGap),
          Expanded(child:FilledButton(
            onPressed:!enabled?null:finalStep?(canSave&&(_record==null||dirty)?save:null):
              (step==0?firstComplete:secondComplete)?()=>go(step+1):null,
            child:Text(busy?'Guardando…':finalStep?(_record==null?'Guardar':'Actualizar'):'Siguiente'))),
        ]),
      ));
  }
}


/// Read-only persisted record; no writes from viewing the summary.
class _RecoveryRecordSummary extends StatelessWidget {
  const _RecoveryRecordSummary({required this.record,required this.onEdit,required this.onHistory});
  final RecoveryCheckIn record;
  final VoidCallback onEdit,onHistory;
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    final today=SleepDiary.dayKey(record.date)==SleepDiary.dayKey(DateTime.now());
    final metrics=[(Icons.bolt_outlined,'Energía',record.energy),
      (Icons.bedtime_outlined,'Calidad del sueño',record.sleep),
      (Icons.psychology_alt_outlined,'Estrés',record.stress),
      (Icons.accessibility_new_outlined,'Fatiga muscular',record.soreness)];
    return AppSheetFrame(title:today?'Recuperación de hoy':'Check-in registrado',
      onClose:null,showCloseButton:false,maxHeightFraction:.88,
      scrollKey:const ValueKey('recovery_summary_body'),
      content:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
        Text('${today?'Hoy · ':''}${AppDateText.medium(record.date)}',style:AppTypography.bodySmall.copyWith(color:colors.textSecondary)),
        SizedBox(height:ui.itemGap),
        LayoutBuilder(builder: (context, limits) {
          final ring = SizedBox(width:88,height:88,child:Stack(alignment:Alignment.center,children:[
            SizedBox.expand(child:CircularProgressIndicator(value:record.score/100,strokeWidth:6,
              color:colors.primary,backgroundColor:colors.surfaceBorder,
              semanticsLabel:'Resultado orientativo',semanticsValue:'${record.score} de 100')),
            FittedBox(fit:BoxFit.scaleDown,child:Column(mainAxisSize:MainAxisSize.min,children:[
              Text('${record.score}',style:AppTypography.headlineLarge),
              Text('de 100',style:AppTypography.bodySmall),
            ])),
          ]));
          final compact = limits.maxWidth >= 300 && MediaQuery.textScalerOf(context).scale(14) <= 18;
          final details = Column(mainAxisSize:MainAxisSize.min,
            crossAxisAlignment:compact?CrossAxisAlignment.start:CrossAxisAlignment.center,children:[
              Text(recoveryDisplayLabel(record.status),textAlign:compact?TextAlign.start:TextAlign.center,style:AppTypography.headlineMedium),
              Text('Check-in registrado',style:AppTypography.bodySmall.copyWith(color:colors.primary)),
            ]);
          return compact ? Row(children:[ring,SizedBox(width:ui.itemGap),Expanded(child:details)])
            : Column(children:[ring,SizedBox(height:ui.itemGap/2),details]);
        }),
        SizedBox(height:ui.itemGap),
        const AppDecorativeDivider(),
        Text('Tus respuestas',style:AppTypography.headlineSmall),
        SizedBox(height:ui.itemGap),
        LayoutBuilder(builder:(context,limits){
          final two=limits.maxWidth>=280&&MediaQuery.textScalerOf(context).scale(14)<=18;
          final width=two?(limits.maxWidth-ui.itemGap)/2:limits.maxWidth;
          return Wrap(spacing:ui.itemGap,runSpacing:ui.itemGap,children:[
            for(final (icon,label,value) in metrics)SizedBox(width:width,child:PremiumCard(
              padding:ui.compactCardInsets,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                Row(children:[Icon(icon,color:colors.primary,size:18),const SizedBox(width:AppSpacing.xs),
                  Expanded(child:Text(label,style:AppTypography.bodySmall))]),
                const SizedBox(height:AppSpacing.xs),
                Text('$value/5',key:ValueKey('recovery_summary_$label'),style:AppTypography.headlineMedium),
                Row(children:[for(var i=1;i<=5;i++)Expanded(child:Padding(
                  padding:EdgeInsets.only(right:i==5?0:AppSpacing.xxs),
                  child:Container(height:4,decoration:BoxDecoration(
                    color:i<=value?colors.primary:colors.surfaceBorder,borderRadius:AppRadius.sm_))))]),
              ]))),
          ]);
        }),
        SizedBox(height:ui.itemGap),
        Text('Dolor o lesión: ${record.painReported?'Sí':'No'}',style:AppTypography.bodyMedium),
        Text('Zonas fatigadas: ${record.fatiguedAreas.isEmpty?'Sin indicar':record.fatiguedAreas.join(' · ')}',style:AppTypography.bodySmall),
        if(record.privateNoteId!=null)RecoveryPrivateNote(id:record.privateNoteId!,expandable:true),
        SizedBox(height:ui.itemGap),
        PremiumCard(padding:ui.compactCardInsets,child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Sobre tu recuperación',style:AppTypography.headlineSmall),
          const Text('Resultado orientativo basado en tus respuestas. No determina si es seguro entrenar. Respeta tus necesidades de descanso.'),
          if(record.painReported)Text('Si el dolor es intenso o persiste, busca valoración profesional.',style:AppTypography.bodySmall.copyWith(color:colors.warning)),
        ])),
      ]),footer:AppSummaryActions(onEdit:onEdit,onHistory:onHistory));
  }
}

