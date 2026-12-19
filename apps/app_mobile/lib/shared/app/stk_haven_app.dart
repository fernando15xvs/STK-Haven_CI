import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:gym_tracker/features/identity/presentation/password_recovery_page.dart';
import 'package:gym_tracker/core/theme/appearance_theme.dart';
import 'dart:async';

import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/faith/application/daily_verse_provider.dart';
import 'package:core/features/faith/application/bible_init_provider.dart';
import 'package:core/features/faith/services/verse_widget_sync.dart';
import 'package:core/core/services/daily_verse_settings_service.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/features/workout/application/active_workout_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/layout/mobile_content_frame.dart';
import '../../core/layout/keyboard_field_navigation.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_text_scaler.dart';
import '../../splash/splash_screen.dart';

/// Shared Flutter application shell for Android and iOS.
///
/// Platform-specific startup work lives in the dedicated Android/iOS
/// entrypoints; this widget only owns shared UI/lifecycle behavior.
class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  bool _programPersonalizationScheduled = false;
  final _messengerKey=GlobalKey<ScaffoldMessengerState>();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(workoutTimerProvider);
      unawaited(_rescheduleVerseReminderBestEffort());
      if (ref.read(faithModuleEnabledProvider)) {
        ref.invalidate(dailyVerseProvider);
      } else {
        unawaited(_clearVerseWidgetBestEffort());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(settingsPersistenceFailureProvider,(_,__) {
      _messengerKey.currentState?.showSnackBar(const SnackBar(content:Text('No se pudo guardar el ajuste. Reinténtalo.')));
    });
    ref.listen(dailyVerseProvider, (_, next) {
      if (!ref.read(faithModuleEnabledProvider)) return;
      final verse = next.value?.verse;
      if (verse == null) return;
      unawaited(_publishVerseWidgetBestEffort(verse.text, verse.reference));
      if (ref.read(settingsProvider).dailyVerseNotifications) {
        unawaited(_rescheduleVerseReminderBestEffort());
      }
    });
    ref.listen(faithModuleEnabledProvider, (_, enabled) {
      if (!enabled) unawaited(_clearVerseWidgetBestEffort());
      unawaited(_rescheduleVerseReminderBestEffort());
    });
    final performanceMode = ref.watch(
      settingsProvider.select((settings) => settings.performanceMode),
    );
    final reduceMotionSetting = ref.watch(
      settingsProvider.select((settings) => settings.reduceMotion),
    );
    final experienceProfile = ref.watch(userExperienceProfileProvider);
    final preferredDays = experienceProfile.value?.trainingDaysPerWeek;
    if (preferredDays != null && !_programPersonalizationScheduled) {
      _programPersonalizationScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          ref
              .read(trainingProgramListProvider.notifier)
              .personalizeLegacyOnboardingProgram(
                preferredDaysPerWeek: preferredDays,
              ),
        );
      });
    }

    final recovery=ref.watch(appIdentityProvider.select((s)=>s.recoveryRequired));
    final appearance = ref.watch(settingsProvider.select((s) => s.appearance));
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('es', 'PE'),
      supportedLocales: const [Locale('es', 'PE'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      scaffoldMessengerKey:_messengerKey,
      theme: AppearanceTheme.build(appearance, Brightness.light),
      darkTheme: AppearanceTheme.build(appearance, Brightness.dark),
      themeMode: AppearanceTheme.mode(appearance.mode),
      themeAnimationDuration: Duration.zero,
      scrollBehavior: const AppScrollBehavior(),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final savings = performanceMode == PerformanceMode.savings;
        final reduceMotion =
            reduceMotionSetting || savings || media.disableAnimations;
        final content = Stack(fit:StackFit.expand,children:[
          Offstage(offstage:recovery,child:TickerMode(enabled:!recovery,child:child??const SizedBox.shrink())),
          if(recovery)const HeroControllerScope.none(child:Navigator(onGenerateRoute:PasswordRecoveryPage.route)),
        ]);
        // Preserve the platform's nonlinear Dynamic Type curve.
        return MediaQuery(
          data: media.copyWith(
            disableAnimations: reduceMotion,
            textScaler: combineAppTextScale(media.textScaler, appearance.textScale),
          ),
          child: MobileContentFrame(child: GlobalKeyboardDock(child: content)),
        );
      },
      // Show the branded splash on cold launch before routing to onboarding/home.
      home: const SplashScreen(),
    );
  }
}

Future<void> _publishVerseWidgetBestEffort(
  String text,
  String reference,
) async {
  try {
    await VerseWidgetSync.publish(
      text: text,
      reference: reference,
      date: DateTime.now(),
    );
  } catch (error) {
    debugPrint('Verse widget sync skipped: $error');
  }
}

Future<void> _clearVerseWidgetBestEffort() async {
  try {
    await VerseWidgetSync.clear();
  } catch (error) {
    debugPrint('Verse widget clearing skipped: $error');
  }
}

Future<void> _rescheduleVerseReminderBestEffort() async {
  try {
    await DailyVerseSettingsService.reconcileStored();
  } catch (error) {
    debugPrint('Daily verse notification sync skipped: $error');
  }
}
