import 'package:core/features/cardio/domain/cardio_record.dart';
import 'package:core/features/cardio/application/cardio_history_filter.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/theme/components/app_date_picker.dart';
import 'package:gym_tracker/core/theme/components/app_menu_label.dart';
import 'package:core/core/utils/numeric_input.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:uuid/uuid.dart';

String cardioMachineLabel(CardioMachineType type) => switch (type) {
      CardioMachineType.treadmill => 'Caminadora',
      CardioMachineType.stationaryBike => 'Bicicleta estática',
      CardioMachineType.recumbentBike => 'Bicicleta reclinada',
      CardioMachineType.elliptical => 'Elíptica',
      CardioMachineType.rowingMachine => 'Remo ergómetro',
      CardioMachineType.stairClimber => 'Escaladora',
      CardioMachineType.airBike => 'Bicicleta de aire',
      CardioMachineType.skiErg => 'Ski ergómetro',
      CardioMachineType.armErgometer => 'Ergómetro de brazos',
      CardioMachineType.outdoor => 'Al aire libre',
      CardioMachineType.other => 'Otro equipo o actividad',
    };

String _metricLabel(CardioMetric metric) => switch (metric) {
      CardioMetric.distance => 'Distancia',
      CardioMetric.speed => 'Velocidad',
      CardioMetric.incline => 'Inclinación',
      CardioMetric.resistance => 'Resistencia',
      CardioMetric.power => 'Potencia',
      CardioMetric.cadence => 'Cadencia',
      CardioMetric.steps => 'Pasos',
      CardioMetric.floors => 'Pisos',
      CardioMetric.pace => 'Ritmo',
    };

String _unitLabel(CardioUnit unit) => switch (unit) {
      CardioUnit.meters => 'm',
      CardioUnit.kilometers => 'km',
      CardioUnit.miles => 'mi',
      CardioUnit.kilometersPerHour => 'km/h',
      CardioUnit.milesPerHour => 'mi/h',
      CardioUnit.metersPerSecond => 'm/s',
      CardioUnit.percentGrade => '%',
      CardioUnit.degrees => '°',
      CardioUnit.level => 'nivel',
      CardioUnit.watts => 'W',
      CardioUnit.revolutionsPerMinute => 'rpm',
      CardioUnit.strokesPerMinute => 'paladas/min',
      CardioUnit.stepsPerMinute => 'pasos/min',
      CardioUnit.steps => 'pasos',
      CardioUnit.floors => 'pisos',
      CardioUnit.secondsPerKilometer => 's/km',
      CardioUnit.secondsPerMile => 's/mi',
      CardioUnit.secondsPer500Meters => 's/500 m',
    };

String _duration(int seconds) =>
    '${seconds ~/ 60} min ${seconds % 60} s';

String _number(double value) => value.toString().replaceAll('.', ',');

/// Read-only view reused by the active workout, summary and history.
class CardioRecordTile extends StatelessWidget {
  const CardioRecordTile({super.key, required this.record,this.onEdit,this.onDelete});

  final CardioRecord record;
  final VoidCallback? onEdit,onDelete;

