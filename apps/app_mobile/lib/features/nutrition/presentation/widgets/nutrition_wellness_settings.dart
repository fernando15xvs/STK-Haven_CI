import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/core/theme/components/bottom_action_sheet.dart';
import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/core/services/hydration_reminder_service.dart';
import 'package:core/core/services/step_goal_reminder_service.dart';
import 'package:core/domain/models/step_goal_preferences.dart';
import 'package:core/features/home/application/hydration_provider.dart';
import 'package:core/features/home/application/wellness_provider.dart';
import 'package:core/features/nutrition/application/hydration_context_guidance.dart';
import 'package:core/features/nutrition/application/wellness_goal_suggestions.dart';
import 'package:core/features/nutrition/application/wellness_reference_policy.dart';
import 'package:core/features/nutrition/application/nutrition_access_state.dart';
import 'package:core/features/nutrition/data/nutrition_adult_access_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:core/features/nutrition/application/stk_age_aware_nutrition_plans.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:core/features/nutrition/application/hydration_day_context.dart';
import 'package:gym_tracker/features/nutrition/presentation/widgets/sweat_loss_reference.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:core/features/nutrition/application/latest_body_measurements.dart';
import 'package:core/features/progress/application/body_measurement_provider.dart';
import 'package:core/features/nutrition/application/nutrition_daily_context.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';

/// Both screens edit the same providers used by Home. No numeric nutrition
/// authorization is needed to manage ordinary wellbeing preferences.
Future<void> openNutritionWellnessSettings(BuildContext context,
    {required bool water, required bool adultAuthorized, StkNutritionIntent? intent, bool Function()? sessionIsCurrent}) =>
  BottomActionSheet.open<void>(context: context, showClose: true, builder:(_)=>_WellnessSettings(water:water,adultAuthorized:adultAuthorized,intent:intent,sessionIsCurrent:sessionIsCurrent));

class _WellnessSettings extends ConsumerStatefulWidget {
  const _WellnessSettings({required this.water,required this.adultAuthorized,this.intent,this.sessionIsCurrent});
  final bool Function()? sessionIsCurrent;
  final StkNutritionIntent? intent;
  final bool water, adultAuthorized;
  @override
  ConsumerState<_WellnessSettings> createState()=>_WellnessSettingsState();
}
class _WellnessSettingsState extends ConsumerState<_WellnessSettings> {
  late int target;
  late bool reminders;
  late int hour;
  late int bottle;
  late bool usesReference;
  bool reviewedSuitability=false;
  bool selectedNewReference=false;
  bool get sessionIsCurrent=>widget.sessionIsCurrent?.call()??true;
  late final String openedDay;
  late StepReminderCadence cadence;
  bool hot=false,sweat=false,prolonged=false,restricted=false,busy=false;
  String? error;

  @override
  void initState(){
    super.initState();
    openedDay=SleepDiary.dayKey(DateTime.now());
    final water=ref.read(hydrationPreferencesProvider);
    final steps=ref.read(stepGoalPreferencesProvider);
    target=widget.water?water.targetMl:steps.targetSteps;
    reminders=widget.water?water.reminderEnabled:steps.reminderEnabled;
    hour=water.reminderHour;
    bottle=water.bottleMl;
    usesReference=widget.water?water.usesStkReference:steps.usesStkReference;
    cadence=steps.reminderCadence;
    if(widget.water){
      final today=ref.read(hydrationDayContextProvider);
      if(today.day==SleepDiary.dayKey(DateTime.now())){
        hot=today.hot; sweat=today.sweat; prolonged=today.prolonged;
      }
    }
  }

