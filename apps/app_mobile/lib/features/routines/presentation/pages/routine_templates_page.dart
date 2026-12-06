import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:core/core/constants/preset_exercises.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/domain/models/routine_template.dart';
import 'package:core/domain/models/preset_program.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/features/programs/application/program_catalog.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/onboarding/application/program_service.dart';
import 'package:core/features/onboarding/application/onboarding_recommendation_service.dart';
import 'package:core/features/routines/application/routine_template_service.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/app_search_field.dart';
import 'package:gym_tracker/features/profile/presentation/pages/personal_profile_page.dart';
import 'package:gym_tracker/features/programs/presentation/pages/training_programs_page.dart';

/// One program-first catalog; individual routines are available inside a variant.
class RoutineTemplatesPage extends ConsumerStatefulWidget {
  const RoutineTemplatesPage({super.key, this.initialPrograms = false});
  // Retained for old routes: preset exploration is always program-first.
  final bool initialPrograms;
  @override
  ConsumerState<RoutineTemplatesPage> createState()=>_RoutineTemplatesPageState();
}

class _RoutineTemplatesPageState extends ConsumerState<RoutineTemplatesPage> {
  String _level='Todos';
  int? _days;
  String _equipment='Todos';
  bool _personal=false;
  bool _explicitRecommendation=false;
  bool _filterSheetOpen=false;
  final _search=TextEditingController();

  @override
  void dispose(){_search.dispose();super.dispose();}

  void _openPreset(PresetProgram preset) {
    Navigator.push(context,MaterialPageRoute(builder:(_)=>_PresetDetail(preset:preset)));
  }

  int _countFilters(String level, int? days, String equipment) =>
      (level == 'Todos' ? 0 : 1) + (days == null ? 0 : 1) +
      (equipment == 'Todos' ? 0 : 1);