  @override
  Widget build(BuildContext context) {
    final ui = AppUiTokens.of(context);
    final distance = record.recordedDistanceMeters;
    final summaryDistance = record.summaryReadings[CardioMetric.distance];
    return PremiumCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.directions_walk, color: AppColors.of(context).primary),
          SizedBox(width: ui.itemGap),
          Expanded(child: Text(cardioMachineLabel(record.machine.type),
              style: AppTypography.headlineSmall)),
          if(onEdit!=null||onDelete!=null)AppContextMenu<String>(
            tooltip:'Opciones de registro',
            onSelected:(value){if(value=='edit')onEdit?.call();if(value=='delete')onDelete?.call();},
            itemBuilder:(_)=>[
              if(onEdit!=null)const PopupMenuItem(value:'edit',child:AppMenuLabel(icon:Icons.edit_outlined,label:'Editar registro')),
              if(onDelete!=null)const PopupMenuItem(value:'delete',child:AppMenuLabel(icon:Icons.delete_outline,label:'Eliminar registro',destructive:true)),
            ]),
        ]),
        if (record.machine.displayName != null)
          Text(record.machine.displayName!, style: AppTypography.bodyMedium),
        if (record.machine.gymNameSnapshot != null)
          Text(record.machine.gymNameSnapshot!, style: AppTypography.bodySmall),
        SizedBox(height: ui.itemGap),
        Text(_duration(record.recordedDurationSeconds),
            style: AppTypography.bodyMedium),
        if (summaryDistance != null)
          Text('Distancia: ${_number(summaryDistance.value)} ${_unitLabel(summaryDistance.unit)}')
        else if (distance != null)
          Text('Distancia de los tramos: ${_number(distance / 1000)} km'),
        for (final entry in record.summaryReadings.entries)
          if (entry.key != CardioMetric.distance)
            Text('${_metricLabel(entry.key)}: ${_number(entry.value.value)} ${_unitLabel(entry.value.unit)}'),
        if (record.segments.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(record.segments.length == 1 ? '1 tramo registrado' :
              '${record.segments.length} tramos registrados'),
            children: [
              for (final (index, segment) in record.segments.indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Tramo ${index + 1} · ${_duration(segment.durationSeconds)}'),
                  subtitle: segment.readings.isEmpty ? null : Text(
                    segment.readings.entries.map((entry) =>
                      '${_metricLabel(entry.key)}: ${_number(entry.value.value)} ${_unitLabel(entry.value.unit)}'
                    ).join(' · '),
                  ),
                ),
            ],
          ),
      ]),
    );
  }
}

Future<void> removeCardioObservation(BuildContext context,WidgetRef ref,
    WorkoutSession session,CardioRecord record,{bool active=false})async{
  try{
    final epoch=WorkoutOperationGuard.captureStorageEpoch();
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Eliminar registro'),
      content:const Text('Solo se eliminará este registro de cardio.'),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
        TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Eliminar')),
      ],
    ));
    if(confirmed!=true||!context.mounted)return;
    final deleted=active
      ? await ref.read(activeWorkoutProvider.notifier).editCardioRecord(
          sessionId:session.id,storageEpoch:epoch,expected:record,replacement:null)
      : await ref.read(workoutRepositoryProvider).editRecordedCardio(
          session,recordId:record.id,replacement:null,storageEpoch:epoch);
    if(!deleted&&context.mounted)ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content:Text('El registro cambió. Selecciónalo de nuevo.')));
  }catch(_){
    if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content:Text('No se pudo confirmar la eliminación.')));
  }
}

/// There is only one history source. This page never starts an exercise,
/// adds a target, or gives instructions to change equipment settings.
class CardioLogPage extends ConsumerStatefulWidget {
  const CardioLogPage({super.key, this.initialRange});
  final DateTimeRange? initialRange;

  static Future<void> show(BuildContext context, {DateTimeRange? initialRange}) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => CardioLogPage(initialRange: initialRange)),
      );

  @override
  ConsumerState<CardioLogPage> createState() => _CardioLogPageState();
}

class _CardioLogPageState extends ConsumerState<CardioLogPage> {
  CardioMachineType? _type;
  String? _gym, _machine;
  bool _withoutGym = false;
  late DateTimeRange? _dates = widget.initialRange;

  Future<void> _chooseDates(List<WorkoutSession> sessions) async {
    final first = sessions.last.finishedAt.toLocal();
    final today = DateTime.now();
    final start = DateTime(first.year,first.month,first.day);
    final end = DateTime(today.year,today.month,today.day);
    final last = sessions.first.finishedAt.toLocal();
    final latest = last.isAfter(end) ? DateTime(last.year,last.month,last.day) : end;
    final earliest = start.isAfter(latest) ? latest : start;
    final range = await AppDateRangePicker.show(context:context,
      firstDate:earliest,lastDate:latest,
      initialDateRange: _dates != null && !_dates!.start.isBefore(earliest) &&
        !_dates!.end.isAfter(latest) ? _dates : null);
    if(range!=null&&mounted)setState(()=>_dates=range);
  }