  Future<void> _save() async {
    if(busy || (widget.water && restricted))return;
    if(!sessionIsCurrent){setState(()=>error='Tu sesión cambió. Vuelve a abrir esta configuración.');return;}
    setState((){busy=true;error=null;});
    try{
      if(selectedNewReference&&usesReference){
        final allowed=ref.read(nutritionAccessStateProvider(widget.adultAuthorized)).canViewNumericNutrition&&
          await NutritionAdultAccessService(Supabase.instance.client).hasVerifiedAccess();
        if(!mounted)return;
        if(!allowed||!sessionIsCurrent||!ref.read(nutritionAccessStateProvider(widget.adultAuthorized)).canViewNumericNutrition){
          setState((){busy=false;error='No pudimos comprobar el acceso actual. Conserva tu meta o vuelve a abrir la configuración.';});return;
        }
      }
      if(!sessionIsCurrent){setState((){busy=false;error='Tu sesión cambió. Vuelve a abrir esta configuración.';});return;}
      bool granted;
      if(widget.water){
        await ref.read(hydrationPreferencesProvider.notifier).configure(
          targetMl:target,reminderEnabled:reminders,reminderHour:hour,bottleMl:bottle,usesStkReference:usesReference);
        if(!mounted||!sessionIsCurrent)return;
        if(openedDay==SleepDiary.dayKey(DateTime.now())) {
          ref.read(hydrationDayContextProvider.notifier).apply(prolonged:prolonged,hot:hot,sweat:sweat);
        }
        ref.read(hydrationProvider.notifier).checkDateAndRefresh();
        granted=await HydrationReminderService.syncNextReminder(
          enabled:reminders,currentMl:ref.read(hydrationProvider).waterMl,
          targetMl:target,reminderHour:hour,requestPermissionIfNeeded:reminders);
      }else{
        await ref.read(stepGoalPreferencesProvider.notifier).configure(
          targetSteps:target,reminderEnabled:reminders,cadence:cadence,usesStkReference:usesReference);
        if(!mounted||!sessionIsCurrent)return;
        ref.read(dailyStepsProvider.notifier).checkDateAndRefresh();
        final steps=ref.read(dailyStepsProvider);
        granted=await StepGoalReminderService.syncToday(
          preferences:ref.read(stepGoalPreferencesProvider),currentSteps:steps.steps,
          lastSyncedAt:steps.lastSyncedAt,requestPermissionIfNeeded:reminders);
      }
      if(!mounted)return;
      if(reminders&&!granted){
        setState((){busy=false;error='Meta guardada. Revisa los permisos de notificaciones del dispositivo.';});
        return;
      }
      Navigator.pop(context);
    }catch(_){
      if(mounted)setState((){busy=false;error='No se pudo completar el guardado o los avisos. Revisa la meta actual.';});
    }
  }

