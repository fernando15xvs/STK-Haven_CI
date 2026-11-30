part of 'nutrition_intelligence_page.dart';

mixin _NutritionEnergyPresentation on _NutritionPageStateBase {
  @override
  Widget _buildEnergyPlanner(ColorScheme colors) {
    final measurementRecords=ref.watch(bodyMeasurementProvider);
    final now=DateTime.now();
    final unit=ref.watch(settingsProvider.select((s)=>s.weightUnit));
    final body = LatestBodyMeasurements.fromRecords(measurementRecords,asOf:now);
    final trend=NutritionWeightTrend.fromRecords(measurementRecords,asOf:now);
    final dateFormat = DateFormat('dd/MM/yyyy');
    final sourceIds = body.fingerprint;
    final demographic = ref.watch(userExperienceProfileProvider).value;
    final permittedDemographics=demographic?.optionalDemographicsConsented==true
      ?demographic:null;
    final recordedSessions=ref.watch(workoutHistoryProvider);
    final activitySuggestion=AdultActivitySuggestionPolicy.suggest(
      recordedSteps:ref.read(wellnessRepositoryProvider)
        .recentRecordedSteps(days:14),
      sessions:recordedSessions,
      now:DateTime.now(),
    );
    final review=_activePlan==null?null:
      NutritionPlanMeasurementReview.compare(_activePlan!,body);
    final ui = AppUiTokens.of(context);
    final DailyActivityLevel? daily = demographic?.dailyActivityLevel;
    if (widget.mobileCompactLayout && !_editingMobilePlan && _activePlan != null) {
      final plan = _activePlan!;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PremiumCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(plan.isPaused ? 'Plan en pausa' : 'Plan guardado', style: Theme.of(context).textTheme.titleMedium),
          Text(StkAgeAwareNutritionPlans.label(_intentFor(plan.goal)), style: Theme.of(context).textTheme.headlineSmall),
          Text('${plan.estimate.targetLow}–${plan.estimate.targetHigh} kcal/día', style: Theme.of(context).textTheme.headlineMedium),
          Text('Referencia del ${dateFormat.format(plan.savedAt)}', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          if (demographic?.trainingExperience != TrainingExperience.beginner)
            Text('Mantenimiento estimado: ${plan.estimate.maintenanceLow}–${plan.estimate.maintenanceHigh} kcal/día'),
          if (demographic?.trainingExperience == TrainingExperience.beginner)
            const Text('Una referencia para orientarte. Puedes revisarla cuando cambien tus datos.'),
          if (plan.isPaused) TextButton(onPressed: () => _togglePlanPaused(plan), child: const Text('Retomar objetivo')),
          if (plan.ageYears >= 19 && !plan.isPaused) TextButton.icon(
            onPressed: () => _showAdultMacroGuide(plan.estimate, savedPlan: plan),
            icon: const Icon(Icons.donut_small_outlined), label: const Text('Macronutrientes')),
        ])),
        SizedBox(height: ui.sectionGap),
        ActionNavigationGroup(children: [
          ActionNavigationTile(icon: Icons.monitor_weight_outlined, title: 'Datos de Medidas',
            subtitle: '${FitnessFormatter.formatMeasuredWeight(plan.weightKg,unit)} · ${plan.heightCm.toStringAsFixed(1)} cm',
            onTap: widget.onOpenMeasurements),
          ActionNavigationTile(icon: Icons.person_outline, title: 'Perfil',
            subtitle: daily == null ? 'Actividad cotidiana sin indicar' : dailyActivityLabel(daily),
            onTap: widget.onOpenProfile == null ? null : () async { await widget.onOpenProfile!(); }),
        ]),
        if (review?.needsReview == true || (activitySuggestion != null && activitySuggestion.level != plan.activityLevel)) ...[
          SizedBox(height: ui.itemGap),
          Text(review?.needsReview == true ? 'Tus medidas cambiaron. Revisa el cálculo.' : 'Tu historial sugiere otra actividad total. Revisa el cálculo.',
            style: Theme.of(context).textTheme.bodyMedium),
        ],
        SizedBox(height: ui.itemGap),
        FilledButton.icon(onPressed: () => setState(() {
          _editingMobilePlan=true; _activity=plan.activityLevel; _invalidateEnergyDraft();
        }), icon: const Icon(Icons.tune_rounded), label: const Text('Actualizar mi plan')),
        SizedBox(height: ui.sectionGap),
        ActionNavigationGroup(children: [
          ActionNavigationTile(icon: Icons.event_outlined, title: 'Próxima revisión',
            subtitle: plan.nextReviewAt == null ? 'Sin fecha' : dateFormat.format(plan.nextReviewAt!),
            onTap: () => _chooseReviewInterval(plan)),
          ActionNavigationTile(icon: Icons.history_rounded, title: 'Planes anteriores', onTap: _showPreviousPlans),
          if (!plan.isPaused) ActionNavigationTile(icon: Icons.pause_circle_outline, title: 'Pausar plan', onTap: () => _togglePlanPaused(plan)),
          ActionNavigationTile(icon: Icons.more_horiz, title: 'Administrar plan', onTap: _confirmRemoveEnergyPlan),
        ]),
        ExpansionTile(initiallyExpanded: demographic?.trainingExperience == TrainingExperience.advanced, title: const Text('Origen del cálculo'), children: [
          if (demographic?.trainingExperience == TrainingExperience.beginner)
            Text('Mantenimiento estimado: ${plan.estimate.maintenanceLow}–${plan.estimate.maintenanceHigh} kcal/día'),
          Text('Peso y altura registrados en Medidas: ${dateFormat.format(plan.weightRecordedAt)} y ${dateFormat.format(plan.heightRecordedAt)}.'),
          Text('Edad: ${plan.ageYears} · actividad total: ${plan.activityLevel.name}.'),
          Text('Método: ${plan.estimate.method}. Versión: ${plan.formulaVersion}.'),
        ]),
      ]);
    }
    return PremiumCard(
      key:_energyFormKey,
      padding:EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(AppUiTokens.of(context).cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.local_fire_department_outlined, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.mobileCompactLayout ? 'Revisar cálculo' : 'Plan energético para adultos',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800, fontVariations: const [FontVariation('wght', 800)]),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'STK Haven muestra un rango de referencia, no una cifra “perfecta”. '
              'Los ajustes son graduales y no sustituyen orientación profesional.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            if (widget.mobileCompactLayout) ActionNavigationGroup(children: [
              ActionNavigationTile(icon: Icons.person_outline, title: 'Datos de Perfil',
                subtitle: permittedDemographics?.ageAt(now) == null || permittedDemographics?.equationSexForEnergy == null || daily == null
                  ? 'Revisar datos faltantes' : '${permittedDemographics!.ageAt(now)} años · ${dailyActivityLabel(daily)}',
                onTap: widget.onOpenProfile == null ? null : () async {
                  await widget.onOpenProfile!();
                  if (mounted) setState(_invalidateEnergyDraft);
                }),
            ]) else Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: TextField(
                    controller: _ageController,
                    keyboardType: TextInputType.number,
                    inputFormatters:const [NumericDraftFormatter(integer:true)],
                    textInputAction:TextInputAction.done,
                    onChanged:(_)=>setState(_invalidateEnergyDraft),
                    decoration: InputDecoration(
                      labelText: 'Edad',
                      hintText: permittedDemographics?.ageAt(DateTime.now())
                        ?.toString(),
                      helperText: 'De Perfil o para este cálculo.',
                      helperMaxLines: 3,
                    ),
                  ),
                ),

              ],
            ),
            const SizedBox(height: 12),
            Container(
              key: const ValueKey('nutrition_measurements_source'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Datos de Medidas',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(
                    body.weightKg == null
                        ? 'Peso: falta un registro válido'
                        : 'Peso: ${FitnessFormatter.formatMeasuredWeight(body.weightKg!.value,unit)} · '
                            '${dateFormat.format(body.weightKg!.recordedAt)}',
                  ),
                  Text(
                    body.heightCm == null
                        ? 'Altura: falta un registro válido'
                        : 'Altura: ${body.heightCm!.value.toStringAsFixed(1)} cm · '
                            '${dateFormat.format(body.heightCm!.recordedAt)}',
                  ),
                  if (widget.onOpenMeasurements != null)
                    TextButton.icon(
                      onPressed: widget.onOpenMeasurements,
                      icon: const Icon(Icons.straighten_rounded),
                      label: const Text('Actualizar en Medidas'),
                    ),
                ],
              ),
            ),
            if (_energyEstimate != null &&
                _calculationMeasurementIds != sourceIds)
              Text(
                'Hay medidas más recientes o modificadas. '
                'El resultado anterior no se actualizará sin tu confirmación.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant),
              ),
            const SizedBox(height: 12),
            if (!widget.mobileCompactLayout) DropdownButtonFormField<EnergyEquationSex>(
              key: ValueKey('energy_equation_${_equationSex?.name ?? permittedDemographics?.equationSexForEnergy?.name ?? 'none'}'),
              initialValue: _equationSex ??
                permittedDemographics?.equationSexForEnergy,
              decoration: const InputDecoration(
                labelText: 'Parámetro fisiológico de la ecuación',
                helperText: 'Solo para estimar energía; no define tu identidad.',
                helperMaxLines: 3,
              ),
              items: const [
                DropdownMenuItem(
                  value: EnergyEquationSex.female,
                  child: Text('Femenino'),
                ),
                DropdownMenuItem(
                  value: EnergyEquationSex.male,
                  child: Text('Masculino'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() {
                  _equationSex = value;
                  _invalidateEnergyDraft();
                });
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<EnergyActivityLevel>(
              key:ValueKey('nutrition_activity_${_activity?.name ?? 'none'}'),
              initialValue: _activity,
              hint: const Text('Selecciona tu actividad'),
              decoration: const InputDecoration(
                labelText: 'Actividad total',
                helperText: 'Incluye tus entrenamientos y el movimiento cotidiano.',
                helperMaxLines: 3,
              ),
              items: const [
                DropdownMenuItem(
                  value: EnergyActivityLevel.sedentary,
                  child: Text('Baja'),
                ),
                DropdownMenuItem(
                  value: EnergyActivityLevel.light,
                  child: Text('Ligera'),
                ),
                DropdownMenuItem(
                  value: EnergyActivityLevel.moderate,
                  child: Text('Moderada'),
                ),
                DropdownMenuItem(
                  value: EnergyActivityLevel.high,
                  child: Text('Alta'),
                ),
                DropdownMenuItem(
                  value: EnergyActivityLevel.veryHigh,
                  child: Text('Muy alta'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() {
                  _activity = value;
                  _invalidateEnergyDraft();
                });
              },
            ),
            if(activitySuggestion case final suggested?) ...[
              const SizedBox(height:6),
              Text('Sugerencia orientativa: ${suggested.label}. '
                'Basada en ${suggested.recordedStepDays} días con sensor '
                'y ${suggested.recordedTrainingDays} días con sesiones '
                'completadas. No suma el entrenamiento a los pasos '
                'ni conoce toda tu actividad diaria.',
                key:const ValueKey('nutrition_activity_evidence'),
                style:Theme.of(context).textTheme.bodySmall?.copyWith(
                  color:colors.onSurfaceVariant)),
              Align(alignment:Alignment.centerLeft,
                child:TextButton.icon(
                  key:const ValueKey('nutrition_activity_suggest_apply'),
                  onPressed:_activity==suggested.level?null:()=>setState((){
                    _activity=suggested.level;
                    _invalidateEnergyDraft();
                  }),
                  icon:const Icon(Icons.fact_check_outlined),
                  label:const Text('Usar sugerencia y revisar'),
                )),
            ] else
              Padding(
                padding:const EdgeInsets.only(top:6),
                child:Text('Sin 7 días de lecturas del sensor y 2 días '
                  'de entrenamiento completado no sugerimos un nivel '
                  'personalizado. Puedes elegirlo manualmente.',
                  key:const ValueKey('nutrition_activity_no_evidence'),
                  style:Theme.of(context).textTheme.bodySmall?.copyWith(
                    color:colors.onSurfaceVariant)),
              ),
            if(demographic?.trainingDaysPerWeek case final days?)
              Padding(
                padding:const EdgeInsets.only(top:6),
                child:Text('Tu perfil indica $days días de entrenamiento a la '
                  'semana. Eso no determina por sí solo tu actividad diaria; '
                  'selecciona el nivel que mejor te represente.',
                  style:Theme.of(context).textTheme.bodySmall?.copyWith(
                    color:colors.onSurfaceVariant)),
              ),
            const SizedBox(height: 12),
            if(widget.mobileCompactLayout)
              Text('Objetivo: ${StkAgeAwareNutritionPlans.label(_intentFor(_goal))}',style:Theme.of(context).textTheme.titleMedium)
            else DropdownButtonFormField<EnergyGoal>(
              value: _goal,
              decoration: const InputDecoration(labelText: 'Objetivo'),
              items: const [
                DropdownMenuItem(
                  value: EnergyGoal.maintenance,
                  child: Text('Mantenimiento'),
                ),
                DropdownMenuItem(
                  value: EnergyGoal.gradualLoss,
                  child: Text('Ajuste gradual hacia pérdida'),
                ),
                DropdownMenuItem(
                  value: EnergyGoal.gradualGain,
                  child: Text('Ajuste gradual hacia ganancia'),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;
                _chooseStkGoal(switch (value) {
                  EnergyGoal.maintenance => StkNutritionIntent.maintenance,
                  EnergyGoal.gradualGain => StkNutritionIntent.volume,
                  EnergyGoal.gradualLoss => StkNutritionIntent.deficit,
                });
              },
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _calculateEnergy,
              icon: const Icon(Icons.calculate_outlined),
              label: const Text('Calcular rango'),
            ),
            if (widget.mobileCompactLayout && _message != null) Padding(
              padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_message!, style: TextStyle(color: colors.error))),
            if (_energyEstimate case final estimate?) ...[
              const SizedBox(height: 16),
              _EnergyResultCard(estimate: estimate),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key:const ValueKey('nutrition_adult_macro_guide'),
                onPressed:()=>_showAdultMacroGuide(estimate),
                icon:const Icon(Icons.donut_small_outlined),
                label:const Text('Consultar macros de referencia (opcional)'),
              ),
              const SizedBox(height:8),
              FilledButton.icon(
                onPressed: _saveEnergyPlan,
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('Guardar este plan'),
              ),
            ],
            if (!widget.mobileCompactLayout) ...[
            if (_activePlan case final plan?) ...[
              const SizedBox(height: 16),
              Text('Mi plan guardado',
                style:Theme.of(context).textTheme.titleMedium),
              Text(plan.isPaused
                  ? 'Sin objetivo activo · plan pausado'
                  : 'Objetivo: ${plan.estimate.targetLow}–'
                    '${plan.estimate.targetHigh} kcal estimadas',
                style:Theme.of(context).textTheme.bodyMedium),
              Text('Guardado el ${DateFormat('dd/MM/yyyy').format(plan.savedAt)}. '
                'Peso ${FitnessFormatter.formatMeasuredWeight(plan.weightKg,unit)} y altura '
                '${plan.heightCm.toStringAsFixed(1)} cm de Medidas.',
                style:Theme.of(context).textTheme.bodySmall?.copyWith(
                  color:colors.onSurfaceVariant)),
              ExpansionTile(
                key:const ValueKey('nutrition_plan_snapshot_details'),
                tilePadding:EdgeInsets.zero,
                title:const Text('Origen de mi cálculo'),
                children:[
                  Text('Peso: ${FitnessFormatter.formatMeasuredWeight(plan.weightKg,unit)}, '
                    'registro del ${dateFormat.format(plan.weightRecordedAt)}. '
                    'Altura: ${plan.heightCm.toStringAsFixed(1)} cm, '
                    'registro del ${dateFormat.format(plan.heightRecordedAt)}.'),
                  const SizedBox(height:6),
                  Text('Edad indicada: ${plan.ageYears} años · '
                    'actividad: ${plan.activityLevel.name} · '
                    'objetivo: ${plan.goal.name}.'),
                  const SizedBox(height:6),
                  Text('Método: ${plan.estimate.method}. '
                    'Versión de fórmula: ${plan.formulaVersion}.'),
                  const SizedBox(height:6),
                  Text(plan.accessCheckedAt==null
                    ?'El registro anterior no conservaba fecha de '
                      'comprobación de acceso adulto.'
                    :'Acceso adulto consultado en servidor al guardar: '
                      '${DateFormat('dd/MM/yyyy HH:mm').format(plan.accessCheckedAt!.toLocal())}. '
                      'Esto no concede ni mantiene un permiso actual.'),
                  const SizedBox(height:8),
                ],
              ),
              if(review!=null && review.needsReview) ...[
                const SizedBox(height:8),
                Text(review.canRecalculate
                  ?'Tus registros de Medidas cambiaron desde que guardaste '
                    'este plan. Puedes revisar un nuevo cálculo; el plan '
                    'anterior no se modificará hasta que lo guardes.'
                  :'Faltan medidas válidas para revisar el plan. '
                    'El plan guardado se conserva sin cambios.',
                  style:Theme.of(context).textTheme.bodySmall?.copyWith(
                    color:colors.onSurfaceVariant)),
                if(review.canRecalculate)
                  TextButton.icon(
                    key:const ValueKey('nutrition_review_changed_measures'),
                    onPressed:()=>_preparePlanReview(plan),
                    icon:const Icon(Icons.refresh_rounded),
                    label:const Text('Recalcular con Medidas actuales'),
                  )
                else if(widget.onOpenMeasurements!=null)
                  TextButton.icon(
                    onPressed:widget.onOpenMeasurements,
                    icon:const Icon(Icons.straighten_outlined),
                    label:const Text('Registrar medidas faltantes'),
                  ),
              ],
              if(plan.nextReviewAt!=null)
                Text('Revisión voluntaria: '
                  '${DateFormat('dd/MM/yyyy').format(plan.nextReviewAt!)}. '
                  'Nunca actualiza calorías por sí sola.',
                  style:Theme.of(context).textTheme.bodySmall?.copyWith(
                    color:colors.onSurfaceVariant)),
              Wrap(spacing:8,runSpacing:6,children:[
                TextButton.icon(
                  key:const ValueKey('nutrition_pause_resume_plan'),
                  onPressed:()=>_togglePlanPaused(plan),
                  icon:Icon(plan.isPaused?Icons.play_circle_outline:
                    Icons.pause_circle_outline),
                  label:Text(plan.isPaused?'Retomar objetivo':
                    'Pausar objetivo'),
                ),
                TextButton.icon(
                  key:const ValueKey('nutrition_review_plan'),
                  onPressed:()=>_chooseReviewInterval(plan),
                  icon:const Icon(Icons.event_outlined),
                  label:const Text('Programar revisión'),
                ),
                TextButton.icon(
                  onPressed:()=>_confirmRemoveEnergyPlan(),
                  icon:const Icon(Icons.delete_outline),
                  label:const Text('Quitar plan'),
                ),
              ]),
            ],
            ],
            if(trend!=null) ...[
              if (!widget.mobileCompactLayout) ...[
              const SizedBox(height:12),
              const Divider(),
              Text('Cambio entre registros de Medidas',
                style:Theme.of(context).textTheme.titleMedium),
              const SizedBox(height:6),
              Text(
                '${dateFormat.format(trend.previousDate)}: '
                '${FitnessFormatter.formatMeasuredWeight(trend.previousWeightKg,unit)} · '
                '${dateFormat.format(trend.latestDate)}: '
                '${FitnessFormatter.formatMeasuredWeight(trend.latestWeightKg,unit)}',
                style:Theme.of(context).textTheme.bodyMedium),
              Text('Diferencia: ${FitnessFormatter.formatWeightChange(trend.differenceKg,unit)}. '
                'No representa por sí sola éxito o fracaso.',
                style:Theme.of(context).textTheme.bodySmall?.copyWith(
                  color:colors.onSurfaceVariant)),
              if(widget.onOpenMeasurements!=null)
                TextButton.icon(
                  onPressed:widget.onOpenMeasurements,
                  icon:const Icon(Icons.show_chart_rounded),
                  label:const Text('Ver historial completo en Medidas'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
  @override
  Widget _buildMobileMacroGuide(ColorScheme colors) {
    final guide = _mobileMacroGuide!;
    final example = _mobileMacroExample;
    final profile = ref.watch(userExperienceProfileProvider).value;
    final ui = AppUiTokens.of(context);
    final text = Theme.of(context).textTheme;
    if (!_hasAdultNumericAccess || (profile?.ageAt(DateTime.now()) ?? 0) < 19) {
      return const Text('Esta guía está disponible para adultos autorizados de 19 años o más.');
    }
    final expanded = profile?.trainingExperience == TrainingExperience.advanced;
    final plan = _mobileMacroPlan;
    final editablePlan = plan != null && identical(plan, _activePlan) && !plan.isPaused && plan.ageYears >= 19 ? plan : null;
    if (editablePlan != null && _editingMacros) {
      return MacroDistributionEditor(plan: editablePlan, initial: example, saving: _savingMacros,
        onConfirm: (value) => _saveMacroDistribution(editablePlan, value),
        onCancel: () => setState(() => _editingMacros = false));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (example != null) PremiumCard(child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(plan?.customMacros != null ? 'Mi distribución' : 'Referencia de STK', style: text.titleMedium),
          const SizedBox(height: 8),
          Text('${example.energy} kcal', style: text.headlineMedium),
          Text(plan?.customMacros != null ? 'Referencia personalizada guardada con tu plan.' : 'Ejemplo orientativo, no una dieta prescrita.'),
          const SizedBox(height: 12),
          for (final item in [
            ('Proteínas', example.proteinG, 4, 'Desarrollo y conservación muscular'),
            ('Carbohidratos', example.carbsG, 4, 'Energía para la actividad y el entrenamiento'),
            ('Grasas', example.fatG, 9, 'Funciones esenciales del organismo'),
          ]) ...[
            Text('${item.$1} · ${item.$2} g', style: text.titleMedium),
            Text(item.$4, style: text.bodySmall),
            if (expanded && plan != null) Text('${(item.$2 / plan.weightKg).toStringAsFixed(2)} g/kg · ${(item.$2 * item.$3 * 100 / example.energy).toStringAsFixed(1)} % de energía', style: text.bodySmall),
            const SizedBox(height: 4),
            LinearProgressIndicator(value: item.$2 * item.$3 / example.energy),
            const SizedBox(height: 12),
          ],
        ])) else PremiumCard(child: const Text('No hay una distribución conjunta compatible con este cálculo. Consulta las referencias generales.')),
      if (editablePlan != null) ...[
        SizedBox(height: ui.itemGap),
        PremiumCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.tune_rounded), title: const Text('Personalizar distribución'), subtitle: const Text('Opcional · sin cambiar el plan energético'), trailing: const Icon(Icons.chevron_right), onTap: _savingMacros ? null : () => _editMacroDistribution(editablePlan)),
          if (editablePlan.customMacros != null) ...[
            const Divider(),
            TextButton(onPressed: _savingMacros ? null : () => _resetMacroDistribution(editablePlan), child: const Text('Restaurar referencia de STK')),
          ],
          if (_savingMacros) const LinearProgressIndicator(),
        ])),
      ],
      SizedBox(height: ui.sectionGap),
      PremiumCard(child: ExpansionTile(
        initiallyExpanded: expanded,
        tilePadding: EdgeInsets.zero,
        title: const Text('Rangos generales y metodología'),
        children: [
          Text('Proteínas: ${guide.proteinGramsLow}–${guide.proteinGramsHigh} g/día · 10–35 %'),
          Text('Carbohidratos: ${guide.carbsGramsLow}–${guide.carbsGramsHigh} g/día · 45–65 %'),
          Text('Grasas: ${guide.fatGramsLow}–${guide.fatGramsHigh} g/día · 20–35 %'),
          const SizedBox(height: 8),
          const Text('Son intervalos independientes; no se suman sus máximos. Referencias: ISSN (2017) y AMDR, National Academies / Health Canada.'),
        ],
      )),
      SizedBox(height: ui.itemGap),
      Text('Orientación para adultos sanos. Embarazo, condiciones médicas o necesidades específicas requieren asesoramiento profesional.',
        style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
    ]);
  }

}
