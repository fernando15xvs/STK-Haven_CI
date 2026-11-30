import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:core/domain/models/nutrition_goal_plan.dart';
import 'package:core/domain/models/nutrition_intelligence.dart';
import 'package:core/features/nutrition/application/nutrition_daily_context.dart';
import 'package:core/features/nutrition/application/nutrition_review_policy.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:core/features/nutrition/application/nutrition_access_state.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart' show progressObservationClockProvider;
import 'package:core/features/nutrition/application/stk_age_aware_nutrition_plans.dart';
import 'package:core/features/nutrition/data/nutrition_development_config.dart';
import 'package:core/features/home/application/wellness_provider.dart';
import 'package:core/features/progress/application/body_measurement_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:core/features/recovery/application/sleep_diary.dart';
import 'package:gym_tracker/core/theme/app_ui_styles.dart';
import 'package:gym_tracker/core/theme/components/action_navigation_group.dart';
import 'nutrition_wellness_settings.dart';
import 'package:gym_tracker/features/home/presentation/widgets/recovery_history_sheet.dart';
import 'package:gym_tracker/features/home/presentation/widgets/home_sleep_card.dart';

class NutritionPlanOverview extends StatelessWidget {
  const NutritionPlanOverview({super.key,required this.plan,required this.goal,required this.onReview,required this.onMacros,this.goalHeader,this.showMacros=true});
  final NutritionGoalPlan? plan;
  final EnergyGoal goal;
  final VoidCallback onReview;
  final ValueChanged<NutritionGoalPlan> onMacros;
  final Widget? goalHeader;
  final bool showMacros;
  @override
  Widget build(BuildContext context) {
    final colors=Theme.of(context).colorScheme;
    final plan=this.plan;
    final matches = plan?.goal == goal;
    final active = plan?.isPaused == false && matches;
    final text = Theme.of(context).textTheme;
    final ui=AppUiTokens.of(context);
    final example = plan != null && active && showMacros && plan.ageYears >= 19
      ? (plan.customMacros ?? TrainingMacroExample.calculate(AdultEnergyProfile(ageYears: plan.ageYears, weightKg: plan.weightKg,
          heightCm: plan.heightCm, equationSex: plan.equationSex, activityLevel: plan.activityLevel, goal: plan.goal), plan.estimate))
      : null;
    return PremiumCard(
      key: const ValueKey('nutrition_mobile_adult_plan'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (goalHeader != null) ...[goalHeader!, const Divider()],
          Row(children: [
            Icon(Icons.local_fire_department_outlined, color: colors.primary),
            SizedBox(width:ui.itemGap),
            Expanded(child:Text('Plan energético',style:text.titleMedium?.copyWith(color:colors.onSurface))),
          ]),
          SizedBox(height:ui.itemGap),
          Text(plan != null && active ? '${plan.estimate.targetLow}–${plan.estimate.targetHigh} kcal/día'
            : plan == null ? 'Configura tu plan'
            : plan.isPaused ? 'Plan en pausa' : 'Nuevo objetivo por confirmar',
            style:text.headlineSmall),
          SizedBox(height:ui.itemGap/2),
          Text(plan != null && active ? 'Referencia guardada · ${DateFormat('dd/MM').format(plan.savedAt)}'
            : plan != null && !matches ? 'El plan anterior se conserva hasta que confirmes otro.'
            : 'Estimación orientativa, no prescripción.',
            style:text.bodySmall?.copyWith(color:colors.onSurface)),
          if (example != null) ...[
            SizedBox(height: ui.itemGap),
            Wrap(spacing:ui.sectionGap,runSpacing:ui.itemGap,children: [
              for (final item in [('Proteínas',example.proteinG),('Carbohidratos',example.carbsG),('Grasas',example.fatG)])
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(item.$1, style: text.bodySmall), Text('${item.$2} g', style: text.titleMedium),
                ]),
            ]),
            Text(plan?.customMacros != null ? 'Distribución personalizada' : 'Distribución orientativa', style: text.bodySmall),
          ],
          if(NutritionDevelopmentConfig.enabled)
            Text('Acceso privado de pruebas',style:text.labelSmall?.copyWith(color:colors.onSurface)),
          SizedBox(height:ui.itemGap),
          if (plan != null || goalHeader == null) FilledButton.icon(
            key: const ValueKey('nutrition_mobile_review_adult_plan'),
            onPressed: onReview,
            icon:const Icon(Icons.tune_rounded),
            label:Text(plan==null?'Calcular mi objetivo':'Mi plan')),
          if(plan!=null && active && showMacros && plan.ageYears>=19) ...[
            const Divider(),
            TextButton.icon(onPressed:()=>onMacros(plan),
              icon:const Icon(Icons.donut_small_outlined),label:const Text('Ver macronutrientes')),
          ],
        ]),
    );
  }
}

