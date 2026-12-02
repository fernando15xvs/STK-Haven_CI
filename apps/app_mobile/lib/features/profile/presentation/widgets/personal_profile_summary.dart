import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:gym_tracker/features/profile/presentation/widgets/profile_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';

/// Identity stays centered at every width and text scale.
class PersonalProfileSummary extends ConsumerWidget {
  final VoidCallback onEdit;
  final String? favoriteTitle;
  const PersonalProfileSummary({super.key, required this.onEdit,this.favoriteTitle});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userExperienceProfileProvider).value;
    final ui=AppUiTokens.of(context);
    return Center(
      child: Column(
        key: const ValueKey('profile_centered_identity'),
        mainAxisSize: MainAxisSize.min,
        children: [
          ProfileAvatar(profile: profile, radius: 54, previewEnabled: true),
          SizedBox(height:ui.itemGap),
          Text(profile?.preferredName ?? 'Tu perfil', textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall),
          if(favoriteTitle!=null)...[
            SizedBox(height:ui.itemGap/2),
            Row(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.workspace_premium_outlined,color:AppColors.of(context).gold,size:18),SizedBox(width:ui.itemGap/2),Flexible(child:Text(favoriteTitle!,textAlign:TextAlign.center,style:AppTypography.bodySmall))]),
          ],
          SizedBox(height:ui.itemGap/2),
          OutlinedButton(onPressed: onEdit, child: const Text('Editar perfil')),
        ],
      ),
    );
  }
}