  List<Widget> _historySlivers(List<WorkoutSession> sessions,AppUiTokens ui) {
    if(sessions.isEmpty)return const [SliverToBoxAdapter(child: Text('Todavía no hay registros de cardio.'))];
    final gymLabels=<String,String>{};
    final machineLabels=<String,String>{};
    final types=<CardioMachineType>{};
    final profiles=ref.watch(gymProfilesProvider);
    for(final session in sessions){
      for(final record in session.cardioRecords){
        final machine=record.machine;
        types.add(machine.type);
        if(machine.gymId!=null)gymLabels.putIfAbsent(machine.gymId!,()=>
          machine.gymNameSnapshot??profiles.displayGym(machine.gymId!));
        if(machine.machineId!=null && (_gym==null||_gym==machine.gymId) &&
          (_type==null||_type==machine.type)) {
          machineLabels.putIfAbsent(machine.machineId!,()=>
            '${machine.displayName??cardioMachineLabel(machine.type)} · ${machine.gymNameSnapshot??gymLabels[machine.gymId]??"Sin gimnasio registrado"}');
        }
      }
    }
    final gym=_gym;
    final type=_type;
    final machine=_machine;
    // Do not silently broaden a filter when a record is edited/deleted.
    if(type!=null)types.add(type);
    if(gym!=null)gymLabels.putIfAbsent(gym,()=>profiles.displayGym(gym));
    if(machine!=null)machineLabels.putIfAbsent(machine,()=>'Máquina sin registros');
    final filter=CardioHistoryFilter(type:type,gymId:gym,machineId:machine,
      withoutGym:_withoutGym,fromDay:_dates?.start,throughDay:_dates?.end);
    final visible = <(WorkoutSession, List<CardioRecord>)>[];
    for (final session in sessions) {
      final records = filter.recordsIn(session);
      if (records.isNotEmpty) visible.add((session, records));
    }
    return [SliverToBoxAdapter(child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      AppFilterField<CardioMachineType>(
        label:'Tipo de equipo',value:type,
        options:[const DropdownMenuItem(value:null,child:Text('Todos los tipos')),for(final t in CardioMachineType.values.where(types.contains))
          DropdownMenuItem(value:t,child:Text(cardioMachineLabel(t)))],
        onChanged:(v)=>setState((){_type=v;_machine=null;}),
      ),
      SizedBox(height:ui.itemGap),
      AppFilterField<String>(
        label:'Gimnasio',value:gym,
        options:[const DropdownMenuItem(value:null,child:Text('Todos los gimnasios')),for(final entry in gymLabels.entries)
          DropdownMenuItem(value:entry.key,child:Text(entry.value))],
        onChanged:_withoutGym?null:(v)=>setState((){_gym=v;_machine=null;}),
      ),
      SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Sin gimnasio registrado'),
        value:_withoutGym,onChanged:(v)=>setState((){_withoutGym=v;_gym=null;_machine=null;})),
      if(machineLabels.isNotEmpty&&!_withoutGym)...[
        AppFilterField<String>(label:'Máquina registrada',value:machine,
          options:[const DropdownMenuItem(value:null,child:Text('Todas las máquinas')),for(final entry in machineLabels.entries)
            DropdownMenuItem(value:entry.key,child:Text(entry.value,overflow:TextOverflow.ellipsis))],
          onChanged:(v)=>setState(()=>_machine=v)),
        SizedBox(height:ui.itemGap),
      ],
      OutlinedButton.icon(onPressed:()=>_chooseDates(sessions),icon:const Icon(Icons.date_range),
        label:Text(_dates==null?'Todas las fechas de sesión':
          '${MaterialLocalizations.of(context).formatShortDate(_dates!.start)} – ${MaterialLocalizations.of(context).formatShortDate(_dates!.end)}')),
      if(_type!=null||_gym!=null||_machine!=null||_withoutGym||_dates!=null)
        TextButton(onPressed:()=>setState((){_type=null;_gym=null;_machine=null;_withoutGym=false;_dates=null;}),
          child:const Text('Restablecer filtros')),
      SizedBox(height:ui.sectionGap),
      if(visible.isEmpty)const Text('No hay registros con estos filtros.'),
    ])),
      SliverList(delegate: SliverChildBuilderDelegate((context, index) {
        final (session, records) = visible[index];
        return Column(key:ValueKey(session.id),crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(MaterialLocalizations.of(context).formatMediumDate(session.finishedAt.toLocal())),
          if(!session.isCardioOnly)Text(session.routineNameSnapshot,style:AppTypography.bodyMedium),
          for(final record in records)...[
            Text(TimeOfDay.fromDateTime(session.finishedAt.toLocal()).format(context),
              style:AppTypography.bodySmall),
            CardioRecordTile(key:ValueKey('${session.id}/${record.id}'),record:record,
              onEdit:()=>CardioRecordEditor.show(context,historySession:session,historyRecord:record),
              onDelete:()=>removeCardioObservation(context,ref,session,record)),
            SizedBox(height:ui.itemGap),
          ],
          SizedBox(height:ui.sectionGap),
        ]);
      },childCount:visible.length,
        findChildIndexCallback: (key) {
          final index = visible.indexWhere((item) => ValueKey(item.$1.id) == key);
          return index < 0 ? null : index;
        },
      )),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(cardioHistoryProvider);
    final ui = AppUiTokens.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Cardio')),
      body: SafeArea(top:false,child:CustomScrollView(
        slivers:[
          SliverPadding(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),
            sliver:SliverMainAxisGroup(slivers:[
              SliverToBoxAdapter(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                FilledButton.icon(key:const ValueKey('cardio_record_open'),
                  onPressed:()=>CardioRecordEditor.show(context),
                  icon:const Icon(Icons.add),label:const Text('Registrar actividad realizada')),
                SizedBox(height:ui.sectionGap),
                Text('Historial de cardio',style:AppTypography.headlineSmall),
                SizedBox(height:ui.itemGap),
              ])),
              ...history.when(
                loading:()=>const <Widget>[SliverToBoxAdapter(child:Center(child:CircularProgressIndicator()))],
                error:(_,_)=>const <Widget>[SliverToBoxAdapter(child:Text('No se pudo cargar el historial.'))],
                data:(sessions)=>_historySlivers(sessions,ui)),
            ])),
        ],
      )),
    );
  }
}

