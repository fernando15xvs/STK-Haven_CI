import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/theme/components/app_filter_field.dart';

void main(){
  testWidgets('global selector supports nullable options and dismiss without a change',(tester)async{
    String? value='a';
    var changes=0;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Center(child:StatefulBuilder(
      builder:(context,update)=>SizedBox(width:240,child:AppFilterField<String>(
        label:'Filtro',value:value,
        options:const [DropdownMenuItem(value:'a',child:Text('A')),
          DropdownMenuItem<String>(value:null,child:Text('Todos')),
          DropdownMenuItem(value:'b',enabled:false,child:Text('No disponible'))],
        onChanged:(next)=>update((){value=next;changes++;}),
      )))))));
    expect(find.byType(AppContextMenu<int>),findsOneWidget);
    await tester.tap(find.byType(AppSelectMenu<String>));await tester.pumpAndSettle();
    await tester.tap(find.text('Todos').last);await tester.pumpAndSettle();
    expect(value,isNull);expect(changes,1);
    await tester.tap(find.byType(AppSelectMenu<String>));await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10,10));await tester.pumpAndSettle();
    expect(changes,1);
    expect(tester.takeException(),isNull);
  });
  testWidgets('form selector follows external changes and saves the current value',(tester)async{
    String? value='a',saved;
    final form=GlobalKey<FormState>();
    late StateSetter update;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(
      builder:(context,set){update=set;return Form(key:form,child:AppSelectFormField<String>(
        value:value,
        items:const [DropdownMenuItem(value:'a',child:Text('A')),
          DropdownMenuItem<String>(value:null,child:Text('Todos')),
          DropdownMenuItem(value:'b',child:Text('B'))],
        onChanged:(next)=>set(()=>value=next),onSaved:(next)=>saved=next,
        validator:(next)=>next==null?'Selecciona una opción':null,
      ));}
    ))));
    update(()=>value='b');await tester.pumpAndSettle();
    expect(find.text('B'),findsOneWidget);
    form.currentState!.save();expect(saved,'b');
    update(()=>value=null);await tester.pumpAndSettle();
    expect(find.text('Todos'),findsOneWidget);
    expect(form.currentState!.validate(),isFalse);
    await tester.pumpAndSettle();
    expect(find.text('Selecciona una opción'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
}
