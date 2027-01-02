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
    expect(find.byType(AppContextMenu<DropdownMenuItem<String>>),findsOneWidget);
    await tester.tap(find.byType(AppSelectMenu<String>));await tester.pumpAndSettle();
    await tester.tap(find.text('Todos').last);await tester.pumpAndSettle();
    expect(value,isNull);expect(changes,1);
    await tester.tap(find.byType(AppSelectMenu<String>));await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10,10));await tester.pumpAndSettle();
    expect(changes,1);
    expect(tester.takeException(),isNull);
  });
  testWidgets('open selector keeps identity when options reorder or disappear',(tester)async{
    String? value='a';
    var changes=0;
    late StateSetter update;
    List<DropdownMenuItem<String>> options=const [
      DropdownMenuItem(value:'a',child:Text('A')),
      DropdownMenuItem(value:'b',child:Text('B')),
      DropdownMenuItem(value:'c',child:Text('C')),
    ];
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Center(child:StatefulBuilder(
      builder:(context,set){
        update=set;
        return SizedBox(width:240,child:AppFilterField<String>(
          label:'Filtro',value:value,options:options,
          onChanged:(next)=>set((){value=next;changes++;}),
        ));
      },
    )))));
    await tester.tap(find.byType(AppSelectMenu<String>));await tester.pumpAndSettle();
    update(()=>options=[options[2],options[0],options[1]]);
    await tester.pumpAndSettle();
    await tester.tap(find.text('B').last);await tester.pumpAndSettle();
    expect(value,'b');expect(changes,1);
    await tester.tap(find.byType(AppSelectMenu<String>));await tester.pumpAndSettle();
    update(()=>options=options.where((item)=>item.value!='c').toList());
    await tester.pumpAndSettle();
    await tester.tap(find.text('C').last);await tester.pumpAndSettle();
    expect(value,'b');expect(changes,1);
    await tester.tap(find.byType(AppSelectMenu<String>));await tester.pumpAndSettle();
    update(()=>options=const [
      DropdownMenuItem(value:'a',enabled:false,child:Text('A')),
      DropdownMenuItem(value:'b',child:Text('B')),
    ]);
    await tester.pumpAndSettle();
    await tester.tap(find.text('A').last);await tester.pumpAndSettle();
    expect(value,'b');expect(changes,1);
    expect(tester.takeException(),isNull);
  });
  testWidgets('selector rejects pending choices when disabled externally',(tester)async{
    String? value;
    var consent=true;
    var changes=0;
    late StateSetter update;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(
      builder:(context,set){
        update=set;
        return AppSelectFormField<String>(
          value:value,
          decoration:const InputDecoration(labelText:'Dato opcional'),
          hint:const Text('Sin indicar'),
          items:const [DropdownMenuItem(value:'a',child:Text('A'))],
          onChanged:consent?(next)=>set((){value=next;changes++;}):null,
        );
      },
    ))));
    await tester.tap(find.byType(AppSelectMenu<String>));await tester.pumpAndSettle();
    update(()=>consent=false);await tester.pumpAndSettle();
    await tester.tap(find.text('A').last);await tester.pumpAndSettle();
    expect(value,isNull);expect(changes,0);
    expect(find.text('Sin indicar'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('open selector uses the latest callback after a rebuild',(tester)async{
    var first = 0, second = 0;
    var switched = false;
    late StateSetter update;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StatefulBuilder(
      builder:(context,set){
        update=set;
        return AppFilterField<String>(label:'Filtro',value:'a',
          options:const [
            DropdownMenuItem(value:'a',child:Text('A')),
            DropdownMenuItem(value:'b',child:Text('B')),
          ],
          onChanged:switched ? (_) {second++;} : (_) {first++;});
      },
    ))));
    await tester.tap(find.byType(AppSelectMenu<String>));
    await tester.pumpAndSettle();
    update(()=>switched=true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('B').last);
    await tester.pumpAndSettle();
    expect(first,0);
    expect(second,1);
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