/// The editor captures observations after they happened, either as a single
/// console summary or multiple manually entered completed segments.
class CardioRecordEditor extends ConsumerStatefulWidget {
  const CardioRecordEditor({super.key, this.session,this.historySession,this.historyRecord})
      : assert(historySession==null||historyRecord!=null),
        assert(historyRecord==null||historySession!=null||session!=null),
        assert(session==null||historySession==null);

  final WorkoutSession? session,historySession;
  final CardioRecord? historyRecord;

  static Future<void> show(BuildContext context, {WorkoutSession? session,
      WorkoutSession? historySession,CardioRecord? historyRecord}) =>
      Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => CardioRecordEditor(session: session,historySession:historySession,historyRecord:historyRecord),
      ));

  @override
  ConsumerState<CardioRecordEditor> createState() => _CardioRecordEditorState();
}

class _CardioRecordEditorState extends ConsumerState<CardioRecordEditor> {
  final _form = GlobalKey<FormState>();
  late final String _recordId;
  final _name = TextEditingController();
  late final _ObservationInput _summary;
  final List<_ObservationInput> _segments = [];
  CardioMachineType? _machine;
  DateTime _finishedAt = DateTime.now();
  bool _dateChanged=false;
  int? _epoch;
  String? _gym, _equipmentId;
  bool _includeSummary = true;
  bool _bySegments = false;
  bool get _editing => widget.historyRecord!=null;
  bool get _canChangeDate => widget.session==null &&
      (widget.historySession==null || (widget.historySession!.isCardioOnly &&
        widget.historySession!.cardioRecords.length==1));
  bool _saving = false;
  String? _error;
  CardioRecord? _pendingRecord;

