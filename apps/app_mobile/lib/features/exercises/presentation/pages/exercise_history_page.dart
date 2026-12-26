import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/exercises/application/gym_context.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/domain/models/exercise.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/features/exercises/presentation/widgets/exercise_history_set_row.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:gym_tracker/core/theme/components/app_search_field.dart';
import 'package:core/features/progress/application/exercise_progress_sort.dart';
import 'package:core/features/workout/application/workout_history_date_policy.dart';

/// Complete, read-only history for one exercise. Unlike the five-row
/// previews, this renders every matching session, including partial sets.
class ExerciseHistoryPage extends ConsumerStatefulWidget {
  const ExerciseHistoryPage({super.key, required this.exercise,this.sessionId});

  final Exercise exercise;
  final String? sessionId;

  @override
  ConsumerState<ExerciseHistoryPage> createState()=>_ExerciseHistoryPageState();
}
class _ExerciseHistoryPageState extends ConsumerState<ExerciseHistoryPage>{
  final _search=TextEditingController();
  @override
  void dispose(){_search.dispose();super.dispose();}
  @override
  Widget build(BuildContext context) {
    final exercise=widget.exercise,sessionId=widget.sessionId;
    final weightUnit = ref.watch(gymProfilesProvider).unitFor(exercise.id,ref.watch(settingsProvider).weightUnit);
    final sessions = ref
        .watch(workoutHistoryProvider)
        .where(
          (session) => (sessionId==null||session.id==sessionId)&&session.exercises.any(
            (item) => item.exerciseId == exercise.id,
          ),
        )
        .toList(growable: false)
      ..sort(WorkoutHistoryDatePolicy.latestFirst);

    final query=normalizeProgressSearch(_search.text);
    final matching=sessions.where((session){
      final date=WorkoutHistoryDatePolicy.localCompletionTime(session);
      final routine=session.routineNameSnapshot.isEmpty?'Entrenamiento libre':session.routineNameSnapshot;
      return normalizeProgressSearch('$routine ${session.gymNameSnapshot??''} ${AppDateText.full(date)} ${date.day.toString().padLeft(2,'0')}/${date.month.toString().padLeft(2,'0')}/${date.year}').contains(query);
    }).toList(growable:false);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${sessionId==null?'Historial':'Sesión'} · ${exercise.name}',
          style: AppTypography.headlineSmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: sessions.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Text(
                  'Aún no hay sesiones registradas para este ejercicio.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.of(context).textSecondary,
                  ),
                ),
              ),
            )
          : ListView.builder(
              padding: SecondaryScreenInsets.scrollPadding(context, const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.xxl,
              )),
              key:const ValueKey('exercise_history_list'),
              keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
              itemCount: matching.isEmpty?2:matching.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(
                      bottom: AppSpacing.md,
                    ),
                    child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                      Text('${matching.length} ${matching.length==1?'sesión registrada':'sesiones registradas'}',style:AppTypography.bodyMedium.copyWith(color:AppColors.of(context).textSecondary)),
                      if(sessionId==null)...[
                        SizedBox(height:AppUiTokens.of(context).itemGap),
                        AppSearchField(key:const ValueKey('exercise_history_search'),controller:_search,hint:'Buscar fecha, rutina o gimnasio',onChanged:(_)=>setState((){})),
                      ],
                    ]),
                  );
                }
                if(matching.isEmpty)return const Text('Sin coincidencias. Prueba otra fecha o rutina.');
                final session = matching[index - 1];
                final date=WorkoutHistoryDatePolicy.localCompletionTime(session);
                final month=AppDateText.monthYear(date);
                final monthStart=index==1||AppDateText.monthYear(WorkoutHistoryDatePolicy.localCompletionTime(matching[index-2]))!=month;
                final matchingExercises = session.exercises
                    .where((item) => item.exerciseId == exercise.id)
                    .toList(growable: false);
                final hasSets =
                    matchingExercises.any((item) => item.sets.isNotEmpty);

                return Padding(
                  key: ValueKey('exercise_history_${session.id}'),
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                    if(sessionId==null&&monthStart)Padding(padding:EdgeInsets.only(bottom:AppUiTokens.of(context).itemGap),child:Text(month,style:AppTypography.headlineSmall)),
                    PremiumCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.routineNameSnapshot.isEmpty
                              ? 'Entrenamiento libre'
                              : session.routineNameSnapshot,
                          style: AppTypography.headlineSmall,
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          '${AppDateText.full(date)} · ${AppDateText.clock(date.hour*60+date.minute)}',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.of(context).textSecondary,
                          ),
                        ),
                        if(session.gymNameSnapshot!=null)Text(session.gymNameSnapshot!,style:AppTypography.bodySmall),
                        const SizedBox(height: AppSpacing.sm),
                        if (!hasSets)
                          Text(
                            'Sin series registradas',
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppColors.of(context).textSecondary,
                            ),
                          )
                        else
                          for (final item in matchingExercises)
                            for (final set in item.sets) ...[
                              Text(set.setType.label,style:AppTypography.labelSmall),
                              ExerciseHistorySetRow(
                                set: set,
                                weightUnit: weightUnit,
                                modality:item.modalityFor(set),
                              ),
                            ],
                      ],
                    ),
                  ),
                  ]),
                );
              },
            ),
    );
  }
}