  Future<void> _openFilters() async {
    if (_filterSheetOpen) return;
    _filterSheetOpen = true;
    try {
      FocusScope.of(context).unfocus();
      var level = _level;
      var days = _days;
      var equipment = _equipment;
      final selected = await BottomActionSheet.open<(String, int?, String)>(
        context: context,
        builder: (sheetContext) => StatefulBuilder(builder: (context, update) {
          final ui = AppUiTokens.of(context);
          final count = _countFilters(level, days, equipment);
          return AppFilterSheet(
            title: 'Filtros de plantillas', activeCount: count,
            resetEnabled: count > 0,
            onReset: () => update(() { level = 'Todos'; days = null; equipment = 'Todos'; }),
            onApply: () => Navigator.of(sheetContext).pop((level, days, equipment)),
            content: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AppFilterSection(title: 'Nivel', children: [
                Wrap(spacing: ui.itemGap / 2, runSpacing: ui.itemGap / 2, children: [
                  for (final option in ['Todos', 'Principiante', 'Intermedio', 'Avanzado'])
                    AppFilterChoice(key: ValueKey('template_level_$option'),
                      label: Text(option), selected: level == option, accentSelection: true,
                      onSelected: (_) => update(() => level = option)),
                ]),
              ]),
              SizedBox(height: ui.itemGap),
              AppFilterField<int>(compact: true, value: days, label: 'Días por semana',
                options: [const DropdownMenuItem<int>(value: null, child: Text('Cualquier frecuencia')),
                  for (final d in [1,2,3,4,5,6]) DropdownMenuItem(value: d, child: Text('$d días'))],
                onChanged: (value) => update(() => days = value)),
              SizedBox(height: ui.itemGap),
              AppFilterField<String>(compact: true, value: equipment, label: 'Equipamiento',
                options: [for (final option in ['Todos','Gimnasio','Mancuernas y apoyo firme'])
                  DropdownMenuItem(value: option, child: Text(option))],
                onChanged: (value) => update(() => equipment = value ?? 'Todos')),
            ]),
          );
        }),
      );
      if (!mounted || selected == null) return;
      setState(() { _level = selected.$1; _days = selected.$2; _equipment = selected.$3; });
    } finally {
      _filterSheetOpen = false;
    }
  }

  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    final profile=ref.watch(userExperienceProfileProvider).value;
    final recommended=profile==null?null:OnboardingRecommendationService.recommend(profile,
      explicitlyRequested:_explicitRecommendation);
    final query=_search.text.trim().toLowerCase();
    final facets = <(String, VoidCallback)>[
      if (_level != 'Todos') (_level, () { _level = 'Todos'; }),
      if (_days != null) ('$_days días', () { _days = null; }),
      if (_equipment != 'Todos') (_equipment, () { _equipment = 'Todos'; }),
    ];
    bool matches(PresetProgram p)=> (_level=='Todos'||p.level==_level)&&
      (_days==null||p.daysPerWeek==_days)&&
      (_equipment=='Todos'||ProgramCatalog.equipmentLabel(p)==_equipment)&&
      '${p.name} ${p.description} ${p.routines.map((r)=>r.name).join(' ')}'.toLowerCase().contains(query);
    final families={for(final f in ProgramFamily.values)
      f:ProgramCatalog.variants(f).where(matches).toList()};
    return Scaffold(
      appBar:AppBar(title:const Text('Plantillas')),
      body:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Padding(padding:ui.pageInsets(top:ui.itemGap,bottom:ui.itemGap),
          child:SegmentedButton<bool>(segments:const [
            ButtonSegment(value:false,label:Text('Explorar')),
            ButtonSegment(value:true,label:Text('Mis plantillas')),
          ],selected:{_personal},onSelectionChanged:(value)=>setState(()=>_personal=value.single))),
        Expanded(child:_personal?const TrainingProgramsPage(templatesOnly:true,embedded:true):
          ListView(key:const PageStorageKey('program_catalog_scroll'),
            keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
            padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets(top:0,bottom:ui.sectionGap)),
            children:[
              if(profile!=null) ...[
                PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                  Row(children:[Icon(Icons.auto_awesome,color:colors.primary),SizedBox(width:ui.itemGap),
                    Expanded(child:Text(recommended==null?'Encuentra tu programa':'Recomendado para ti',
                      style:AppTypography.labelLarge.copyWith(color:colors.primary)))]),
                  if(recommended!=null)...[
                    SizedBox(height:ui.itemGap),
                    Text(recommended.name,style:AppTypography.headlineMedium),
                    Text('${recommended.level} · ${recommended.daysPerWeek} días/semana'),
                    Text('${ProgramCatalog.equipmentLabel(recommended)} · ~${ProgramCatalog.estimatedSessionMinutes(recommended)} min'),
                    const Text('Según tu experiencia, objetivo y disponibilidad.'),
                    SizedBox(height:ui.itemGap),
                    FilledButton(onPressed:()=>_openPreset(recommended),child:const Text('Ver programa')),
                  ]else ...[
                    const Text('Consulta las opciones con tus preferencias actuales. No se instalará nada automáticamente.'),
                    if(profile.planningPreference==PlanningPreference.selfDirected||profile.trainingGoal==TrainingGoal.selfDirected)
                      TextButton(onPressed:()=>setState(()=>_explicitRecommendation=true),child:const Text('Ver recomendación')),
                    if(profile.trainingEnvironment==TrainingEnvironment.minimalEquipment)
                      const Text('Todavía no tenemos una variante verificada sin material. Puedes crear tus rutinas o explorar el catálogo.'),
                  ],
                  TextButton(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const PersonalProfilePage(openTraining:true))),
                    child:const Text('Ajustar preferencias')),
                ])),
                SizedBox(height:ui.sectionGap),
              ],
              Row(children: [
                Expanded(child: AppSearchField(controller:_search,hint:'Buscar programa o rutina',onChanged:(_)=>setState((){}))),
                SizedBox(width: ui.itemGap / 2),
                AppFilterButton(count: facets.length, onPressed: _openFilters),
              ]),
              if (facets.isNotEmpty) ...[
                SizedBox(height: ui.itemGap / 2),
                AppFilterSummaryBar(labels: [for (final facet in facets) facet.$1],
                  onRemove: (index) => setState(facets[index].$2)),
              ],
              SizedBox(height:ui.sectionGap),
              if(families.values.every((v)=>v.isEmpty))Column(children:[
                const Text('No hay programas con estos filtros.',textAlign:TextAlign.center),
                TextButton(onPressed:()=>setState((){_level='Todos';_days=null;_equipment='Todos';}),child:const Text('Restablecer filtros')),
                if(query.isNotEmpty)TextButton(onPressed:()=>setState(()=>_search.clear()),child:const Text('Borrar búsqueda')),
              ]),
              for(final entry in families.entries.where((e)=>e.value.isNotEmpty))
                Padding(padding:EdgeInsets.only(bottom:ui.itemGap),child:PremiumCard(
                  padding:ui.compactCardInsets,
                  child:ExpansionTile(tilePadding:EdgeInsets.zero,childrenPadding:EdgeInsets.zero,
                    key:PageStorageKey('catalog_family_${entry.key.name}'),
                    shape: const Border(), collapsedShape: const Border(),
                    leading:Icon(Icons.layers_outlined,color:colors.primary),
                    title:Text(entry.key.label,style:AppTypography.headlineSmall),
                    subtitle:Text(entry.key.description,style:AppTypography.bodySmall),
                    children:[
                      for(final preset in entry.value)ListTile(contentPadding:EdgeInsets.zero,
                        title:Text(preset.name),subtitle:Text('${preset.level} · ${preset.daysPerWeek} días · ${preset.routines.length} rutinas'),
                        trailing:const Icon(Icons.chevron_right),onTap:()=>_openPreset(preset)),
                    ]),
                )),
            ],
          )),
      ]),
    );
  }
}