/// Recovery records do not depend on permission to calculate nutrition.
class WellbeingRecoveryLinks extends StatelessWidget {
  const WellbeingRecoveryLinks({super.key});
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text('Recuperación',style:Theme.of(context).textTheme.titleLarge),
      SizedBox(height:ui.itemGap),
      ActionNavigationGroup(children:[
        ActionNavigationTile(key:const ValueKey('wellbeing_recovery_history'),icon:Icons.favorite_outline_rounded,
          title:'Recuperación',subtitle:'Check-ins y rendimiento',
          onTap:()=>Navigator.of(context).push<void>(MaterialPageRoute<void>(builder:(_)=>const RecoveryHistoryPage()))),
        ActionNavigationTile(key:const ValueKey('wellbeing_sleep_history'),icon:Icons.bedtime_outlined,
          title:'Sueño',subtitle:'Evolución, historial y ajustes',onTap:()=>showSleepHistoryPage(context)),
      ]),
    ]);
  }
}

class NutritionWellnessOverview extends ConsumerWidget {
  const NutritionWellnessOverview({super.key,required this.intent,required this.adultAuthorized,required this.onHistory,
    this.sessionIsCurrent});
  final StkNutritionIntent intent;
  final bool adultAuthorized;
  final VoidCallback onHistory;
  final bool Function()? sessionIsCurrent;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final water=ref.watch(hydrationPreferencesProvider);
    final steps=ref.watch(stepGoalPreferencesProvider);
    final ui=AppUiTokens.of(context);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text('Hidratación y actividad',style:Theme.of(context).textTheme.titleLarge),
      SizedBox(height:ui.itemGap),
      ActionNavigationGroup(children:[
        ActionNavigationTile(key:const ValueKey('nutrition_water_settings'),
          icon:Icons.water_drop_outlined,title:'Hidratación',
          subtitle:'${water.targetMl} ml/día · ${water.usesStkReference?"Referencia elegida":"Meta personal"}',
          onTap:()=>openNutritionWellnessSettings(context,water:true,adultAuthorized:adultAuthorized,intent:intent,sessionIsCurrent:sessionIsCurrent)),
        ActionNavigationTile(key:const ValueKey('nutrition_steps_settings'),
          icon:Icons.directions_walk_outlined,title:'Actividad diaria',
          subtitle:'${steps.targetSteps} pasos · ${steps.usesStkReference?"Referencia elegida":"Meta personal"}',
          onTap:()=>openNutritionWellnessSettings(context,water:false,adultAuthorized:adultAuthorized,intent:intent,sessionIsCurrent:sessionIsCurrent)),
        if(water.goalChanges.isNotEmpty || steps.goalChanges.isNotEmpty)
          ActionNavigationTile(icon:Icons.history_rounded,title:'Cambios de mis metas',
            onTap:onHistory),
      ]),
    ]);
  }
}

class NutritionFollowUp extends ConsumerWidget {
  const NutritionFollowUp({super.key,required this.plan,required this.adultAuthorized,
    required this.onOpen,required this.onReview,this.onMeasurements,this.onProfile,
    this.onPerformance,this.onRecovery,this.detailed=false});
  final NutritionGoalPlan? plan;
  final bool adultAuthorized,detailed;
  final VoidCallback onOpen,onReview;
  final VoidCallback? onMeasurements,onProfile,onPerformance,onRecovery;

  static String headline(NutritionReviewStatus status)=>switch(status){
    NutritionReviewStatus.unavailable=>'Orientación no disponible',
    NutritionReviewStatus.noPlan=>'Configura tu objetivo',
    NutritionReviewStatus.paused=>'Plan en pausa',
    NutritionReviewStatus.missingInputs=>'Faltan datos para revisar',
    NutritionReviewStatus.reviewDue=>'Conviene revisar tu plan',
    NutritionReviewStatus.collecting=>'Recopilando información',
    NutritionReviewStatus.keepPlan=>'Conserva tu plan',
  };
  static String description(NutritionReviewStatus status)=>switch(status){
    NutritionReviewStatus.unavailable=>'Completa la comprobación de acceso en Nutrición.',
    NutritionReviewStatus.noPlan=>'Primero confirma una referencia nutricional.',
    NutritionReviewStatus.paused=>'Tu referencia se conserva. Decide cuándo retomarla.',
    NutritionReviewStatus.missingInputs=>'Revisa los datos de Perfil y Medidas antes de recalcular.',
    NutritionReviewStatus.reviewDue=>'Hay motivos para consultar el cálculo, no para cambiarlo automáticamente.',
    NutritionReviewStatus.collecting=>'Todavía falta evidencia suficiente para interpretar tu evolución.',
    NutritionReviewStatus.keepPlan=>'No hay motivos detectados para modificar la referencia. Esto no confirma por sí solo que sea adecuada.',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authorized=ref.watch(nutritionAccessStateProvider(adultAuthorized)).canViewNumericNutrition;
    if(!authorized)return const SizedBox.shrink();
    final now=ref.watch(progressObservationClockProvider);
    final records=ref.watch(bodyMeasurementProvider);
    ref.watch(dailyStepsProvider.select((s)=>(s.steps,s.lastSyncedAt,s.deviceSynced)));
    final review=NutritionReview.evaluate(adultAuthorized:authorized,plan:plan,
      profile:ref.watch(userExperienceProfileProvider).value,records:records,
      steps:ref.read(wellnessRepositoryProvider).recentRecordedSteps(days:14),
      sessions:ref.watch(workoutHistoryProvider),sleep:ref.watch(sleepDiaryProvider),
      recovery:ref.watch(recoveryProvider),now:now);
    return NutritionReviewContent(review:review,hasActivePlan:plan!=null&&!plan!.isPaused,
      hasPlan:plan!=null,detailed:detailed,onOpen:onOpen,onReview:onReview,
      onMeasurements:onMeasurements,onProfile:onProfile,onPerformance:onPerformance,onRecovery:onRecovery);
  }
}

