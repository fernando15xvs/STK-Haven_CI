part of 'nutrition_intelligence_page.dart';

mixin _NutritionHistoryPresentation on _NutritionPageStateBase {
  @override
  Widget _buildHistory(ColorScheme colors) {
    if(widget.mobileCompactLayout)return _buildDiary(colors);
    final frequent=_historyRepository.frequentDishes();
    final content = Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.history_rounded, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Historial local',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800, fontVariations: const [FontVariation('wght', 800)]),
                  ),
                ),
                if (_history.isNotEmpty)
                  TextButton(
                    onPressed: _confirmClearHistory,
                    child: const Text('Borrar todo'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Solo se guarda cuando tú lo eliges. Las fotos nunca se almacenan.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 10),
            if(widget.mobileCompactLayout && _hasAdultNumericAccess)
              _buildConfirmedMeals(colors),
            if (_history.isNotEmpty)
              Wrap(spacing:8,runSpacing:8,children:[
                AppFilterChoice(
                  label:const Text('Todos los análisis'),
                  selected:!_showFavoriteMealsOnly,
                  onSelected:(_)=>setState(()=>_showFavoriteMealsOnly=false),
                ),
                AppFilterChoice(
                  key:const ValueKey('nutrition_favorite_meals_filter'),
                  label:const Text('Favoritos'),
                  selected:_showFavoriteMealsOnly,
                  onSelected:(_)=>setState(()=>_showFavoriteMealsOnly=true),
                ),
              ]),
            if(frequent.isNotEmpty) ...[
              const SizedBox(height:12),
              Text('Comidas frecuentes de tu historial',
                style:Theme.of(context).textTheme.titleMedium),
              const SizedBox(height:4),
              Text('Son nombres de análisis que elegiste guardar. '
                'Usar uno no inicia una foto ni un conteo de comidas.',
                style:Theme.of(context).textTheme.bodySmall?.copyWith(
                  color:colors.onSurfaceVariant)),
              const SizedBox(height:8),
              Wrap(spacing:8,runSpacing:6,children:[
                for(final dish in frequent)
                  ActionChip(
                    key:ValueKey('nutrition_frequent_${dish.toLowerCase()}'),
                    label:Text(dish,maxLines:1,
                      overflow:TextOverflow.ellipsis),
                    tooltip:'Usar $dish como contexto opcional',
                    onPressed:_analyzing?null:()=>_useFrequentDish(dish),
                  ),
              ]),
            ],
            const SizedBox(height:8),
            if (_historyRepository.hasLegacyEntries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.inventory_2_outlined),
                title: const Text('Historial anterior en este dispositivo'),
                subtitle: const Text('Hay análisis antiguos sin cuenta asignada. '
                  'Puedes trasladarlos a esta cuenta voluntariamente.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _importLegacyHistory,
              ),
            if (_history.isEmpty)
              const Text('Aún no has guardado análisis.')
            else if(_showFavoriteMealsOnly &&
                !_history.any((entry)=>entry.isFavorite))
              const Text('Todavía no tienes comidas favoritas.')
            else
              for (final entry in _history.where(
                (entry)=>!_showFavoriteMealsOnly || entry.isFavorite).take(20))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.restaurant_outlined),
                  title: Text(
                    entry.estimate.dishName.isEmpty
                        ? 'Plato analizado'
                        : entry.estimate.dishName,
                  ),
                  subtitle: Text(_historySubtitle(entry)),
                  onTap: () => setState(() {
                    if (widget.mobileCompactLayout) _showMobileHistory = false;
                    if(entry.estimate.numericNutritionAvailable &&
                        !_hasAdultNumericAccess){
                      _foodEstimate=null;
                      _message='Este análisis contiene cifras de una sesión '
                        'adulta anterior. Verifica acceso para consultarlas.';
                    }else{
                      _foodEstimate = entry.estimate;
                      _message = null;
                    }
                    _dishHintController.text = entry.dishHint;
                    _photo = null;
                  }),
                  trailing: Row(mainAxisSize:MainAxisSize.min,children:[
                    IconButton(
                      tooltip:entry.isFavorite
                        ?'Quitar de favoritos':'Añadir a favoritos',
                      onPressed:()=>_setHistoryFavorite(entry),
                      icon:Icon(entry.isFavorite
                        ?Icons.favorite_rounded:Icons.favorite_border_rounded,
                        color:entry.isFavorite?colors.primary:null),
                    ),
                    AppContextMenu<String>(
                      tooltip:'Opciones de análisis',
                      onSelected:(action){
                        if(action=='delete')_deleteHistoryEntry(entry.id);
                        if(action=='consumed')_setMealConsumption(entry);
                         if(action=='removeConsumption')_setMealConsumption(entry,remove:true);
                      },
                      itemBuilder:(_)=>[
                        if(widget.mobileCompactLayout && _hasAdultNumericAccess && entry.estimate.numericNutritionAvailable)
                          PopupMenuItem(value:'consumed',child:Text(entry.consumedAt==null?'Registrar comida consumida':'Editar porción consumida')),
                         if(widget.mobileCompactLayout && _hasAdultNumericAccess && entry.estimate.numericNutritionAvailable && entry.consumedAt!=null)
                           const PopupMenuItem(value:'removeConsumption',child:AppMenuLabel(icon:Icons.remove_circle_outline,label:'Quitar registro de consumo',destructive:true)),
                        const PopupMenuItem(value:'delete',child:AppMenuLabel(icon:Icons.delete_outline,label:'Eliminar',destructive:true)),
                      ],
                    ),
                  ]),
                ),
          ],
        ),
      );
    if (widget.mobileCompactLayout) return content;
    return Card(child: content);
  }

  Widget _buildConfirmedMeals(ColorScheme colors) {
    final summary=FoodVisionDailySummary.forDay(_history,DateTime.now(),
      adultAuthorized:_hasAdultNumericAccess);
    String range(FoodVisionIntakeRange? value,String unit) => value==null
      ?'Sin estimación completa':'${value.low.floor()}–${value.high.ceil()} $unit';
    final plan=_activePlan;
    return Card(color:colors.surface,child:Padding(padding:const EdgeInsets.all(12),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Comidas confirmadas hoy',style:Theme.of(context).textTheme.titleMedium),
        Text('${summary.confirmedCount} registros voluntarios · historial parcial'),
        if(summary.confirmedCount>0) ...[
          const SizedBox(height:10),
          Text('Energía registrada · ${range(summary.energy,'kcal')}'),
          Text('Proteína · ${range(summary.protein,'g')}'),
          Text('Carbohidratos · ${range(summary.carbs,'g')}'),
          Text('Grasas · ${range(summary.fat,'g')}'),
          if(plan!=null && !plan.isPaused && plan.goal==_goal)
            Text('Plan guardado (referencia diaria): ${plan.estimate.targetLow}–${plan.estimate.targetHigh} kcal'),
          const SizedBox(height:8),
        ],
        const Text('Solo las porciones confirmadas se incluyen. Los rangos son aproximados y pueden faltar comidas o datos. No se calcula un saldo de calorías ni se ajusta el plan automáticamente.'),
      ])));
  }
  Widget _buildDiary(ColorScheme colors) {
    final now=DateTime.now();
    final today=DateTime(now.year,now.month,now.day);
    final day=DateTime(_diaryDay.year,_diaryDay.month,_diaryDay.day);
    final meals=NutritionFoodDiary.mealsForDay(_history,day,now:now);
    final summary=NutritionFoodDiary.numericSummary(_history,day,now:now,adultAuthorized:_hasAdultNumericAccess);
    final allowed=_hasAdultNumericAccess;
    final recent=_history.where((e)=>e.consumedAt!=null && (allowed||!e.estimate.numericNutritionAvailable)).toList()
      ..sort((a,b)=>b.consumedAt!.compareTo(a.consumedAt!));
    final recentNames=<String>{};
    final rows=switch(_diaryTab){
      0=>meals,
      1=>_history.where((e)=>e.consumedAt==null).toList(),
      2=>_history.where((e)=>e.isFavorite).toList(),
      _=>recent.where((e)=>recentNames.add(e.estimate.dishName.trim().toLowerCase())).take(30).toList(),
    };
    final ui=AppUiTokens.of(context);
    String range(FoodVisionIntakeRange? value,String unit)=>value==null?'Sin datos completos':
      '${value.low.floor()}–${value.high.ceil()} $unit';
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(spacing:ui.itemGap,runSpacing:ui.itemGap,children:[
        for(final tab in const [(0,'Diario'),(1,'Análisis guardados'),(2,'Favoritos'),(3,'Recientes')])
          AppFilterChoice(key:ValueKey('nutrition_diary_tab_${tab.$1}'),label:Text(tab.$2),selected:_diaryTab==tab.$1,
            onSelected:(_)=>setState((){_diaryTab=tab.$1;_diaryVisibleCount=30;})),
      ]),
      SizedBox(height:ui.sectionGap),
      if(_diaryTab==0)...[
        Row(children:[
          IconButton(tooltip:'Día anterior',onPressed:day.isAfter(DateTime(2000))?()=>setState((){_diaryDay=DateTime(day.year,day.month,day.day-1);_diaryVisibleCount=30;}):null,icon:const Icon(Icons.chevron_left)),
          Expanded(child:TextButton.icon(onPressed:()async{
            final date=await AppDatePicker.show(context:context,initialDate:day,firstDate:DateTime(2000),lastDate:today);
            if(mounted&&date!=null)setState((){_diaryDay=date;_diaryVisibleCount=30;});
          },icon:const Icon(Icons.calendar_today_outlined),label:Text(day==today?'Hoy':DateFormat('dd/MM/yyyy').format(day)))),
          IconButton(tooltip:'Día siguiente',onPressed:day.isBefore(today)?()=>setState((){_diaryDay=DateTime(day.year,day.month,day.day+1);_diaryVisibleCount=30;}):null,icon:const Icon(Icons.chevron_right)),
        ]),
        if(allowed && meals.isNotEmpty) PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Consumo registrado',style:Theme.of(context).textTheme.titleMedium),
          Text(range(summary.energy,'kcal'),style:Theme.of(context).textTheme.headlineSmall),
          SizedBox(height:ui.itemGap),
          Wrap(spacing:ui.itemGap,runSpacing:ui.itemGap,children:[
            Text('Proteínas · ${range(summary.protein,'g')}'),
            Text('Carbohidratos · ${range(summary.carbs,'g')}'),
            Text('Grasas · ${range(summary.fat,'g')}'),
          ]),
          const SizedBox(height:8),
          Text('${summary.confirmedCount} de ${meals.length} comidas con cifras estimadas. El diario puede estar incompleto.',
            style:Theme.of(context).textTheme.bodySmall),
          if(summary.confirmedCount<meals.length)const Text('Las comidas descriptivas no se cuentan como cero.'),
        ])),
        SizedBox(height:ui.itemGap),
      ],
      if(rows.isEmpty) PremiumCard(child:Text(switch(_diaryTab){
        0=>'No tienes comidas registradas en esta fecha.',
        1=>'No tienes análisis pendientes de consumo.',
        2=>'Marca tus comidas habituales como favoritas.',
        _=>'Tus comidas confirmadas aparecerán aquí para reutilizarlas.',
      })),
      for(final entry in rows.take(_diaryVisibleCount)) ...[
        SizedBox(height:ui.itemGap),
        PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Expanded(child:Text(entry.estimate.dishName.isEmpty?'Comida':entry.estimate.dishName,style:Theme.of(context).textTheme.titleMedium)),
            IconButton(tooltip:entry.isFavorite?'Quitar de favoritos':'Añadir a favoritos',
              onPressed:()=>_setHistoryFavorite(entry),icon:Icon(entry.isFavorite?Icons.favorite:Icons.favorite_border,color:entry.isFavorite?colors.primary:null)),
            AppContextMenu<String>(tooltip:'Opciones de comida',onSelected:(action){
              if(action=='delete')_deleteHistoryEntry(entry.id);
              if(action=='consumed')_setMealConsumption(entry);
              if(action=='removeConsumption')_setMealConsumption(entry,remove:true);
              if(action=='reuse')_reuseMeal(entry);
              if(action=='edit')_editManualMeal(entry);
              if(action=='date')_moveMeal(entry);
            },itemBuilder:(_)=>[
              if(allowed||!entry.estimate.numericNutritionAvailable)...[
                PopupMenuItem(value:'consumed',child:Text(entry.consumedAt==null?'Registrar comida consumida':'Editar porción consumida')),
                if(entry.consumedAt!=null)...[
                  const PopupMenuItem(value:'removeConsumption',child:AppMenuLabel(icon:Icons.remove_circle_outline,label:'Quitar registro de consumo',destructive:true)),
                  const PopupMenuItem(value:'date',child:Text('Cambiar fecha y hora')),
                ],
                const PopupMenuItem(value:'reuse',child:Text('Reutilizar como nueva comida')),
                if(entry.source==NutritionEntrySource.manual && entry.consumedAt!=null)
                  const PopupMenuItem(value:'edit',child:Text('Editar alimentos')),
              ],
              const PopupMenuItem(value:'delete',child:AppMenuLabel(icon:Icons.delete_outline,label:'Eliminar',destructive:true)),
            ]),
          ]),
          Text(entry.source==NutritionEntrySource.manual?'Registro manual':'Food Vision',style:Theme.of(context).textTheme.bodySmall),
          if(entry.consumedAt!=null)Text(DateFormat('dd/MM · HH:mm').format(entry.consumedAt!.toLocal()),style:Theme.of(context).textTheme.bodySmall),
          if(allowed&&entry.estimate.numericNutritionAvailable&&entry.consumedAt!=null&&NutritionHistoryEntry.validFraction(entry.consumedFraction))
            Text('${(entry.consumedFraction!*100).round()} % de la porción confirmada'),
          if(allowed||!entry.estimate.numericNutritionAvailable)...[
            for(final item in entry.estimate.items.take(4))Text(item.name,maxLines:1,overflow:TextOverflow.ellipsis),
            if(entry.estimate.items.length>4)Text('Y ${entry.estimate.items.length-4} alimentos más'),
            ExpansionTile(key:ValueKey('meal_details_${entry.id}'),tilePadding:EdgeInsets.zero,title:const Text('Ver detalle'),
              children:[_FoodVisionResultCard(estimate:entry.estimate,embedded:true)]),
            if(_diaryTab==2||_diaryTab==3)OutlinedButton(onPressed:()=>_reuseMeal(entry),child:const Text('Reutilizar')),
          ]else const Text('Cifras de una sesión adulta anterior. Requieren acceso vigente.'),
        ])),
      ],
      if(rows.length>_diaryVisibleCount) TextButton(onPressed:()=>setState(()=>_diaryVisibleCount+=30),child:const Text('Mostrar más registros')),
      SizedBox(height:ui.sectionGap),
      FilledButton.icon(onPressed:()=>_openMobileFood(),icon:const Icon(Icons.add),label:const Text('Registrar comida')),
      if(_historyRepository.hasLegacyEntries)TextButton(onPressed:_importLegacyHistory,child:const Text('Trasladar historial anterior')),
      if(_history.isNotEmpty)TextButton(onPressed:_confirmClearHistory,child:const Text('Administrar historial · borrar registros')),
      const Text('Registros voluntarios guardados en este dispositivo. No se calcula un saldo de calorías ni se modifica el plan automáticamente.'),
    ]);
  }

}