  @override
  Widget build(BuildContext context){
    final colors=AppColors.of(context);
    final ui=AppUiTokens.of(context);
    final now=DateTime.now();
    final unit=ref.watch(settingsProvider.select((s)=>s.weightUnit));
    if(!widget.water)ref.watch(dailyStepsProvider.select((s)=>(s.steps,s.lastSyncedAt,s.deviceSynced)));
    final history=widget.water?null:ref.read(wellnessRepositoryProvider).recentRecordedSteps(days:14);
    final profile=ref.watch(userExperienceProfileProvider).value;
    final age=profile?.ageAt(now);
    final authorized=sessionIsCurrent&&ref.watch(nutritionAccessStateProvider(widget.adultAuthorized)).canViewNumericNutrition;
    final recovery=ref.watch(recoveryProvider);
    final slept=ref.watch(sleepDiaryProvider).minutesFor(now);
    final lowRecovery=(slept!=null && slept<360)||(recovery!=null && !recovery.updatedAt.isAfter(now) &&
      SleepDiary.dayKey(recovery.date)==SleepDiary.dayKey(now) &&
      (recovery.painReported || recovery.energy<=2 || recovery.soreness>=4));
    final recorded=history?.where((e)=>e.deviceSynced&&e.lastSyncedAt!=null &&
      !e.lastSyncedAt!.isAfter(now) && e.dateString.compareTo(SleepDiary.dayKey(now))<0).map((e)=>e.steps).toList()??const <int>[];
    final baseline=WellnessGoalSuggestions.stepsFromBaseline(recorded);
    final stepReference=WellnessReferencePolicy.steps(age:age,adultAuthorized:authorized,
      recordedSteps:recorded,dailyActivity:profile?.dailyActivityLevel,lowRecovery:lowRecovery);
    final body=widget.water&&authorized?
      LatestBodyMeasurements.fromRecords(ref.watch(bodyMeasurementProvider),asOf:now):null;
    final waterReference=WellnessReferencePolicy.hydrationMl(age:age,weightKg:body?.weightKg?.value,
      adultAuthorized:authorized,fluidRestriction:restricted);
    final suggestion=widget.water?(reviewedSuitability?waterReference:null):stepReference;
    final completedMinutes=widget.water?NutritionDailyContext.completedTrainingMinutes(ref.watch(workoutHistoryProvider),now):0;
    final contextGuide=HydrationContextGuidance(prolongedActivity:prolonged||completedMinutes>=60,
      hotEnvironment:hot,heavySweating:sweat,fluidRestriction:restricted);
    return PopScope(canPop:!busy,child:SafeArea(top:false,child:SingleChildScrollView(
      padding:ui.pageInsets(top:0,bottom:ui.cardPadding+MediaQuery.viewInsetsOf(context).bottom),
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
        Text(widget.water?'Hidratación':'Actividad diaria',style:AppTypography.headlineLarge),
        const SizedBox(height:AppSpacing.sm),
        if (authorized) PremiumCard(child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text('Referencia de STK',style:AppTypography.headlineSmall),
          if(widget.water && !reviewedSuitability && !restricted)
            CheckboxListTile(contentPadding:EdgeInsets.zero,
              title:const Text('No tengo indicaciones médicas de limitar líquidos ni necesidades especiales de hidratación.'),
              value:reviewedSuitability,onChanged:busy?null:(v)=>setState(()=>reviewedSuitability=v??false)),
          if(suggestion!=null)...[
            Text(widget.water?'$suggestion ml/día':'$suggestion pasos/día',style:AppTypography.headlineLarge),
            Text(widget.water?'Estimación inicial de líquidos: 30 ml/kg, redondeada a 100 ml. Otras bebidas también cuentan; no es una obligación de beber esa cantidad de agua.':
              baseline!=null?'Basada en la mediana de días anteriores con sensor.':'Punto de partida según tu actividad cotidiana declarada; no es una medición.'),
            if(widget.water && body?.weightKg!=null) Text('Peso utilizado: ${FitnessFormatter.formatMeasuredWeight(body!.weightKg!.value,unit)} · Medidas'),
            if(!restricted) OutlinedButton(onPressed:busy||(!widget.water&&lowRecovery&&suggestion>target)?null:()=>setState((){target=suggestion;usesReference=true;selectedNewReference=true;}),
              child:Text(usesReference&&target==suggestion?'Referencia seleccionada':'Usar referencia de STK')),
          ] else Text(widget.water
            ?'La referencia por peso se muestra solo si es apropiada. Conserva tu meta o revisa tus necesidades con un profesional.'
            :'Sin suficiente información para sugerir una meta. Completa tu actividad cotidiana en Perfil o conserva la actual.'),
        ])),
        SizedBox(height:ui.itemGap),
        if(!authorized) Text(widget.water?'Bebe según tu sed y distribuye los líquidos durante el día.':'Elige movimiento agradable y sostenible. No necesitas alcanzar una cifra para compensar alimentos.'),
        Text(widget.water?'Mi meta personal de agua':'Mi meta personal de pasos',style:AppTypography.bodySmall),
        Text(widget.water?'$target ml/día':'$target pasos/día',style:AppTypography.headlineLarge),
        Text(usesReference?'Referencia elegida · no se actualiza sin confirmar':'Meta personalizada',style:AppTypography.bodySmall),
        Slider(value:target.toDouble().clamp(1000.0,widget.water?5000.0:50000.0).toDouble(),min:1000,max:widget.water?5000:50000,
          divisions:widget.water?40:98,onChanged:busy||restricted?null:(v)=>setState((){target=v.round();usesReference=false;selectedNewReference=false;})),
        if(widget.water)...[
          if(completedMinutes>0) Text('Entrenamiento registrado hoy: $completedMinutes min.'),
          ExpansionTile(tilePadding:EdgeInsets.zero,title:const Text('Contexto de hoy'),
            subtitle:const Text('Entrenamiento, calor y sudoración'),
            children:[
              CheckboxListTile(contentPadding:EdgeInsets.zero,title:const Text('Actividad prolongada'),value:prolonged||completedMinutes>=60,onChanged:busy||completedMinutes>=60?null:(v)=>setState(()=>prolonged=v??false)),
              CheckboxListTile(contentPadding:EdgeInsets.zero,title:const Text('Ambiente caluroso'),value:hot,onChanged:busy?null:(v)=>setState(()=>hot=v??false)),
              CheckboxListTile(contentPadding:EdgeInsets.zero,title:const Text('Sudoración elevada'),value:sweat,onChanged:busy?null:(v)=>setState(()=>sweat=v??false)),
              Text(contextGuide.guidance,style:AppTypography.bodySmall),
              for(final advice in contextGuide.practicalAdvice) Padding(padding:const EdgeInsets.only(top:8),child:Text(advice,style:AppTypography.bodySmall)),
              if(authorized && !restricted) TextButton(onPressed:busy?null:()=>showSweatLossReference(context), child:const Text('Estimar pérdidas durante una sesión')),
              const Text('El agua del entrenamiento ya cuenta en el total de hoy. No sumamos cantidades fijas por casilla.'),
            ]),
          CheckboxListTile(contentPadding:EdgeInsets.zero,title:const Text('Tengo indicación médica de limitar líquidos'),value:restricted,onChanged:busy?null:(v)=>setState((){restricted=v??false;if(restricted)reviewedSuitability=false;})),
          if(restricted)Text(contextGuide.guidance,style:AppTypography.bodySmall),
          Text('Mi botella de entrenamiento: $bottle ml',style:AppTypography.bodyMedium),
          Slider(value:bottle.toDouble(),min:100,max:2000,divisions:19,
            onChanged:busy?null:(v)=>setState(()=>bottle=v.round())),
        ]else...[
          Text(WellnessReferencePolicy.activityContext(authorized?widget.intent:null,lowRecovery:lowRecovery)),
          const Text('La meta es una referencia personal, no una obligación ni una forma de compensar comida.'),
        ],
        const Divider(),
        SwitchListTile.adaptive(contentPadding:EdgeInsets.zero,title:const Text('Recordatorios'),
          value:reminders,onChanged:busy?null:(v)=>setState(()=>reminders=v)),
        if(reminders && widget.water) AppSelectFormField<int>(
          value:hour,decoration:const InputDecoration(labelText:'Horario'),
          items:[for(var h=6;h<=22;h++)DropdownMenuItem(value:h,child:Text('${h.toString().padLeft(2,'0')}:00'))],
          onChanged:busy?null:(v)=>setState(()=>hour=v??hour)),
        if(reminders && !widget.water) AppSelectFormField<StepReminderCadence>(
          value:cadence,decoration:const InputDecoration(labelText:'Frecuencia'),
          items:const [
            DropdownMenuItem(value:StepReminderCadence.gentle,child:Text('Suave · 20:00')),
            DropdownMenuItem(value:StepReminderCadence.balanced,child:Text('17:30 y 20:30')),
          ],onChanged:busy?null:(v)=>setState(()=>cadence=v??cadence)),
        const SizedBox(height:AppSpacing.md),
        if(error!=null)Text(error!,style:TextStyle(color:colors.error)),
        if(busy)const LinearProgressIndicator(),
        FilledButton(onPressed:busy||!sessionIsCurrent||(widget.water&&restricted)?null:_save,child:const Text('Guardar configuración')),
      ]),
    )));
  }
}
