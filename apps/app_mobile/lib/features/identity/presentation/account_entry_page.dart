import 'package:core/features/sync/application/cloud_backup_allowance_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:core/features/identity/application/device_data_ownership.dart';
import 'package:core/features/coach_pro/application/coach_pro_entitlement_provider.dart';
import 'package:core/features/sync/application/cloud_sync_provider.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/action_navigation_group.dart';
import 'package:gym_tracker/features/profile/presentation/widgets/profile_section_card.dart';
import 'package:gym_tracker/features/sync/presentation/backup_status_page.dart';
import 'cloud_auth_page.dart';

class AccountEntryPage extends ConsumerStatefulWidget {
  const AccountEntryPage({super.key,this.returningUserOnly=false});
  final bool returningUserOnly;
  @override ConsumerState<AccountEntryPage> createState()=>_AccountEntryPageState();
}
class _AccountEntryPageState extends ConsumerState<AccountEntryPage>{
  Future<String?>? _owner;
  bool _busy=false;
  Future<void> _open(Widget page)async{
    await Navigator.of(context).push<Object?>(MaterialPageRoute<Object?>(builder:(_)=>page));
    if(mounted)setState(()=>_owner=null);
  }
  void _notice(String message){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));}
  Future<void> _claim(String uid)async{
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final approved=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('¿Estos datos son tuyos?'),content:const Text('Asocia el historial local a esta cuenta únicamente si te pertenece. No crea una copia en la nube. Las funciones de Coach que autorices podrán compartir el progreso con tus vínculos.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Confirmar'))]));
      if(approved!=true||!mounted)return;
      final ok=await DeviceDataOwnership.confirm(uid,stillCurrent:()=>mounted&&ref.read(appIdentityProvider).signedIn&&ref.read(appIdentityProvider).userId==uid&&!ref.read(cloudSyncProvider).busy);
      _notice(ok?'Datos asociados a tu cuenta.':'No se pudo asociar. Comprueba la cuenta y los datos locales.');
    }catch(_){_notice('No se pudo comprobar la asociación local.');}
    finally{if(mounted)setState((){_busy=false;_owner=null;});}
  }
  Future<void> _signOut()async{
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final approved=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const Text('¿Cerrar sesión?'),content:const Text('Los datos locales permanecerán en este dispositivo. No se borrarán ni se subirán. Otra persona que use el dispositivo podría verlos.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Cerrar sesión'))]));
      if(approved!=true||!mounted||ref.read(cloudSyncProvider).busy||ref.read(activeWorkoutProvider).session!=null)return;
      await ref.read(appIdentityProvider.notifier).signOut();
      if(!mounted)return;
      if(!ref.read(appIdentityProvider).signedIn)ref.read(settingsProvider.notifier).setCloudSyncEnabled(false);
      else _notice('No se pudo cerrar la sesión.');
      _owner=null;
    }catch(_){_notice('No se pudo cerrar la sesión.');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  @override Widget build(BuildContext context){
    final identity=ref.watch(appIdentityProvider);
    final cloudBusy=identity.signedIn&&ref.watch(cloudSyncProvider.select((s)=>s.busy));
    final blocked=_busy||identity.busy||cloudBusy;
    final ui=AppUiTokens.of(context);
    return Scaffold(appBar:AppBar(title:const Text('Cuenta STK Haven')),body:ListView(padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
      if(!identity.signedIn)...[
        ProfileSectionCard(title:'Modo local',children:[const Text('Puedes entrenar, registrar tus datos y exportar copias sin cuenta.'),SizedBox(height:ui.itemGap),ActionNavigationGroup(children:[
          ActionNavigationTile(icon:Icons.login,title:'Iniciar sesión',compact:true,onTap:blocked?null:()=>_open(CloudAuthPage(allowRegistration:!widget.returningUserOnly))),
          if(!widget.returningUserOnly)ActionNavigationTile(icon:Icons.person_add_alt_1,title:'Crear cuenta',compact:true,onTap:blocked?null:()=>_open(const CloudAuthPage(initialMode:CloudAuthMode.signUp))),
        ])]),
      ]else...[
        ProfileSectionCard(title:'Tu cuenta',children:[ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.account_circle_outlined),title:Text(identity.email??'Cuenta conectada'),subtitle:const Text('Sesión iniciada'))]),
        SizedBox(height:ui.sectionGap),
        ProfileSectionCard(title:'Datos de este dispositivo',children:[
          FutureBuilder<String?>(future:_owner??=DeviceDataOwnership.owner(),builder:(context,snapshot){
            if(snapshot.connectionState!=ConnectionState.done)return const LinearProgressIndicator();
            if(snapshot.hasError)return TextButton(onPressed:()=>setState(()=>_owner=DeviceDataOwnership.owner()),child:const Text('Reintentar comprobación'));
            final owner=snapshot.data;
            if(DeviceDataOwnership.mayPublish(owner,identity.userId))return const Text('Datos locales asociados a esta cuenta. Las copias siguen siendo manuales.');
            if(owner==DeviceDataOwnership.pendingRestore)return const Text('La última restauración requiere revisión. Puedes exportar los datos locales y restaurar una copia propia antes de compartirlos.');
            if(owner!=null)return const Text('Este historial está asociado a otra cuenta. No se puede publicar con esta sesión. Puedes exportarlo localmente o restaurar una copia propia.');
            return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Confirma que los datos locales son tuyos antes de compartirlos o subir una copia.'),FilledButton(onPressed:blocked||identity.userId==null?null:()=>_claim(identity.userId!),child:const Text('Asociar mis datos'))]);
          }),
        ]),
      ],
      SizedBox(height:ui.sectionGap),
      ActionNavigationGroup(children:[ActionNavigationTile(icon:Icons.cloud_outlined,title:'Datos y sincronización',compact:true,onTap:blocked?null:()=>_open(const BackupStatusPage()))]),
      SizedBox(height:ui.sectionGap),
      ProfileSectionCard(title:'Servicios y plan',children:[
        const Text('Entrenamiento y registros locales disponibles sin suscripción.'),
        if(identity.signedIn)ref.watch(coachProEntitlementProvider).when(
          loading:()=>const LinearProgressIndicator(),
          error:(_,__)=>TextButton(onPressed:()=>ref.invalidate(coachProEntitlementProvider),child:const Text('Reintentar consulta de Coach Pro')),
          data:(value)=>ListTile(contentPadding:EdgeInsets.zero,title:const Text('Coach Pro'),subtitle:Text(value?.accessActive==true?'Acceso activo · ${value!.activeClientCount}/${value.clientLimit} clientes':'Sin acceso profesional activo')),
        ),
        if(identity.signedIn)ref.watch(cloudBackupAllowanceProvider).when(skipLoadingOnRefresh:false,loading:()=>const LinearProgressIndicator(),error:(_,__)=>TextButton(onPressed:()=>ref.invalidate(cloudBackupAllowanceProvider),child:const Text('Consultar límites de copias')),data:(value)=>ListTile(contentPadding:EdgeInsets.zero,title:const Text('Copias en la nube'),subtitle:Text(value==null?'Sin información':!value.enforced?'Límites comerciales no activados':value.uploadLimit==null?'Sin autorización de subida':'${value.uploadsUsed}/${value.uploadLimit} subidas utilizadas'))),
        const Text('Todavía no se ofrecen compras ni precios dentro de la app.'),
      ]),
      if(identity.signedIn)...[
        SizedBox(height:ui.sectionGap),
        OutlinedButton.icon(onPressed:blocked||ref.watch(activeWorkoutProvider).session!=null?null:_signOut,icon:const Icon(Icons.logout),label:const Text('Cerrar sesión')),
      ],
    ]));
  }
}
