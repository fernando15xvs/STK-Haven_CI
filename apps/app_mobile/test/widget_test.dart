import 'package:core/domain/models/app_identity_state.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:gym_tracker/core/theme/app_palette.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/domain/models/user_experience_profile.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/features/identity/presentation/password_recovery_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/shared/app/stk_haven_app.dart';
import 'package:gym_tracker/splash/splash_screen.dart';

class _LocalIdentity extends AppIdentityNotifier {
  @override AppIdentityState build()=>const AppIdentityState();
}

class _RecoveryIdentity extends AppIdentityNotifier {
  String? updatedPassword;
  @override AppIdentityState build()=>const AppIdentityState(sessionKind:AppSessionKind.permanent,userId:'recovery-user',recoveryRequired:true);
  @override Future<bool> completePasswordRecovery(String password)async{updatedPassword=password;state=state.copyWith(recoveryRequired:false);return true;}
}

class _SplashSettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => const SettingsState(hasCompletedOnboarding: true);
}

class _SplashProfileNotifier extends UserExperienceProfileNotifier {
  @override
  Future<UserExperienceProfile> build() async => const UserExperienceProfile(
    faithPreference: FaithContentPreference.disabled,
  );
}

class _LightSplashSettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => const SettingsState(
    hasCompletedOnboarding: true,
    appearance: AppearanceSettings(mode: AppThemeMode.light),
  );
}

void main() {
  testWidgets('recovery uses the validated new password and confirmation', (tester)async{
    final fixture=_RecoveryIdentity();
    await tester.pumpWidget(ProviderScope(overrides:[appIdentityProvider.overrideWith(()=>fixture)],child:const MaterialApp(home:PasswordRecoveryPage())));
    final fields=find.byType(TextFormField);
    expect(fields,findsNWidgets(2));
    await tester.enterText(fields.at(0),'NewPassword123');
    await tester.enterText(fields.at(1),'Mismatch123');
    final submit=find.text('Guardar contraseña');
    await tester.ensureVisible(submit);
    await tester.tap(submit.hitTestable());await tester.pumpAndSettle();
    expect(fixture.updatedPassword,isNull);
    expect(find.text('Las contraseñas no coinciden.'),findsOneWidget);
    await tester.enterText(fields.at(1),'NewPassword123');
    await tester.ensureVisible(submit);await tester.pumpAndSettle();
    await tester.tap(submit.hitTestable());await tester.pumpAndSettle();
    expect(fixture.updatedPassword,'NewPassword123');
  });

  testWidgets('light-mode splash keeps title and subtitle readable', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appIdentityProvider.overrideWith(_LocalIdentity.new),
          settingsProvider.overrideWith(_LightSplashSettingsNotifier.new),
          userExperienceProfileProvider.overrideWith(
            _SplashProfileNotifier.new,
          ),
        ],
        child: const MyApp(),
      ),
    );
    final palette = AppColors.from(
      const AppearanceSettings(mode: AppThemeMode.light),
      Brightness.light,
    );
    for (final label in ['STK Haven', 'Tu compañero de entrenamiento']) {
      final text = tester.widget<Text>(find.text(label));
      expect(
        AppColors.contrast(text.style!.color!, palette.background),
        greaterThanOrEqualTo(4.5),
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  test('MyApp remains a valid shared Flutter root widget', () {
    const app = MyApp();
    expect(app, isA<Widget>());
  });

  testWidgets('mobile cold start renders branded splash before opening home', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appIdentityProvider.overrideWith(_LocalIdentity.new),
          settingsProvider.overrideWith(_SplashSettingsNotifier.new),
          userExperienceProfileProvider.overrideWith(
            _SplashProfileNotifier.new,
          ),
        ],
        child: const MyApp(),
      ),
    );

    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('STK Haven'), findsOneWidget);
    expect(find.text('Tu compañero de entrenamiento'), findsOneWidget);

    // Disposing before the redirect also ensures splash timers are cancelled.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
