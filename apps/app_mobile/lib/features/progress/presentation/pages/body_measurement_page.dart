import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/core/theme/components/app_menu_label.dart';
import 'package:gym_tracker/core/theme/components/app_date_picker.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:core/core/utils/numeric_input.dart';
import 'package:gym_tracker/core/layout/keyboard_field_navigation.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import '../widgets/body_measurement_silhouette.dart';
import '../widgets/body_measurement_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/theme/app_colors.dart';
import 'package:core/core/utils/weight_converter.dart';
import 'package:core/domain/models/body_measurement.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/progress/application/body_measurement_provider.dart';
import 'package:core/features/progress/domain/measurement_progress.dart';

class BodyMeasurementPage extends ConsumerStatefulWidget {
  const BodyMeasurementPage({super.key});

  @override
  ConsumerState<BodyMeasurementPage> createState() =>
      _BodyMeasurementPageState();
}

class _BodyMeasurementPageState extends ConsumerState<BodyMeasurementPage> {
  MeasurementMetric _selectedMeasurement = MeasurementMetric.chest;

  static Future<void> _showAddMeasurementModal(BuildContext context,
      [BodyMeasurement? existing]) {
    return BottomActionSheet.open<void>(context: context, builder: (sheetContext) {
        return BottomActionSheet.adapt(sheetContext,child:FractionallySizedBox(
          heightFactor:.90,
          child:_AddMeasurementModal(existingMeasurement:existing),
        ));
      },
    );
  }

  Future<void> _showHistory(BuildContext context) =>
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder:(_)=>const MeasurementHistoryPage(),
    ));

  @override
  Widget build(BuildContext context) {
    final now=DateTime.now();
    final measurements = ref.watch(bodyMeasurementProvider).where((m)=>!m.date.isAfter(now)).toList();
    final weightUnit = ref.watch(settingsProvider).weightUnit;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        key: const Key('body_measurement_main_list'),
        padding: SecondaryScreenInsets.scrollPadding(context, AppUiTokens.of(context).pageInsets()),
        children: [
          BodyMeasurementSilhouette(
            live:true,
            onAddMeasurement: () => _showAddMeasurementModal(context),
            onHistory: () => _showHistory(context),
            measurements: measurements,
            selected: _selectedMeasurement,
            onSelected: (metric) =>
              setState(() => _selectedMeasurement = metric),
          ),
          const SizedBox(height: AppSpacing.md),
          BodyMeasurementSummary(
            measurements: measurements,
            weightUnit: weightUnit,
            live:true,
          ),
        ],
      ),
    );
  }
}

class _AddMeasurementModal extends ConsumerStatefulWidget {
  final BodyMeasurement? existingMeasurement;

  const _AddMeasurementModal({this.existingMeasurement});

  @override
  ConsumerState<_AddMeasurementModal> createState() =>
      _AddMeasurementModalState();
}

class _AddMeasurementModalState extends ConsumerState<_AddMeasurementModal> {
  final _formKey = GlobalKey<FormState>();
  late final WeightUnit _unit;
  late final Map<TextEditingController,FocusNode> _nodes;
  late final Map<TextEditingController,GlobalKey<FormFieldState<String>>> _fieldKeys;
  late final Map<TextEditingController,String> _original;
  late DateTime _date;
  late DateTime _originalDate;
  bool _closing=false;
  bool _allowPop=false;

  late TextEditingController _weightCtrl;
  late TextEditingController _fatCtrl;
  late TextEditingController _heightCtrl;
  late TextEditingController _shouldersCtrl;
  late TextEditingController _chestCtrl;
  late TextEditingController _waistCtrl;
  late TextEditingController _hipsCtrl;
  late TextEditingController _leftArmCtrl;
  late TextEditingController _rightArmCtrl;
  late TextEditingController _leftLegCtrl;
  late TextEditingController _rightLegCtrl;
  late TextEditingController _calvesCtrl;
  late TextEditingController _neckCtrl;
  late TextEditingController _leftForearmCtrl;
  late TextEditingController _rightForearmCtrl;
  late TextEditingController _leftCalfCtrl;
  late TextEditingController _rightCalfCtrl;