  @override
  void initState() {
    super.initState();
    final old=widget.historyRecord;
    _recordId=old?.id??const Uuid().v4();
    _summary=_ObservationInput(duration:old?.summaryDurationSeconds,
      readings:old?.summaryReadings??const {});
    if(old!=null){
      _machine=old.machine.type;
      _name.text=old.machine.displayName??'';
      _includeSummary=old.summaryDurationSeconds!=null;
      _bySegments=old.segments.isNotEmpty;
      for(final segment in old.segments){
        _segments.add(_ObservationInput(recordId:segment.id,duration:segment.durationSeconds,
          readings:segment.readings));
      }
      _finishedAt=(widget.historySession??widget.session!).finishedAt.toLocal();
    }else{
      final gym=widget.session?.gymNameSnapshot;
      if(gym!=null)_gym=ref.read(gymProfilesProvider).match(gym);
    }
    try {
      _epoch = WorkoutOperationGuard.captureStorageEpoch();
    } on StateError {
      _error = 'Los datos no están disponibles para guardar.';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _summary.dispose();
    for (final input in _segments) {
      input.dispose();
    }
    super.dispose();
  }

  Future<void> _chooseDate() async {
    final now = DateTime.now();
    final selected = await AppDatePicker.show(
      context: context, initialDate: _finishedAt,
      firstDate: _finishedAt.year<2000?DateTime(_finishedAt.year):DateTime(2000), lastDate: _finishedAt.isAfter(now)?_finishedAt:now,
    );
    if (selected == null || !mounted) return;
    final time = await AppTimePicker.show(
      context: context, initialTime: TimeOfDay.fromDateTime(_finishedAt),
    );
    if (time == null || !mounted) return;
    setState(() {
      _dateChanged=true;
      _finishedAt=DateTime(selected.year, selected.month, selected.day, time.hour, time.minute);
    });
  }

  CardioRecord _makeRecord() {
    final name = _name.text.trim();
    final profiles=ref.read(gymProfilesProvider);
    final gym=_gym;
    CardioMachineSnapshot machine;
    if(_editing){
      machine=widget.historyRecord!.machine;
    }else if(_equipmentId!=null){
      if(gym==null||profiles.match(gym)==null)throw StateError('El gimnasio cambió.');
      final entry=profiles.cardioInventory(gym).where((e)=>e.id==_equipmentId).firstOrNull;
      if(entry==null)throw StateError('El equipo ya no está disponible.');
      machine=entry.snapshot(profiles.displayGym(gym));
    }else{
      if(gym!=null&&profiles.match(gym)==null)throw StateError('El gimnasio cambió.');
      machine=CardioMachineSnapshot(type:_machine!,displayName:name.isEmpty?null:name,
        gymId:gym==null?null:GymProfiles.gymKey(gym),
        gymNameSnapshot:gym==null?null:profiles.displayGym(gym));
    }
    return CardioRecord(
      id: _recordId,
      machine: machine,
      summaryDurationSeconds: _includeSummary ? _summary.durationSeconds : null,
      summaryReadings: _includeSummary ? _summary.readings() : const {},
      segments: _bySegments
        ? _segments.map((input) => CardioSegmentRecord(
            id: input.id, durationSeconds: input.durationSeconds,
            readings: input.readings(),
          )).toList(growable: false)
        : const [],
    );
  }

  Future<void> _save() async {
    if (_saving || _epoch == null) return;
    if (_pendingRecord == null && !_form.currentState!.validate()) return;
    if (_machine == null) {
      setState(() => _error = 'Selecciona el equipo o actividad.');
      return;
    }
    if (!_includeSummary&&!_bySegments) {
      setState(()=>_error='Registra un resumen o al menos un tramo.');
      return;
    }
    if (_bySegments && _segments.isEmpty) {
      setState(() => _error = 'Añade al menos un tramo registrado.');
      return;
    }
    if (_canChangeDate && _finishedAt.isAfter(DateTime.now())) {
      setState(() => _error = 'La actividad todavía no ha terminado.');
      return;
    }
    try {
      final record = _pendingRecord ?? _makeRecord();
      setState(() { _saving = true; _error = null; });
      // Retain the exact payload on an ambiguous write/flush failure.
      _pendingRecord = record;
      WorkoutOperationGuard.requireStorageEpoch(_epoch!);
      final session = widget.session;
      if (_editing&&session!=null){
        final saved=await ref.read(activeWorkoutProvider.notifier).editCardioRecord(
          sessionId:session.id,storageEpoch:_epoch!,expected:widget.historyRecord!,replacement:record);
        if(!saved)throw StateError('El registro cambió.');
      }else if (_editing){
        final saved=await ref.read(workoutRepositoryProvider).editRecordedCardio(
          widget.historySession!,recordId:record.id,replacement:record,
          finishedAt:_canChangeDate&&_dateChanged?_finishedAt:null,storageEpoch:_epoch!);
        if(!saved)throw StateError('El registro cambió.');
      }else if (session != null) {
        final saved = await ref.read(activeWorkoutProvider.notifier).addCardioRecord(
          sessionId: session.id, storageEpoch: _epoch!, record: record,
        );
        if (!saved) throw StateError('La sesión cambió.');
      } else {
        await ref.read(workoutRepositoryProvider).saveStandaloneCardio(
          record, finishedAt: _finishedAt, storageEpoch: _epoch!,
        );
      }
      if (!mounted) return;
      setState(() => _saving = false);
      Navigator.of(context).pop();
    } on ArgumentError {
      if (mounted) setState(() { _saving = false; _pendingRecord = null;
        _error = 'Revisa los datos y sus unidades.'; });
    } catch (_) {
      if (mounted) setState(() { _saving = false;
        _error = _pendingRecord==null?'El equipo o los datos cambiaron. Revisa la selección.':
          'No se confirmó el guardado. Puedes reintentar el mismo registro.'; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = AppUiTokens.of(context);
    final locked = _saving || _pendingRecord != null || _epoch == null;
    final profiles=ref.watch(gymProfilesProvider);
    final gym=_gym;
    final gymAvailable=gym!=null&&profiles.names.contains(gym);
    final equipment=gym==null||!gymAvailable?<CardioEquipment>[]:profiles.cardioInventory(gym);
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: Text(_editing?'Editar registro':'Registrar cardio')),
        body: SafeArea(
          top: false,
          child: Form(
            key: _form,
            child: ListView(
              padding: SecondaryScreenInsets.scrollPadding(context, ui.pageInsets()),
              children: [
                if (widget.session != null)
                  Text('Sesión · ${widget.session!.routineNameSnapshot}\nEl registro se guardará con esta sesión.',
                      style: AppTypography.bodyMedium)
                else if(_canChangeDate)
                  OutlinedButton.icon(
                    onPressed: locked ? null : _chooseDate,
                    icon: const Icon(Icons.event_outlined),
                    label: Text('Finalizó · ${MaterialLocalizations.of(context).formatMediumDate(_finishedAt)} · ${TimeOfDay.fromDateTime(_finishedAt).format(context)}'),
                  ),
                SizedBox(height: ui.itemGap),
                if(!_editing)...[
                  if(profiles.names.isNotEmpty||gym!=null)...[
                    AppFilterField<String>(
                      label:'Gimnasio (opcional)',value:gymAvailable?gym:null,
                      options:[const DropdownMenuItem(value:null,child:Text('Sin gimnasio registrado')),for(final name in profiles.names)
                        DropdownMenuItem(value:name,child:Text(profiles.displayGym(name)))],
                      onChanged:locked?null:(v)=>setState((){if(_equipmentId!=null)_name.clear();_gym=v;_equipmentId=null;}),
                    ),
                    SizedBox(height:ui.itemGap),
                  ],
                  if(gymAvailable&&(equipment.isNotEmpty||_equipmentId!=null))...[
                    AppFilterField<String>(label:'Máquina registrada (opcional)',
                      value:equipment.any((e)=>e.id==_equipmentId)?_equipmentId:null,
                      options:[const DropdownMenuItem(value:null,child:Text('Sin máquina registrada')),for(final item in equipment)
                        DropdownMenuItem(value:item.id,child:Text(item.displayName))],
                      onChanged:locked?null:(v)=>setState((){
                        if(v==null&&_equipmentId!=null)_name.clear();
                        _equipmentId=v;
                        final item=equipment.where((e)=>e.id==v).firstOrNull;
                        if(item!=null){_machine=item.type;_name.text=item.displayName;}
                      })),
                    SizedBox(height:ui.itemGap),
                  ],
                ],
                AppFilterField<CardioMachineType>(
                  label: 'Equipo o actividad',
                  value: _machine,
                  options: [
                    for (final type in CardioMachineType.values)
                      DropdownMenuItem(value: type, child: Text(cardioMachineLabel(type))),
                  ],
                  onChanged: locked || _editing || _equipmentId!=null ? null : (value) => setState(() => _machine = value),
                ),
                SizedBox(height: ui.itemGap),
                TextFormField(
                  controller: _name, enabled: !locked&&!_editing&&_equipmentId==null,
                  decoration: const InputDecoration(labelText: 'Nombre o modelo (opcional)'),
                ),
                SizedBox(height: ui.itemGap),
                SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Resumen de consola'),
                  value:_includeSummary,onChanged:locked?null:(v)=>setState(()=>_includeSummary=v)),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tramos registrados'),
                  subtitle: const Text('Si tu actividad ya realizada tuvo distintos ajustes.'),
                  value: _bySegments,
                  onChanged: locked ? null : (value) => setState(() {
                    _bySegments = value;
                    if (value && _segments.isEmpty) _segments.add(_ObservationInput());
                  }),
                ),
                if (_machine != null) ...[
                  SizedBox(height: ui.itemGap),
                  if (_includeSummary)
                    _ObservationFields(
                      key: ValueKey(_summary.id),
                      input: _summary, machine: _machine!, locked: locked,
                    ),
                  if (_bySegments) ...[
                    for (final (index, input) in _segments.indexed) ...[
                      Row(children: [
                        Expanded(child: Text('Tramo ${index + 1}', style: AppTypography.headlineSmall)),
                        IconButton(
                          tooltip: 'Quitar tramo',
                          onPressed: locked ? null : () {
                            setState(() => _segments.remove(input));
                            WidgetsBinding.instance.addPostFrameCallback((_) => input.dispose());
                          },
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                      ]),
                      _ObservationFields(
                        key: ValueKey(input.id),
                        input: input, machine: _machine!, locked: locked,
                      ),
                      SizedBox(height: ui.itemGap),
                    ],
                    OutlinedButton.icon(
                      onPressed: locked ? null : () => setState(() => _segments.add(_ObservationInput())),
                      icon: const Icon(Icons.add),
                      label: const Text('Añadir tramo registrado'),
                    ),
                  ],
                ],
                if (_error != null) ...[
                  SizedBox(height: ui.itemGap),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                SizedBox(height: ui.sectionGap),
                FilledButton(
                  key: const ValueKey('cardio_record_save'),
                  onPressed: _saving || _epoch == null ? null : _save,
                  child: Text(_saving ? 'Guardando…' : _pendingRecord == null ? 'Guardar registro' : 'Reintentar guardado'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ObservationInput {
  final String id;
  _ObservationInput({String? recordId,int? duration,
      Map<CardioMetric,CardioReading> readings=const {}})
      : id=recordId??const Uuid().v4(){
    if(duration!=null){minutes.text=(duration~/60).toString();seconds.text=(duration%60).toString();}
    for(final entry in readings.entries){
      fields[entry.key]=_ReadingInput(entry.value.unit,initial:entry.value.value);
    }
  }
  final minutes = TextEditingController();
  final seconds = TextEditingController();
  final Map<CardioMetric, _ReadingInput> fields = {};

  int get durationSeconds {
    int parse(String raw) {
      if (raw.trim().isEmpty) return 0;
      final value = NumericInput.parseInteger(raw);
      if (value == null || value < 0) throw ArgumentError('Invalid duration');
      return value;
    }
    final m = parse(minutes.text);
    final s = parse(seconds.text);
    if (s >= 60 || m > 35791394 || m * 60 + s <= 0) {
      throw ArgumentError('Invalid duration');
    }
    return m * 60 + s;
  }

  Map<CardioMetric, CardioReading> readings() {
    final result = <CardioMetric, CardioReading>{};
    for (final entry in fields.entries) {
      if (entry.value.value.text.trim().isEmpty) continue;
      final value = entry.value.parse(entry.key);
      if (value == null) throw ArgumentError('Invalid reading');
      result[entry.key] = CardioReading(unit: entry.value.unit, value: value);
    }
    return result;
  }

  void dispose() {
    minutes.dispose();
    seconds.dispose();
    for (final field in fields.values) {
      field.value.dispose();
    }
  }
}

class _ReadingInput {
  _ReadingInput(this.unit,{double? initial}):_initial=initial,_initialUnit=unit {
    if(initial!=null)value.text=initial.toString();
  }
  CardioUnit unit;
  final double? _initial;
  final CardioUnit _initialUnit;
  final value = TextEditingController();

  double? parse(CardioMetric metric) {
    final text = value.text.trim();
    if(_initial!=null&&unit==_initialUnit&&text==_initial.toString())return _initial;
    if (metric == CardioMetric.incline && text.startsWith('-')) {
      final magnitude = NumericInput.parseDecimal(text.substring(1));
      return magnitude == null ? null : -magnitude;
    }
    return NumericInput.parseDecimal(text);
  }
}

class _ObservationFields extends StatefulWidget {
  const _ObservationFields({
    super.key, required this.input, required this.machine, required this.locked,
  });

  final _ObservationInput input;
  final CardioMachineType machine;
  final bool locked;

  @override
  State<_ObservationFields> createState() => _ObservationFieldsState();
}

class _ObservationFieldsState extends State<_ObservationFields> {

  String? _validateDuration(String? raw, {required bool seconds}) {
    final text = (raw ?? '').trim();
    if (text.isNotEmpty) {
      final value = NumericInput.parseInteger(text);
      if (value == null || (seconds && value >= 60)) return 'Número no válido';
    }
    try {
      widget.input.durationSeconds;
    } on ArgumentError {
      return 'Indica una duración válida';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ui = AppUiTokens.of(context);
    final input = widget.input;
    final available = [
      ...widget.machine.commonMetrics,
      ...CardioMetric.values.where((metric) => !widget.machine.commonMetrics.contains(metric)),
    ].where((metric) => !input.fields.containsKey(metric)).toList();
    return PremiumCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Duración registrada', style: AppTypography.bodyMedium),
        SizedBox(height: ui.itemGap),
        TextFormField(
          controller: input.minutes, enabled: !widget.locked,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Minutos'),
          validator: (raw) => _validateDuration(raw, seconds: false),
        ),
        SizedBox(height: ui.itemGap),
        TextFormField(
          controller: input.seconds, enabled: !widget.locked,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Segundos (0–59)'),
          validator: (raw) => _validateDuration(raw, seconds: true),
        ),
        for (final entry in input.fields.entries) ...[
          SizedBox(height: ui.itemGap),
          Row(children: [
            Expanded(child: Text(_metricLabel(entry.key), style: AppTypography.bodyMedium)),
            IconButton(
              tooltip: 'Quitar ${_metricLabel(entry.key)}',
              onPressed: widget.locked ? null : () {
                final removed = input.fields.remove(entry.key);
                setState(() {});
                WidgetsBinding.instance.addPostFrameCallback((_) => removed?.value.dispose());
              },
              icon: const Icon(Icons.remove_circle_outline),
            ),
          ]),
          AppFilterField<CardioUnit>(
            label: 'Unidad',
            value: entry.value.unit,
            options: [
              for (final unit in entry.key.allowedUnits)
                DropdownMenuItem(value: unit, child: Text(_unitLabel(unit))),
            ],
            onChanged: widget.locked ? null : (unit) {
              if (unit != null) setState(() => entry.value.unit = unit);
            },
          ),
          SizedBox(height: ui.itemGap),
          TextFormField(
            key: ValueKey(entry.key.name),
            controller: entry.value.value, enabled: !widget.locked,
            keyboardType: TextInputType.numberWithOptions(
              decimal: true, signed: entry.key == CardioMetric.incline,
            ),
            decoration: InputDecoration(labelText: '${_metricLabel(entry.key)} registrada'),
            validator: (raw) {
              if ((raw ?? '').trim().isEmpty) return null;
              final value = entry.value.parse(entry.key);
              if (value == null) return 'Número no válido';
              try {
                CardioReading(unit: entry.value.unit, value: value);
              } on ArgumentError {
                return 'Valor no válido';
              }
              return null;
            },
          ),
        ],
        if (available.isNotEmpty) ...[
          SizedBox(height: ui.itemGap),
          AppFilterField<CardioMetric>(
            label: 'Añadir lectura opcional',
            value: null,
            options: [
              for (final metric in available)
                DropdownMenuItem(value: metric, child: Text(_metricLabel(metric))),
            ],
            onChanged: widget.locked ? null : (metric) {
              if (metric == null || input.fields.containsKey(metric)) return;
              setState(() {
                input.fields[metric] = _ReadingInput(metric.allowedUnits.first);
              });
            },
          ),
        ],
      ]),
    );
  }
}