/// Presentation only; the review itself is calculated by the shared Core policy.
class NutritionReviewContent extends StatelessWidget {
  const NutritionReviewContent({super.key,required this.review,required this.hasPlan,
    required this.hasActivePlan,required this.detailed,required this.onOpen,required this.onReview,
    this.onMeasurements,this.onProfile,this.onPerformance,this.onRecovery});
  final NutritionReview review;
  final bool hasPlan,hasActivePlan,detailed;
  final VoidCallback onOpen,onReview;
  final VoidCallback? onMeasurements,onProfile,onPerformance,onRecovery;
  @override
  Widget build(BuildContext context) {
    if(review.status==NutritionReviewStatus.unavailable)return const SizedBox.shrink();
    final ui=AppUiTokens.of(context);
    if(!detailed)return ActionNavigationGroup(children:[
      ActionNavigationTile(key:const ValueKey('nutrition_review_open'),icon:Icons.event_outlined,
        title:'Revisión nutricional',subtitle:NutritionFollowUp.headline(review.status),onTap:onOpen),
    ]);
    final text=Theme.of(context).textTheme;
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Estado de mi plan',style:text.bodySmall),
        Text(NutritionFollowUp.headline(review.status),key:const ValueKey('nutrition_review_status'),style:text.headlineSmall),
        SizedBox(height:ui.itemGap),
        Text(NutritionFollowUp.description(review.status)),
        if(review.due)const Text('• Llegó la fecha de revisión que elegiste.'),
        if(review.measurementsChanged)const Text('• Cambiaron datos de Medidas utilizados en el plan.'),
        if(review.profileChanged)const Text('• Cambiaron datos de Perfil utilizados en el plan.'),
        if(review.activityDiffers)const Text('• La referencia de actividad observada difiere de la que confirmaste.'),
      ])),
      if(hasActivePlan)...[
        SizedBox(height:ui.sectionGap),
        Text('Información disponible',style:text.titleLarge),
        SizedBox(height:ui.itemGap),
        ActionNavigationGroup(children:[
          ActionNavigationTile(icon:Icons.monitor_weight_outlined,title:'Medidas',
            subtitle:!review.hasMeasurements?'Faltan datos del cálculo':review.hasWeightEvidence?'Hay registros suficientes para comparar dos semanas':'Aún no hay suficientes días para interpretar la evolución',
            onTap:onMeasurements),
          ActionNavigationTile(icon:Icons.person_outline,title:'Actividad habitual y Perfil',
            subtitle:review.hasActivityEvidence?'Hay una referencia de actividad registrada':'Falta evidencia suficiente de actividad',
            onTap:onProfile),
          ActionNavigationTile(icon:Icons.fitness_center_outlined,title:'Rendimiento',
            subtitle:review.hasTrainingEvidence?'Hay entrenamiento registrado recientemente':'Sin actividad de entrenamiento registrada en el período',
            onTap:onPerformance),
          ActionNavigationTile(icon:Icons.bedtime_outlined,title:'Recuperación',
            subtitle:review.recoveryNeedsAttention?'Prioriza descanso y alimentación suficiente':review.hasRecoveryEvidence?'Hay información reciente':'Sin información de hoy',
            onTap:onRecovery),
        ]),
        SizedBox(height:ui.itemGap),
        Text('Una medición aislada, una mala noche o una sesión perdida no justifican por sí solas cambiar calorías. No evaluamos el éxito del plan únicamente por el peso.',
          style:text.bodySmall),
      ],
      SizedBox(height:ui.sectionGap),
      FilledButton(onPressed:onReview,child:Text(hasPlan?'Consultar mi plan':'Configurar mi plan')),
    ]);
  }
}
