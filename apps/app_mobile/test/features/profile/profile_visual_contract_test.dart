import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Profile groups settings with one owner and no training dashboards', () {
    final screen = File(
      'lib/features/profile/presentation/pages/profile_page.dart',
    ).readAsStringSync();
    final identity = File(
      'lib/features/profile/presentation/widgets/personal_profile_summary.dart',
    ).readAsStringSync();
    final settings = File(
      'lib/features/profile/presentation/pages/profile_settings_page.dart',
    ).readAsStringSync();
    expect(settings, contains("SectionHeading(title:'PREFERENCIAS')"));
    expect(settings, contains('ActionNavigationGroup('));
    expect(settings, contains('PersonalizationSettingsPage()'));
    expect(settings, isNot(contains('Aspecto rápido')));
    expect(settings, contains("SectionHeading(title: 'SERVICIOS Y PRIVACIDAD')"));
    expect(screen, contains("ValueKey('profile_open_settings')"));
    expect(screen, isNot(contains('Cuenta STK Haven')));
    expect(settings, contains("title:'Cuenta STK Haven'"));
    expect(screen, isNot(contains("SectionHeading(title: 'PREFERENCIAS')")));
    expect(screen, contains("SectionHeading(title: 'DATOS PERSONALES')"));
    expect(screen, contains("SectionHeading(title: 'RECONOCIMIENTOS')"));
    expect(screen, contains('PremiumCard('));
    expect(screen, isNot(contains('STK MOTIVATION')));
    expect(screen, isNot(contains('PROGRAMA ACTUAL')));
    expect(identity, isNot(contains('Sesiones realizadas')));
    expect(identity, isNot(contains('Récords personales')));
  });

  test('profile editors protect unsaved changes', () {
    final personal = File(
      'lib/features/profile/presentation/pages/personal_profile_page.dart',
    ).readAsStringSync();
    final experience = File(
      'lib/features/profile/presentation/pages/experience_preferences_page.dart',
    ).readAsStringSync();
    for (final editor in [personal]) {
      expect(editor, contains('PopScope('));
      expect(editor, contains('_hasUnsavedChanges'));
      expect(editor, contains('Descartar cambios'));
      expect(editor, contains('addPostFrameCallback'));
    }
    expect(personal, isNot(contains("Text('Mi entrenamiento'")));
    expect(experience, contains('PersonalProfilePage(openTraining: true)'));
    expect(experience, isNot(contains('updateProfile(')));
    expect(personal, contains('saveProfileEdit('));
  });

  test('Achievements use semantic theme colors and flexible list layout', () {
    final badges = File(
      'lib/features/profile/presentation/pages/achievements_page.dart',
    ).readAsStringSync();
    expect(badges, contains('PremiumCard('));
    expect(badges, contains('LayoutBuilder('));
    expect(badges, contains('favoriteAchievement'));
    expect(badges, contains('Historial de reconocimientos'));
    expect(badges, isNot(contains('SliverGrid(')));
    expect(badges, isNot(contains('Colors.grey')));
    expect(badges, isNot(contains('Colors.amber')));
    expect(badges, contains('colors.gold'));
  });
  test('Profile settings share surfaces and adaptive density', () {
    final root = 'lib/features/profile/presentation/';
    final appearance = File('${root}pages/appearance_settings_page.dart').readAsStringSync();
    final device = File('${root}widgets/platform_settings_page.dart').readAsStringSync();
    final section = File('${root}widgets/profile_section_card.dart').readAsStringSync();
    expect(appearance, isNot(contains("ValueKey('appearance_card_preview')")));
    expect(appearance, contains('Brightness.dark'));
    expect(appearance, contains(r'appFontFamilyName(entry.$1)'));
    expect(appearance, isNot(contains('boxShadow: colors.shadows')));
    expect(device, contains('ProfileSectionCard('));
    expect(device, isNot(contains('class _SectionCard')));
    expect(device, isNot(contains('DropdownButton<PerformanceMode>')));
    expect(device, contains('notifier.setReduceMotion'));
    expect(section, contains('ui.compactCardInsets'));
    expect(section, contains('ui.itemGap'));
    final profile = File('${root}pages/profile_page.dart').readAsStringSync();
    expect(profile, contains('gamificationProvider.select('));
    final card = File('lib/core/theme/components/premium_card.dart').readAsStringSync();
    expect(card, contains('onTap: widget.onTap'));
    expect(card, contains('button: true'));
  });

  test('Reduce Motion is configured once and Appearance has no fake button', () {
    final appearance = File(
      'lib/features/profile/presentation/pages/appearance_settings_page.dart',
    ).readAsStringSync();
    final device = File(
      'lib/features/profile/presentation/widgets/platform_settings_page.dart',
    ).readAsStringSync();
    expect(appearance, isNot(contains("title: const Text('Reducir animaciones')")));
    expect(appearance, isNot(contains('onPressed: () {}')));
    expect(device, contains("title: const Text('Reducir movimiento')"));
    expect(device, isNot(contains("applicationVersion: '1.0.0'")));
  });

}