class _PresetDetail extends ConsumerStatefulWidget {
  const _PresetDetail({required this.preset});
  final PresetProgram preset;
  @override
  ConsumerState<_PresetDetail> createState()=>_PresetDetailState();
}

class _PresetDetailState extends ConsumerState<_PresetDetail> {
  bool _busy=false;
  Future<void> _install() async {
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final preset=widget.preset;
      final notifier=ref.read(trainingProgramListProvider.notifier);
      final existing=notifier.installedPreset(preset.id,legacy:ref.read(settingsProvider).activeProgram);
      final current=ref.read(activeTrainingProgramProvider);
      if(existing!=null){
        final choice=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
          title:const Text('Ya tienes este programa'),
          content:Text('“${existing.name}” está guardado. Puedes consultarlo o crear una copia expresamente.'),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
            TextButton(onPressed:()=>Navigator.pop(ctx,'open'),child:const Text('Ver programas')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,'copy'),child:const Text('Crear copia'))],
        ));
        if(!mounted||choice==null)return;
        if(choice=='open'){
          Navigator.push(context,MaterialPageRoute(builder:(_)=>const TrainingProgramsPage()));return;
        }
      }else{
        final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
          title:const Text('Guardar programa'),
          content:Text(current==null?'Se guardará para que puedas activarlo cuando quieras.':
            'Tu programa activo “${current.name}” seguirá intacto.'),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Guardar'))],
        ));
        if(confirmed!=true||!mounted)return;
      }
      final created=await ref.read(programServiceProvider).installPreset(preset,createCopy:existing!=null);
      if(!mounted)return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('“${created.name}” guardado sin activar.')));
      Navigator.pushReplacement(context,MaterialPageRoute(builder:(_)=>const TrainingProgramsPage()));
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo guardar el programa.')));
    }finally{if(mounted)setState(()=>_busy=false);}
  }

  Future<void> _useRoutine(RoutineTemplate template) async {
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:Text(template.name),
        content:const Text('Crear una copia editable como rutina independiente. No modifica tu programa activo.'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Crear rutina'))],
      ));
      if(confirmed!=true||!mounted)return;
      final routine=await ref.read(routineTemplateServiceProvider).createFromTemplate(template);
      if(!mounted)return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Se creó “${routine.name}”.')));
      Navigator.pop(context);
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo crear la rutina.')));
    }finally{if(mounted)setState(()=>_busy=false);}
  }

  @override
  Widget build(BuildContext context){
    final preset=widget.preset;
    final ui=AppUiTokens.of(context);
    final colors=AppColors.of(context);
    final names={for(final e in presetExercises)e.id:e.name,for(final e in ref.watch(exerciseListProvider))e.id:e.name};
    final templates=buildRoutineTemplates();
    return Scaffold(appBar:AppBar(title:Text(preset.name)),body:ListView(
      padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets(top:ui.itemGap,bottom:ui.sectionGap)),
      children:[
        PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text('${preset.level} · ${preset.daysPerWeek} días/semana',style:AppTypography.labelLarge.copyWith(color:colors.primary)),
          SizedBox(height:ui.itemGap),
          Text(preset.description),
          SizedBox(height:ui.itemGap),
          Text('${preset.durationWeeks} semanas · ${preset.routines.length} rutinas'),
          Text('Equipamiento: ${ProgramCatalog.equipmentLabel(preset)}'),
          Text('Sesión más larga: ~${ProgramCatalog.estimatedSessionMinutes(preset)} min (estimación)'),
          SizedBox(height:ui.itemGap),
          FilledButton(onPressed:_busy?null:_install,child:Text(_busy?'Guardando…':'Usar programa completo')),
        ])),
        SizedBox(height:ui.sectionGap),
        Text('Rutinas del programa',style:AppTypography.headlineSmall),
        SizedBox(height:ui.itemGap),
        for(final (index,routine) in preset.routines.indexed)
          Padding(padding:EdgeInsets.only(bottom:ui.itemGap),child:PremiumCard(
            padding:ui.compactCardInsets,
            child:ExpansionTile(tilePadding:EdgeInsets.zero,
              title:Text(routine.name,style:AppTypography.headlineSmall),
              subtitle:Text('${routine.exercises.length} ejercicios'),
              children:[
                for(final e in routine.exercises)ListTile(dense:true,contentPadding:EdgeInsets.zero,
                  title:Text(names[e.exerciseId]??'Ejercicio no disponible'),
                  subtitle:Text('${e.targetSets} series · ${e.targetRepsMin}–${e.targetRepsMax} reps')),
                TextButton(onPressed:_busy?null:()=>_useRoutine(templates.firstWhere((t)=>t.id=='${preset.id}_$index')),
                  child:const Text('Usar solo esta rutina')),
              ]),
          )),
      ],
    ));
  }
}
