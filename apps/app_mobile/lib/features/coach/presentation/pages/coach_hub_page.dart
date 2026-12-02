import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/action_navigation_group.dart';
import 'package:gym_tracker/features/identity/presentation/account_entry_page.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:gym_tracker/features/coach/presentation/pages/coach_connections_page.dart';
import 'package:core/features/coach_pro/application/coach_pro_entitlement_provider.dart';
import 'package:gym_tracker/features/coach_pro/presentation/coach_pro_dashboard_page.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CoachHubPage extends ConsumerWidget {
  const CoachHubPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(appIdentityProvider);
    final profile = ref.watch(userExperienceProfileProvider).value;
    final entitlement = ref.watch(coachProEntitlementProvider);
    final isCoach = profile?.isCoach ?? false;
    final hasCoachPro = !entitlement.isLoading && !entitlement.hasError && (entitlement.value?.accessActive ?? false);
    if (identity.signedIn && hasCoachPro) return const CoachProDashboardPage();

    final ui=AppUiTokens.of(context);
    return Scaffold(appBar:AppBar(title:const Text('Coach')),body:ListView(
      padding:SecondaryScreenInsets.scrollPadding(context,ui.pageInsets()),children:[
        PremiumCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text('Espacio profesional',style:AppTypography.headlineMedium),
          SizedBox(height:ui.itemGap),
          Text(!identity.signedIn?'Necesitas una cuenta para utilizar Coach Pro.':entitlement.isLoading?'Consultando acceso profesional…':entitlement.hasError?'No se pudo comprobar tu acceso.':'El acceso profesional se habilita desde el servidor. Los planes comerciales todavía no están activos.'),
          if(isCoach)Text('Modo de uso: entrenador',style:AppTypography.bodySmall),
          if(entitlement.hasError)TextButton(onPressed:()=>ref.invalidate(coachProEntitlementProvider),child:const Text('Volver a comprobar')),
          if(!identity.signedIn)FilledButton(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const AccountEntryPage())),child:const Text('Gestionar cuenta')),
        ])),
        SizedBox(height:ui.sectionGap),
        ActionNavigationGroup(children:[
          ActionNavigationTile(icon:Icons.people_outline,title:'Mi entrenador',subtitle:'Vínculos y permisos como atleta',compact:true,onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const CoachConnectionsPage(clientOnly:true)))),
          if(identity.signedIn)ActionNavigationTile(icon:Icons.dashboard_outlined,title:'Coach Pro',subtitle:'Consultar acceso profesional',compact:true,onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const AccountEntryPage()))),
        ]),
        SizedBox(height:ui.itemGap),
        Text('Los permisos de cada cliente se mantienen independientes de la suscripción.',style:AppTypography.bodySmall),
      ],
    ));
  }
}
