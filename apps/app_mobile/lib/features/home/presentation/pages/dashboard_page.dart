import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:core/core/utils/fitness_formatter.dart';
import 'package:core/domain/models/personal_record.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/faith/application/daily_verse_provider.dart';
import 'package:core/features/faith/application/bible_init_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:core/features/workout/application/todays_workout_status.dart';
import 'package:core/features/home/application/home_dashboard_session_policy.dart';
import 'package:core/features/home/application/hydration_provider.dart';
import 'package:core/features/home/application/wellness_provider.dart';
import 'package:core/features/recovery/application/recovery_provider.dart';
import 'package:gym_tracker/features/home/application/home_refresh_policy.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:gym_tracker/features/progress/presentation/pages/focused_exercise_progress_page.dart';
import 'package:gym_tracker/features/workout/presentation/widgets/recent_workout_details.dart';
import 'package:core/features/workout/application/unfinished_workout_reminder_policy.dart';
import 'package:core/features/workout/application/workout_history_provider.dart';
import 'package:core/features/workout/application/providers/personal_record_provider.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/features/faith/presentation/pages/daily_verse_page.dart';
import 'package:gym_tracker/features/home/presentation/widgets/hydration_widget.dart';
import 'package:gym_tracker/features/home/presentation/widgets/home_wellness_layout.dart';
import 'package:gym_tracker/features/home/presentation/widgets/home_sleep_card.dart';
import 'package:gym_tracker/features/home/presentation/widgets/home_habits_card.dart';
import 'package:gym_tracker/features/home/presentation/widgets/daily_steps_widget.dart';
import 'package:gym_tracker/features/nutrition/presentation/pages/nutrition_intelligence_page_mobile.dart';
import 'package:gym_tracker/features/home/presentation/widgets/recovery_check_in_card.dart';
import 'package:gym_tracker/features/home/presentation/widgets/home_training_shortcut.dart';
import 'package:gym_tracker/features/workout/presentation/active_workout_page.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({
    super.key,
    this.onOpenProgress,
    this.isVisible = true,
  });

  final VoidCallback? onOpenProgress;
  final bool isVisible;

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage>
    with WidgetsBindingObserver {
  Timer? _refreshTimer;
  bool _appResumed = true;
  DateTime _observedAt = DateTime.now();

  bool get _shouldRefresh => HomeRefreshPolicy.canPoll(
        visible: widget.isVisible,
        appResumed: _appResumed,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _restartClock();
    });
  }

  @override
  void didUpdateWidget(covariant DashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isVisible != widget.isVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _restartClock();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed == resumed) return;
    _appResumed = resumed;
    if (resumed) {
      _restartClock();
    } else {
      _refreshTimer?.cancel();
      _refreshTimer = null;
    }
  }

  void _restartClock() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    if (!_shouldRefresh) return;
    // A retained tab has no ticker while hidden. Refresh immediately when
    // visible again, then check time boundaries without rebuilding every tick.
    _refreshDailyState(force: true);
    _refreshTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _refreshDailyState(),
    );
  }

  void _refreshDailyState({bool force = false}) {
    if (!mounted || !_shouldRefresh) return;
    final now = DateTime.now();
    final changedDay =
        !HomeRefreshPolicy.sameLocalDay(_observedAt, now);
    if (force || changedDay) {
      ref.read(hydrationProvider.notifier).checkDateAndRefresh();
      ref.read(dailyStepsProvider.notifier).checkDateAndRefresh();
    }
    if (changedDay) {
      // These providers otherwise cache yesterday's date while IndexedStack
      // keeps Inicio mounted. Do not mutate persisted history.
      ref.invalidate(nextProgramSessionProvider);
      ref.invalidate(recoveryProvider);
      ref.invalidate(dailyVerseProvider);
    }
    if (HomeRefreshPolicy.needsHeaderUpdate(_observedAt, now)) {
      setState(() => _observedAt = now);
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(workoutHistoryProvider);
    final prRepo = ref.watch(personalRecordRepositoryProvider);
    final settings = ref.watch(settingsProvider);
    final faithEnabled = ref.watch(
      userExperienceProfileProvider.select(
        (profile) => profile.value?.faithEnabled ?? false,
      ),
    );
    final homePreferences = ref.watch(userExperienceProfileProvider).value;
    final activeWorkout = ref.watch(activeWorkoutProvider);

    final completedToday = TodaysWorkoutStatus.latestCompletedToday(
      history,
      DateTime.now(),
    );
    final recentWorkout = HomeDashboardSessionPolicy.recentWorkout(
      history: history,
      // Today is displayed only in Novedades, not in a second completion card.
      completedToday: null,
      activeSessionId: activeWorkout.isActive ? activeWorkout.session?.id : null,
    );
    final allPRs = prRepo.getAllPRs()
      ..sort((a, b) => b.achievedAt.compareTo(a.achievedAt));
    final recentPR = allPRs.isNotEmpty ? allPRs.first : null;

    return Scaffold(
      backgroundColor: AppColors.of(context).background,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppUiTokens.of(context).pageHorizontalPadding,
            AppSpacing.xl,
            AppUiTokens.of(context).pageHorizontalPadding,
            AppSpacing.xl,
          ),
          children: [
            _GreetingHeader(now: _observedAt),
            if (faithEnabled && settings.showDailyVerse) ...[
              const SizedBox(height: AppSpacing.sm),
              const _DailyMessageCard(),
            ],
            // The dock owns Entrenar navigation; resume only active drafts.
            if (activeWorkout.isActive) ...[
              const SizedBox(height: AppSpacing.md),
              _CompactActiveWorkoutAccess(
                name: activeWorkout.routineDisplayName,
                startedAt: activeWorkout.session!.startedAt,
                lastActivityAt: ref
                    .read(activeWorkoutRepositoryProvider)
                    .lastActivityAt,
              ),
            ],
            SizedBox(height: AppUiTokens.of(context).sectionGap),
            Text(
              'RECUPERACIÓN',
              style: AppTypography.labelLarge.copyWith(
                color: AppColors.of(context).textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            RecoveryCheckInCard(
              compact: true,
              trainingContext: activeWorkout.isActive
                  ? RecoveryCheckInTiming.active
                  : completedToday != null
                      ? RecoveryCheckInTiming.completed
                      : RecoveryCheckInTiming.planned,
            ),
            if (homePreferences?.showSleepOnHome ?? true) ...[
              const SizedBox(height: AppSpacing.sm),
              HomeSleepCard(now: _observedAt),
            ],
            SizedBox(height: AppUiTokens.of(context).sectionGap),
            Row(
              children: [
                Expanded(child:Text(
                  'BIENESTAR',
                  style:AppTypography.labelLarge.copyWith(
                    color:AppColors.of(context).textSecondary),
                )),
                TextButton.icon(
                  key:const ValueKey('home_open_nutrition_plan'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                    minimumSize: const Size(48, 48),
                    visualDensity: VisualDensity.standard,
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                  onPressed:()=>Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder:(_)=>const NutritionIntelligencePageMobile(),
                    ),
                  ),
                  icon:const Icon(Icons.restaurant_menu_outlined,size:18),
                  label:const Text('Nutrición'),
                ),
              ],
            ),
            // The nutrition action already supplies 48dp of header height.
            // Align its visual baseline without adding a second full gap.
            const SizedBox(height: AppSpacing.xxs),
            HomeWellnessLayout(
              hydration: HydrationWidget(
                compact: true,
                isVisible: widget.isVisible,
              ),
              steps: DailyStepsWidget(
                compact: true,
                isVisible: widget.isVisible,
              ),
            ),
            if (homePreferences?.habitsEnabled == true) ...[
              SizedBox(height: AppUiTokens.of(context).sectionGap),
              HomeHabitsCard(now: _observedAt),
            ],
            if (recentWorkout != null || recentPR != null) ...[
              SizedBox(height: AppUiTokens.of(context).sectionGap),
              Text(
                'NOVEDADES',
                style: AppTypography.labelLarge.copyWith(
                  color: AppColors.of(context).textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              _RecentGrid(
                lastWorkout: recentWorkout,
                recentPR: recentPR,
                weightUnit: settings.weightUnit,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GreetingHeader extends StatelessWidget {
  const _GreetingHeader({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final greeting = now.hour < 12
        ? 'Buenos días'
        : now.hour < 18
        ? 'Buenas tardes'
        : 'Buenas noches';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(greeting, style: AppTypography.displaySmall),
        const SizedBox(height: 4),
        Text(
          DateFormat('EEEE, d MMMM', 'es').format(now).toUpperCase(),
          style: AppTypography.labelMedium.copyWith(
            color: AppColors.of(context).primary,
          ),
        ),
      ],
    );
  }
}

class _DailyMessageCard extends ConsumerWidget {
  const _DailyMessageCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stateAsync = ref.watch(dailyVerseProvider);
    final bibleInit = ref.watch(bibleInitProvider);
    final failed = bibleInit.status == BibleDbStatus.error;
    final colors = AppColors.of(context);

    Widget loadingCard({bool providerError = false}) {
      final canRetry = failed || providerError;
      return Semantics(
        button: canRetry,
        label: canRetry ? 'Reintentar la reflexión de hoy' : null,
        child: PremiumCard(
          key: const ValueKey('home_daily_reflection_status'),
          padding: const EdgeInsets.all(AppSpacing.sm),
          backgroundColor: colors.primaryFaded,
          borderColor: colors.primary.withValues(alpha: 0.20),
          onTap: canRetry ? () {
            if (failed) ref.read(bibleInitProvider.notifier).initialize();
            ref.invalidate(dailyVerseProvider);
          } : null,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  canRetry
                      ? 'No se pudo cargar la reflexión. Toca para reintentar.'
                      : 'Preparando la reflexión de hoy…',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              if (canRetry)
                Icon(Icons.refresh_rounded, color: colors.primary, size: 20)
              else
                const SizedBox(
                  width: 16, height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
        ),
      );
    }

    return stateAsync.when(
      loading: () => loadingCard(),
      error: (_, _) => loadingCard(providerError: true),
      data: (state) {
        final verse = state.verse;
        if (state.isLoading) return loadingCard();
        if (verse == null) return loadingCard(providerError: true);

        return Semantics(
          button: true,
          label: 'Leer reflexión completa: ${verse.reference}',
          child: PremiumCard(
            key: const ValueKey('home_daily_reflection'),
            padding: const EdgeInsets.all(AppSpacing.sm),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DailyVersePage()),
            ),
            backgroundColor: colors.primaryFaded,
            borderColor: colors.primary.withValues(alpha: 0.20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '“${verse.text}”',
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyMedium.copyWith(
                          fontStyle: FontStyle.italic,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        verse.reference,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.labelSmall.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Icon(Icons.chevron_right, color: colors.textSecondary),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Only an active session gets a direct action on Inicio.
class _CompactActiveWorkoutAccess extends StatelessWidget {
  const _CompactActiveWorkoutAccess({
    required this.name,
    required this.startedAt,
    this.lastActivityAt,
  });

  final String name;
  final DateTime startedAt;
  final DateTime? lastActivityAt;

  @override
  Widget build(BuildContext context) {
    final stale = UnfinishedWorkoutReminderPolicy.isStale(
      lastActivityAt ?? startedAt,
      DateTime.now(),
    );
    return HomeTrainingShortcut(
      routineName: name,
      isPendingReview: stale,
      onContinue: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ActiveWorkoutPage()),
      ),
    );
  }

}

class _RecentGrid extends StatelessWidget {
  final WorkoutSession? lastWorkout;
  final PersonalRecordEvent? recentPR;
  final WeightUnit weightUnit;

  const _RecentGrid({
    required this.lastWorkout,
    required this.recentPR,
    required this.weightUnit,
  });

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      if (lastWorkout != null)
        _LastWorkoutCard(
          lastWorkout: lastWorkout!,
          weightUnit: weightUnit,
        ),
      if (recentPR != null) _RecentPRCard(pr: recentPR!),
    ];

    if (cards.isEmpty) return const SizedBox.shrink();
    return PremiumCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          cards[i],
        ]]),
    );
  }
}

class _LastWorkoutCard extends StatelessWidget {
  const _LastWorkoutCard({
    required this.lastWorkout,
    required this.weightUnit,
  });

  final WorkoutSession lastWorkout;
  final WeightUnit weightUnit;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return _HomeRecentRow(
      onTap: () => RecentWorkoutDetails.show(context, lastWorkout, weightUnit),
      child: Row(
        children: [
          Icon(Icons.history_rounded, color: colors.primary, size: 25),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Último entrenamiento',
                    style: AppTypography.labelMedium.copyWith(
                        color: colors.textSecondary)),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  lastWorkout.routineNameSnapshot.isEmpty
                      ? 'Entrenamiento libre'
                      : lastWorkout.routineNameSnapshot,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.headlineSmall,
                ),
                Text(
                  DateFormat('dd MMM', 'es')
                      .format(lastWorkout.finishedAt.toLocal()),
                  style: AppTypography.bodySmall.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: colors.textSecondary),
        ],
      ),
    );
  }
}

class _RecentPRCard extends ConsumerWidget {
  const _RecentPRCard({required this.pr});

  final PersonalRecordEvent pr;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final exercise = ref.watch(exerciseListProvider)
        .where((item) => item.id == pr.exerciseId)
        .firstOrNull;
    final colors = AppColors.of(context);
    return _HomeRecentRow(
      onTap: exercise == null
          ? null
          : () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => FocusedExerciseProgressPage(exercise: exercise),
                ),
              ),
      child: Row(
        children: [
          Icon(Icons.emoji_events_outlined, color: colors.gold, size: 25),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Récord reciente',
                    style: AppTypography.labelMedium.copyWith(
                        color: colors.textSecondary)),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  pr.exerciseNameSnapshot,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.headlineSmall,
                ),
                Text(
                  FitnessFormatter.formatPRValue(
                    pr.newValue,
                    pr.type,
                    settings.weightUnit,
                  ),
                  style: AppTypography.bodySmall.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (exercise != null)
            Icon(Icons.chevron_right, color: colors.textSecondary),
        ],
      ),
    );
  }
}

class _HomeRecentRow extends StatelessWidget {
  const _HomeRecentRow({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppUiTokens.of(context).cardRadius),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: AppUiTokens.of(context).compactCardInsets,
            child: child,
          ),
        ),
      ),
    ),
  );
}