  @override
  void initState() {
    super.initState();
    final m = widget.existingMeasurement;
    _date=_originalDate=m?.date??DateTime.now();

    // Convert weight to display unit
    _unit = ref.read(settingsProvider).weightUnit;
    final displayWeight = m?.weightKg != null
        ? WeightConverter.displayWeight(m!.weightKg!, _unit)
        : null;

    _weightCtrl = TextEditingController(
      text: displayWeight != null ? _fmt(displayWeight) : '',
    );
    _fatCtrl = TextEditingController(
      text: m?.bodyFatPercentage != null ? _fmt(m!.bodyFatPercentage!) : '',
    );
    _heightCtrl = TextEditingController(
      text: m?.heightCm != null ? _fmt(m!.heightCm!) : '',
    );
    _shouldersCtrl = TextEditingController(
      text: m?.shouldersCm != null ? _fmt(m!.shouldersCm!) : '',
    );
    _chestCtrl = TextEditingController(
      text: m?.chestCm != null ? _fmt(m!.chestCm!) : '',
    );
    _waistCtrl = TextEditingController(
      text: m?.waistCm != null ? _fmt(m!.waistCm!) : '',
    );
    _hipsCtrl = TextEditingController(
      text: m?.hipsCm != null ? _fmt(m!.hipsCm!) : '',
    );
    _leftArmCtrl = TextEditingController(
      text: m?.leftArmCm != null ? _fmt(m!.leftArmCm!) : '',
    );
    _rightArmCtrl = TextEditingController(
      text: m?.rightArmCm != null ? _fmt(m!.rightArmCm!) : '',
    );
    _leftLegCtrl = TextEditingController(
      text: m?.leftLegCm != null ? _fmt(m!.leftLegCm!) : '',
    );
    _rightLegCtrl = TextEditingController(
      text: m?.rightLegCm != null ? _fmt(m!.rightLegCm!) : '',
    );
    _calvesCtrl = TextEditingController(
      text: m?.calvesCm != null ? _fmt(m!.calvesCm!) : '',
    );
    _neckCtrl = TextEditingController(text: m?.neckCm != null ? _fmt(m!.neckCm!) : '');
    _leftForearmCtrl = TextEditingController(text: m?.leftForearmCm != null ? _fmt(m!.leftForearmCm!) : '');
    _rightForearmCtrl = TextEditingController(text: m?.rightForearmCm != null ? _fmt(m!.rightForearmCm!) : '');
    _leftCalfCtrl = TextEditingController(text: m?.leftCalfCm != null ? _fmt(m!.leftCalfCm!) : '');
    _rightCalfCtrl = TextEditingController(text: m?.rightCalfCm != null ? _fmt(m!.rightCalfCm!) : '');
    _nodes={for(final ctrl in _orderedControllers)ctrl:FocusNode()};
    _fieldKeys={for(final ctrl in _orderedControllers)ctrl:GlobalKey<FormFieldState<String>>()};
    _original={for(final ctrl in _orderedControllers)ctrl:ctrl.text};
  }

  List<TextEditingController> get _orderedControllers=>[
    _weightCtrl,_fatCtrl,_heightCtrl,_neckCtrl,_shouldersCtrl,_chestCtrl,_leftArmCtrl,_rightArmCtrl,
    _leftForearmCtrl,_rightForearmCtrl,_leftLegCtrl,_rightLegCtrl,_waistCtrl,_hipsCtrl,
    _leftCalfCtrl,_rightCalfCtrl,if(widget.existingMeasurement?.calvesCm!=null)_calvesCtrl,
  ];
  List<FocusNode> get _fields=>_orderedControllers.map((ctrl)=>_nodes[ctrl]!).toList();
  bool get _dirty=>_date!=_originalDate||_original.entries.any((e)=>e.key.text!=e.value);

  String _fmt(double v) => v % 1 == 0 ? '${v.toInt()}' : '$v';

  @override
  void dispose() {
    _weightCtrl.dispose();
    _fatCtrl.dispose();
    _heightCtrl.dispose();
    _shouldersCtrl.dispose();
    _chestCtrl.dispose();
    _waistCtrl.dispose();
    _hipsCtrl.dispose();
    _leftArmCtrl.dispose();
    _rightArmCtrl.dispose();
    _leftLegCtrl.dispose();
    _rightLegCtrl.dispose();
    _calvesCtrl.dispose();
    _neckCtrl.dispose();
    _leftForearmCtrl.dispose();
    _rightForearmCtrl.dispose();
    _leftCalfCtrl.dispose();
    _rightCalfCtrl.dispose();
    for(final node in _nodes.values){node.dispose();}
    super.dispose();
  }

