import 'package:core/core/utils/numeric_input.dart';
import 'package:core/domain/models/nutrition_intelligence.dart';
import 'package:core/features/nutrition/application/manual_meal_catalog.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/layout/keyboard_field_navigation.dart';
import 'package:gym_tracker/core/theme/app_ui_styles.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';

/// No persistence here. The parent confirms the session and adult grant.
class ManualMealEditor extends StatefulWidget {
  const ManualMealEditor({super.key, required this.adultAuthorized, required this.onConfirm,
    required this.onCancel,this.initial,this.saving=false});
  final bool adultAuthorized,saving;
  final FoodVisionEstimate? initial;
  final ValueChanged<FoodVisionEstimate> onConfirm;
  final VoidCallback onCancel;

  @override
  State<ManualMealEditor> createState()=>_ManualMealEditorState();
}
class _ManualMealEditorState extends State<ManualMealEditor> {
  late final TextEditingController name;
  final query=TextEditingController();
  final portion=TextEditingController();
  final items=<FoodVisionItem>[];
  final fields=List.generate(3,(_)=>FocusNode());
  ManualFoodReference? selected;
  String? error;
  @override
  void initState(){
    super.initState();
    name=TextEditingController(text:widget.initial?.dishName??'');
    final initial=widget.initial;
    if(initial!=null)items.addAll((widget.adultAuthorized?initial:initial.withoutNumericNutrition()).items);
  }
  @override
  void dispose(){name.dispose();query.dispose();portion.dispose();for(final field in fields){field.dispose();}super.dispose();}
  void add(){
    try{
      if(items.length>=30)throw const FormatException('Hasta 30 alimentos por comida.');
      final food=selected;
      final grams=NumericInput.parseDecimal(portion.text);
      final item=food!=null
        ? ManualMealCatalog.item(food,grams??0,adultAuthorized:widget.adultAuthorized)
        : ManualMealCatalog.descriptive(query.text,portion.text);
      setState((){items.add(item);selected=null;query.clear();portion.clear();error=null;});
      FocusScope.of(context).unfocus();
    }on FormatException catch(e){setState(()=>error=e.message);}
  }
  void confirm(){
    try{
      if(query.text.trim().isNotEmpty||portion.text.trim().isNotEmpty)throw const FormatException('Añade el alimento pendiente antes de confirmar.');
      final meal=ManualMealCatalog.meal(name.text,items,adultAuthorized:widget.adultAuthorized);
      widget.onConfirm(meal);
    }on FormatException catch(e){setState(()=>error=e.message);}
  }
  @override
  Widget build(BuildContext context){
    final ui=AppUiTokens.of(context);
    final q=query.text.trim().toLowerCase();
    final matches=widget.adultAuthorized&&q.isNotEmpty
      ? ManualMealCatalog.foods.where((f)=>f.name.toLowerCase().contains(q)).take(6)
      : const <ManualFoodReference>[];
    return KeyboardFieldGroup(fields:widget.saving?const <FocusNode>[]:fields,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      TextField(controller:name,focusNode:fields[0],onSubmitted:(_)=>KeyboardFieldNavigation.next(fields[0],fields),maxLength:100,enabled:!widget.saving,textInputAction:TextInputAction.next,
        decoration:const InputDecoration(labelText:'Nombre de la comida',hintText:'Ej. Almuerzo')),
      for(var i=0;i<items.length;i++) ListTile(contentPadding:EdgeInsets.zero,
        title:Text(items[i].name),subtitle:Text(items[i].portionDescription),
        trailing:IconButton(tooltip:'Quitar alimento',onPressed:widget.saving?null:()=>setState(()=>items.removeAt(i)),
          icon:const Icon(Icons.close))),
      SizedBox(height:ui.itemGap),
      PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('Añadir alimento',style:Theme.of(context).textTheme.titleMedium),
        TextField(controller:query,focusNode:fields[1],onSubmitted:(_)=>KeyboardFieldNavigation.next(fields[1],fields),enabled:!widget.saving,maxLength:100,textInputAction:TextInputAction.next,
          onChanged:(_)=>setState(()=>selected=null),
          decoration:const InputDecoration(labelText:'Buscar o escribir alimento')),
        if(selected==null)for(final food in matches) ListTile(contentPadding:EdgeInsets.zero,
          title:Text(food.name),subtitle:const Text('INS Perú · composición por 100 g'),
          onTap:widget.saving?null:()=>setState((){selected=food;query.text=food.name;portion.clear();})),
        if(selected!=null)Text('Fuente: INS Perú · ${selected!.code} · parte comestible'),
        TextField(key:ValueKey(selected?.code??'descriptive'),controller:portion,focusNode:fields[2],textInputAction:TextInputAction.done,onSubmitted:(_)=>fields[2].unfocus(),enabled:!widget.saving,
          maxLength:100,keyboardType:selected==null?TextInputType.text:const TextInputType.numberWithOptions(decimal:true),
          inputFormatters:selected==null?null:const [NumericDraftFormatter()],
          decoration:InputDecoration(labelText:selected==null?'Porción (opcional)':'Gramos de parte comestible',
            hintText:selected==null?'Ej. una taza, cocido':null)),
        OutlinedButton.icon(onPressed:widget.saving?null:add,icon:const Icon(Icons.add),label:const Text('Añadir')),
        const Text('Si no encuentras el alimento o desconoces su composición, puedes registrarlo sin cifras.'),
      ])),
      SizedBox(height:ui.itemGap),
      if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
      FilledButton(onPressed:widget.saving?null:confirm,child:Text(widget.saving?'Guardando…':'Confirmar comida')),
      TextButton(onPressed:widget.saving?null:widget.onCancel,child:const Text('Cancelar')),
    ]));
  }
}
