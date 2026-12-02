import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:core/features/identity/domain/auth_form_validation.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';

/// Only displayed for a verified Supabase passwordRecovery auth event.
class PasswordRecoveryPage extends ConsumerStatefulWidget {
  const PasswordRecoveryPage({super.key});
  static Route<void> route(RouteSettings settings)=>MaterialPageRoute<void>(settings:settings,builder:(_)=>const PasswordRecoveryPage());
  @override ConsumerState<PasswordRecoveryPage> createState()=>_PasswordRecoveryPageState();
}
class _PasswordRecoveryPageState extends ConsumerState<PasswordRecoveryPage>{
  final _form=GlobalKey<FormState>();
  final _password=TextEditingController(),_confirm=TextEditingController();
  bool _busy=false,_visible=false;
  @override void dispose(){_password.dispose();_confirm.dispose();super.dispose();}
  Future<void> _submit()async{
    if(_busy||!_form.currentState!.validate())return;
    MobileKeyboard.dismiss();setState(()=>_busy=true);
    try{await ref.read(appIdentityProvider.notifier).completePasswordRecovery(_password.text);}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  @override Widget build(BuildContext context){
    final identity=ref.watch(appIdentityProvider);
    final ui=AppUiTokens.of(context);
    final busy=_busy||identity.busy;
    return PopScope(canPop:false,child:Scaffold(appBar:AppBar(title:const Text('Nueva contraseña'),automaticallyImplyLeading:false),body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:520),child:ListView(shrinkWrap:true,padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
      PremiumCard(child:Form(key:_form,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const Text('Establece una contraseña nueva para tu cuenta.'),
        SizedBox(height:ui.itemGap),
        TextFormField(controller:_password,enabled:!busy,obscureText:!_visible,autofillHints:const [AutofillHints.newPassword],textInputAction:TextInputAction.next,validator:AuthFormValidation.signUpPassword,decoration:InputDecoration(labelText:'Nueva contraseña',suffixIcon:IconButton(onPressed:busy?null:()=>setState(()=>_visible=!_visible),tooltip:_visible?'Ocultar contraseña':'Mostrar contraseña',icon:Icon(_visible?Icons.visibility_off:Icons.visibility)))),
        SizedBox(height:ui.itemGap),
        TextFormField(controller:_confirm,enabled:!busy,obscureText:!_visible,autofillHints:const [AutofillHints.newPassword],textInputAction:TextInputAction.done,onFieldSubmitted:(_)=>_submit(),validator:(value)=>AuthFormValidation.confirmPassword(value,_password.text),decoration:const InputDecoration(labelText:'Confirmar contraseña')),
        SizedBox(height:ui.itemGap),
        if(identity.isError&&identity.message!=null)Text(identity.message!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
        FilledButton(onPressed:busy?null:_submit,child:Text(busy?'Guardando…':'Guardar contraseña')),
        TextButton(onPressed:busy?null:()=>ref.read(appIdentityProvider.notifier).signOut(),child:const Text('Cancelar y cerrar sesión')),
      ]))),
    ])))));
  }
}