  bool _saving = false;
  double? _parse(String value) => NumericInput.parseDecimal(value);

  Future<void> _requestClose()async{
    if(_saving||_closing)return;
    MobileKeyboard.dismiss();
    if(_dirty){
      _closing=true;
      final discard=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:const Text('¿Descartar cambios?'),
        content:const Text('Las medidas que acabas de escribir no se guardarán.'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Seguir editando')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Descartar'))],
      ));
      _closing=false;
      if(!mounted||discard!=true)return;
    }
    setState(()=>_allowPop=true);
    WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)Navigator.of(context).pop();});
  }

  Future<void> _save() async {
    if(_saving)return;
    if (!_formKey.currentState!.validate()) {
      for(final ctrl in _orderedControllers){
        if(_fieldKeys[ctrl]?.currentState?.hasError==true){_nodes[ctrl]!.requestFocus();break;}
      }
      return;
    }

    final controllers = [
      _weightCtrl,
      _fatCtrl,
      _heightCtrl,
      _shouldersCtrl,
      _chestCtrl,
      _waistCtrl,
      _hipsCtrl,
      _leftArmCtrl,
      _rightArmCtrl,
      _leftLegCtrl,
      _rightLegCtrl,
      _calvesCtrl,
      _neckCtrl,
      _leftForearmCtrl,
      _rightForearmCtrl,
      _leftCalfCtrl,
      _rightCalfCtrl,
    ];
    if (controllers.every((c) => c.text.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Introduce al menos una medida.')),
      );
      return;
    }
    final displayWeight = _parse(_weightCtrl.text);
    final canonicalWeight = displayWeight == null ? null :
      displayWeight==_parse(_original[_weightCtrl]!)?widget.existingMeasurement?.weightKg??WeightConverter.toCanonicalKg(displayWeight,_unit):WeightConverter.toCanonicalKg(displayWeight,_unit);

    final newMeasurement = BodyMeasurement(
      id: widget.existingMeasurement?.id ?? const Uuid().v4(),
      date: _date,
      weightKg: canonicalWeight,
      bodyFatPercentage: _parse(_fatCtrl.text),
      heightCm: _parse(_heightCtrl.text),
      shouldersCm: _parse(_shouldersCtrl.text),
      chestCm: _parse(_chestCtrl.text),
      waistCm: _parse(_waistCtrl.text),
      hipsCm: _parse(_hipsCtrl.text),
      leftArmCm: _parse(_leftArmCtrl.text),
      rightArmCm: _parse(_rightArmCtrl.text),
      leftLegCm: _parse(_leftLegCtrl.text),
      rightLegCm: _parse(_rightLegCtrl.text),
      calvesCm: _parse(_calvesCtrl.text),
      neckCm: _parse(_neckCtrl.text),
      leftForearmCm: _parse(_leftForearmCtrl.text),
      rightForearmCm: _parse(_rightForearmCtrl.text),
      leftCalfCm: _parse(_leftCalfCtrl.text),
      rightCalfCm: _parse(_rightCalfCtrl.text),
    );

    MobileKeyboard.dismiss();
    setState(() => _saving = true);
    try {
      final warning = await ref
          .read(bodyMeasurementProvider.notifier)
          .saveMeasurement(newMeasurement);
      if (!mounted) return;
      if (warning != null)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(warning)));
      Navigator.of(context).pop();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo guardar. Inténtalo de nuevo.'),
          ),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildField(
    BuildContext context,
    String label,
    TextEditingController controller,
    String suffix,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: TextFormField(
        key:_fieldKeys[controller],
        controller: controller,
        focusNode:_nodes[controller],
        inputFormatters:const [NumericDraftFormatter()],
        textInputAction:controller==_orderedControllers.last?TextInputAction.done:TextInputAction.next,
        onEditingComplete:()=>KeyboardFieldNavigation.next(_nodes[controller]!,_fields),
        onChanged:(_)=>setState((){}),
        scrollPadding:const EdgeInsets.all(72),
        validator: (text) {
          if (text == null || text.trim().isEmpty) return null;
          final value = _parse(text);
          if (value == null || !value.isFinite || value <= 0)
            return 'Introduce un número mayor que cero';
          if (suffix == '%' && value > 100)
            return 'El porcentaje no puede superar 100';
          if (label == 'Altura' && (value < 50 || value > 250))
            return 'Introduce una altura entre 50 y 250 cm';
          return null;
        },
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: AppTypography.monoMedium.copyWith(
          color: AppColors.of(context).textPrimary,
        ),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: AppTypography.bodyMedium.copyWith(
            color: AppColors.of(context).textSecondary,
          ),
          suffixText: suffix,
          suffixStyle: AppTypography.monoMedium.copyWith(
            color: AppColors.of(context).textSecondary,
          ),
          filled: true,
          fillColor: AppColors.of(context).surface,
          // Borders inherit the selected appearance and error/focus states.
        ),
      ),
    );
  }

  Widget _pair(BuildContext context,Widget first,Widget second)=>
      Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[first,second]);

  @override
  Widget build(BuildContext context) {
    final unit = _unit;
    final keyboard=MobileKeyboard.isVisible(context);
    return PopScope(
      canPop: !_saving&&(_allowPop||!_dirty),
      onPopInvokedWithResult:(didPop,_) {if(!didPop)_requestClose();},
      child: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: LayoutBuilder(builder:(context,constraints){
            final short=constraints.maxHeight<320 || (MediaQuery.textScalerOf(context).scale(16)>25&&constraints.maxHeight<480);
            final header=<Widget>[
            // A persistent close action: long forms must never trap users.
            Padding(
              padding: AppUiTokens.of(context).pageInsets(top:AppSpacing.sm,bottom:AppSpacing.xs),
              child: Row(children: [
                Expanded(child: Text(
                  widget.existingMeasurement == null
                    ? 'Nueva medida' : 'Editar medida',
                  style: AppTypography.headlineMedium.copyWith(
                    color: AppColors.of(context).textPrimary),
                )),
                IconButton(
                  key: const Key('measurement_modal_close'),
                  tooltip: 'Cerrar sin guardar',
                  icon: const Icon(Icons.close),
                  onPressed: _saving ? null : _requestClose,
                ),
              ]),
            ),
            Divider(height: 1,color:AppColors.of(context).surfaceBorder),
            ];
            final content=Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Registra únicamente las medidas que tomaste.',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.of(context).textSecondary)),
                    TextButton.icon(
                      key:const Key('measurement_record_date'),
                      onPressed:_saving?null:()async{
                        MobileKeyboard.dismiss();
                        final now=DateTime.now();
                        final selected=await AppDatePicker.show(context:context,
                          initialDate:_date.isAfter(now)?now:_date,
                          firstDate:DateTime(_date.year<1900?_date.year:1900),
                          lastDate:now);
                        if(selected!=null&&mounted){
                          setState(()=>_date=DateTime(selected.year,selected.month,selected.day,
                            _date.hour,_date.minute,_date.second,_date.millisecond,_date.microsecond));
                          if(_date.isAfter(now))setState(()=>_date=now);
                        }
                      },
                      icon:const Icon(Icons.calendar_today_outlined),
                      label:Text('Fecha: ${DateFormat('dd/MM/yyyy').format(_date)}')),
                    const SizedBox(height: AppSpacing.md),
                    _buildField(context,'Peso',_weightCtrl,unit.label),
                    _buildField(context,'Grasa corporal',_fatCtrl,'%'),
                    _buildField(context,'Altura',_heightCtrl,'cm'),
                    Divider(height:32,
                      color:AppColors.of(context).surfaceBorder),
                    Text('Perímetros (cm)',
                      style:AppTypography.labelLarge.copyWith(
                        color:AppColors.of(context).primary)),
                    const SizedBox(height: AppSpacing.md),
                    const Text('Frente · contornos completos'),
                    const SizedBox(height:12),
                    _buildField(context,'Cuello',_neckCtrl,'cm'),
                    _buildField(context,'Hombros',_shouldersCtrl,'cm'),
                    _buildField(context,'Tórax',_chestCtrl,'cm'),
                    _pair(context,_buildField(context,'Brazo izq.',_leftArmCtrl,'cm'),_buildField(context,'Brazo der.',_rightArmCtrl,'cm')),
                    _pair(context,_buildField(context,'Antebrazo izq.',_leftForearmCtrl,'cm'),_buildField(context,'Antebrazo der.',_rightForearmCtrl,'cm')),
                    _pair(context,_buildField(context,'Muslo izq.',_leftLegCtrl,'cm'),_buildField(context,'Muslo der.',_rightLegCtrl,'cm')),
                    Divider(height:32,color:AppColors.of(context).surfaceBorder),
                    Text('Espalda · contornos',style:AppTypography.labelLarge.copyWith(
                      color:AppColors.of(context).primary)),
                    const SizedBox(height:12),
                    _buildField(context,'Cintura',_waistCtrl,'cm'),
                    _buildField(context,'Cadera',_hipsCtrl,'cm'),
                    _pair(context,_buildField(context,'Pantorrilla izq.',_leftCalfCtrl,'cm'),_buildField(context,'Pantorrilla der.',_rightCalfCtrl,'cm')),
                    if (widget.existingMeasurement?.calvesCm != null) ...[
                      const Text('Registro antiguo general, sin lado. '
                        'No se asigna automáticamente a una pierna.'),
                      _buildField(context,'Pantorrillas (antiguo)',_calvesCtrl,'cm'),
                    ],
                    const Text('La cinta mide contornos completos, no músculos aislados. '
                      'Repite postura y posición de la cinta.'),

                  ],
                );
            final accessory=KeyboardFieldNavigation(fields:_fields,keyboardVisible:keyboard);
            final actions=<Widget>[
            Divider(height:1,color:AppColors.of(context).surfaceBorder),
            Padding(
              padding: AppUiTokens.of(context).pageInsets(top:AppSpacing.sm,bottom:AppSpacing.sm),
              child: SizedBox(width:double.infinity,child:FilledButton(
                key: const Key('measurement_modal_save'),
                onPressed:_saving?null:_save,
                child:Text(_saving?'Guardando…':'Guardar'),
              )),
            ),
            ];
            final padded=Padding(padding:AppUiTokens.of(context).pageInsets(top:14),child:content);
            if(short)return Column(children:[Expanded(child:SingleChildScrollView(
              key:const Key('measurement_modal_scroll'),
              keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
              child:Column(children:[...header,padded,...actions]))),accessory]);
            return Column(children:[...header,Expanded(child:SingleChildScrollView(
              key:const Key('measurement_modal_scroll'),
              keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
              child:padded)),accessory,...actions]);
          }),
        ),
      ),
    );
  }
}


/// A real route with lazy records and a local year/type filter. The same
/// editor and notifier handle create/edit/delete from either entry point.
class MeasurementHistoryPage extends ConsumerStatefulWidget {
  const MeasurementHistoryPage({super.key,this.initialMetric});
  final MeasurementMetric? initialMetric;
  @override
  ConsumerState<MeasurementHistoryPage> createState()=>_MeasurementHistoryPageState();
}
class _MeasurementHistoryPageState extends ConsumerState<MeasurementHistoryPage>{
  int? _year;
  MeasurementMetric? _metric;
  bool _deleting=false;
  bool _confirmingDelete=false;
  @override
  void initState(){super.initState();_metric=widget.initialMetric;}

  Future<void> _delete(BodyMeasurement record) async{
    if(_deleting||_confirmingDelete)return;
    _confirmingDelete=true;
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('¿Eliminar este registro?'),
      content:const Text('Se eliminará únicamente el registro seleccionado.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Conservar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Eliminar'))],
    ));
    _confirmingDelete=false;
    if(confirmed!=true||!mounted||_deleting)return;
    setState(()=>_deleting=true);
    try{
      final warning=await ref.read(bodyMeasurementProvider.notifier).deleteMeasurement(record.id);
      if(mounted&&warning!=null)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(warning)));
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo eliminar el registro.')));
    }finally{if(mounted)setState(()=>_deleting=false);}
  }

  @override
  Widget build(BuildContext context){
    final all=ref.watch(bodyMeasurementProvider).toList()..sort((a,b){
      final order=b.date.compareTo(a.date);return order==0?b.id.compareTo(a.id):order;
    });
    final unit=ref.watch(settingsProvider).weightUnit;
    final years=all.map((r)=>r.date.toLocal().year).toSet().toList()..sort((a,b)=>b.compareTo(a));
    final year=years.contains(_year)?_year:null;
    _year=year;
    final records=all.where((r)=>(year==null||r.date.toLocal().year==year)&&(_metric==null||_metric!.value(r)!=null)).toList();
    final ui=AppUiTokens.of(context);
    String value(MeasurementMetric metric,double v)=>metric==MeasurementMetric.weight
      ?FitnessFormatter.formatMeasuredWeight(v,unit)
      :'${v.toStringAsFixed(1).replaceAll('.',',')} ${metric.unit}';
    return Scaffold(appBar:AppBar(title:const Text('Historial de medidas')),
      body:SafeArea(top:false,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Padding(padding:ui.pageInsets(top:AppSpacing.sm,bottom:AppSpacing.sm),child:LayoutBuilder(builder:(context,limits){
           final fields=<Widget>[
          AppFilterField<int?>(key:const Key('measurement_history_year'),compact:true,value:year,label:'Año',
            options:[const DropdownMenuItem<int?>(value:null,child:Text('Todos los años')),
              for(final y in years)DropdownMenuItem<int?>(value:y,child:Text('$y'))],
            onChanged:(v)=>setState(()=>_year=v)),
          AppFilterField<MeasurementMetric?>(key:const Key('measurement_history_metric'),compact:true,value:_metric,label:'Medida',
            options:[const DropdownMenuItem<MeasurementMetric?>(value:null,child:Text('Todas las medidas')),
              for(final m in MeasurementMetric.values)DropdownMenuItem<MeasurementMetric?>(value:m,child:Text(m.label,overflow:TextOverflow.ellipsis))],
            onChanged:(v)=>setState(()=>_metric=v)),
         ];
           return limits.maxWidth>=340&&MediaQuery.textScalerOf(context).scale(14)<=17.5
             ?Row(children:[Expanded(child:fields[0]),SizedBox(width:ui.itemGap),Expanded(child:fields[1])])
             :Column(children:[fields[0],SizedBox(height:ui.itemGap),fields[1]]);
         })),
         Expanded(child:records.isEmpty?ListView(padding:ui.pageInsets(),children:[
          AppEmptyState(icon:Icons.history_outlined,title:all.isEmpty?'Todavía no hay medidas':'Sin coincidencias',
            description:all.isEmpty?'Registra una medida para consultar su evolución.':'No hay registros con estos filtros.',
            actionLabel:all.isEmpty?'Nueva medida':'Restablecer filtros',
            onAction:all.isEmpty?()=>_BodyMeasurementPageState._showAddMeasurementModal(context):()=>setState((){_year=null;_metric=null;})),
        ]):
          ListView.builder(padding:ui.pageInsets(),itemCount:records.length,itemBuilder:(ctx,i){
            final row=records[i];
            final d=row.date.toLocal();
            final prior=i==0?null:records[i-1].date.toLocal();
            final fields=MeasurementMetric.values.where((m)=>m.value(row)!=null).toList();
            final details=fields.map((m)=>'${m.label}: ${value(m,m.value(row)!)}').toList();
            return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              if(prior==null||d.year!=prior.year||d.month!=prior.month)
                Padding(padding:EdgeInsets.symmetric(vertical:ui.itemGap),
                  child:Text(AppDateText.monthYear(d),style:AppTypography.headlineSmall)),
              PremiumCard(padding:EdgeInsets.zero,child:ListTile(key:ValueKey('measurement_record_${row.id}'),
                contentPadding:ui.compactCardInsets,
                title:Text(AppDateText.medium(d)),
                subtitle:Text(_metric!=null?value(_metric!,_metric!.value(row)!):'${fields.length} medidas · ${details.take(2).join(' · ')}'),
                onTap:()=>BottomActionSheet.show<void>(context:context,title:AppDateText.full(d),
                  children:[for(final detail in details)Padding(padding:EdgeInsets.only(bottom:ui.itemGap),child:Text(detail))]),
                trailing:AppContextMenu<String>(tooltip:'Opciones del registro',
                  onSelected:(action)async{
                    if(action=='edit')await _BodyMeasurementPageState._showAddMeasurementModal(context,row);
                    if(action=='delete')await _delete(row);
                  },itemBuilder:(_)=>const [
                    PopupMenuItem(value:'edit',child:AppMenuLabel(icon:Icons.edit_outlined,label:'Editar registro')),
                    PopupMenuDivider(height:1),
                    PopupMenuItem(value:'delete',child:AppMenuLabel(icon:Icons.delete_outline,label:'Eliminar registro',destructive:true)),
                  ]),
              )),
              SizedBox(height:ui.itemGap),
            ]);
          })),
      ])));
  }
}
