import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:core/domain/models/settings_state.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';

class AppearanceSettingsPage extends ConsumerStatefulWidget {
  const AppearanceSettingsPage({super.key});
  @override
  ConsumerState<AppearanceSettingsPage> createState() =>
      _AppearanceSettingsPageState();
}

class _AppearanceSettingsPageState
    extends ConsumerState<AppearanceSettingsPage> {
  bool _saving = false;
  double? _draftTextScale;
  Future<void> _save(AppearanceSettings value) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(settingsProvider.notifier).setAppearance(value);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo guardar el aspecto. Inténtalo de nuevo.'),
          ),
        );
    } finally {
      if (mounted) setState(() {
        _saving = false;
        _draftTextScale = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final appearance = ref.watch(settingsProvider.select((s) => s.appearance));
    final tokens = AppUiTokens.of(context);
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    const labels = {
      AppAccent.blue: 'Zafiro',
      AppAccent.violet: 'Amatista',
      AppAccent.emerald: 'Esmeralda',
      AppAccent.teal: 'Océano',
      AppAccent.rose: 'Rosa',
      AppAccent.amber: 'Ámbar',
      AppAccent.coral: 'Coral',
      AppAccent.slate: 'Pizarra',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Aspecto')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: SecondaryScreenInsets.scrollPadding(context, EdgeInsets.fromLTRB(
              AppUiTokens.of(context).pageHorizontalPadding, 12,
              AppUiTokens.of(context).pageHorizontalPadding, 32)),
            children: [
              Text(
                'Tu espacio, a tu estilo',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Los cambios se aplican y guardan al elegirlos.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              PremiumCard(
                key: const ValueKey('appearance_card_preview'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.auto_awesome_outlined,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'VISTA PREVIA',
                            style: theme.textTheme.labelMedium?.copyWith(
                              letterSpacing: 1.5,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Cada día cuenta.',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text('Entrena. Registra. Sigue creciendo.'),
                    const SizedBox(height: 20),
                    LinearProgressIndicator(
                      value: .65,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(6),
                      backgroundColor: colors.primaryFaded,
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        Chip(
                          avatar: Icon(
                            Icons.check_circle_outline,
                            color: colors.primary,
                            size: 18,
                          ),
                          label: const Text('3 de 4 sesiones'),
                        ),
                        const Chip(label: Text('Ejemplo visual')),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(height: tokens.sectionGap),
              Text('Modo de pantalla', style: theme.textTheme.titleMedium),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final entry in [
                    (AppThemeMode.light, 'Claro', Icons.light_mode_outlined),
                    (AppThemeMode.dark, 'Oscuro', Icons.dark_mode_outlined),
                    (
                      AppThemeMode.system,
                      'Automático',
                      Icons.brightness_auto_outlined,
                    ),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2),
                      avatar: Icon(entry.$3, size: 18),
                      selected: appearance.mode == entry.$1,
                      onSelected: _saving
                          ? null
                          : (_) => _save(appearance.copyWith(mode: entry.$1)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Automático sigue el modo claro u oscuro de tu dispositivo.',
                style: theme.textTheme.bodySmall,
              ),
              SizedBox(height: tokens.sectionGap),
              Text('Color de acento', style: theme.textTheme.titleMedium),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final accent in AppAccent.values)
                    ChoiceChip(
                      label: Text(labels[accent]!),
                      avatar: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: AppColors.from(
                            appearance.copyWith(accent: accent),
                            theme.brightness,
                          ).primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      selected: appearance.accent == accent,
                      onSelected: _saving
                          ? null
                          : (_) => _save(appearance.copyWith(accent: accent)),
                    ),
                ],
              ),
              SizedBox(height: tokens.sectionGap),
              Text('Estilo de interfaz', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                'Tres acabados coherentes para las mismas pantallas.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final style in [
                    (AppUiStyle.classic, 'Clásico'),
                    (AppUiStyle.minimalist, 'Minimalista'),
                    (AppUiStyle.compact, 'Compacto'),
                  ])
                    ChoiceChip(
                      key: ValueKey('appearance_ui_style_${style.$1.name}'),
                      label: Text(style.$2),
                      selected: appearance.uiStyle == style.$1,
                      onSelected: _saving
                          ? null
                          : (_) => _save(appearance.copyWith(uiStyle: style.$1)),
                    ),
                ],
              ),
              SizedBox(height: tokens.sectionGap),
              Text('Tipo de letra', style: theme.textTheme.titleMedium),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final font in [
                    (AppFontFamily.outfit, 'Outfit'),
                    (AppFontFamily.inter, 'Inter'),
                    (AppFontFamily.manrope, 'Manrope'),
                    (AppFontFamily.plusJakartaSans, 'Plus Jakarta Sans'),
                  ])
                    ChoiceChip(
                      key: ValueKey('appearance_font_${font.$1.name}'),
                      label: Text(font.$2),
                      selected: appearance.fontFamily == font.$1,
                      onSelected: _saving
                          ? null
                          : (_) => _save(appearance.copyWith(fontFamily: font.$1)),
                    ),
                ],
              ),
              SizedBox(height: tokens.sectionGap),
              Text('Tamaño de letra', style: theme.textTheme.titleMedium),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final size in [
                    (AppTextSize.small, 'Pequeño'),
                    (AppTextSize.medium, 'Mediano'),
                    (AppTextSize.large, 'Grande'),
                    (AppTextSize.custom, 'Personalizado'),
                  ])
                    ChoiceChip(
                      key: ValueKey('appearance_text_size_${size.$1.name}'),
                      label: Text(size.$2),
                      selected: appearance.textSize == size.$1,
                      onSelected: _saving
                          ? null
                          : (_) => _save(appearance.copyWith(textSize: size.$1)),
                    ),
                ],
              ),
              if (appearance.textSize == AppTextSize.custom) ...[
                const SizedBox(height: 8),
                Text(
                  'Escala: ${((_draftTextScale ?? appearance.customTextScale) * 100).round()}%',
                  style: theme.textTheme.bodyMedium,
                ),
                Slider.adaptive(
                  key: const ValueKey('appearance_custom_text_scale'),
                  value: _draftTextScale ?? appearance.customTextScale,
                  min: 0.85,
                  max: 1.6,
                  divisions: 15,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _draftTextScale = value),
                  onChangeEnd: _saving
                      ? null
                      : (value) => _save(appearance.copyWith(
                            customTextScale: value,
                          )),
                ),
              ],
              SizedBox(height: tokens.sectionGap),
              Text('Acabado', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              PremiumCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Negro puro OLED'),
                      subtitle: const Text(
                        'Fondo negro en modo oscuro. El modo claro conserva su fondo suave.',
                      ),
                      value: appearance.oledBlack,
                      onChanged: _saving
                          ? null
                          : (v) => _save(appearance.copyWith(oledBlack: v)),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('Relieve sutil en tarjetas'),
                      subtitle: const Text(
                        'Aplica sombras al estilo elegido, sin cambiar el tamaño de las tarjetas.',
                      ),
                      value: appearance.cardStyle == AppCardStyle.elevated,
                      onChanged: _saving
                          ? null
                          : (v) => _save(
                              appearance.copyWith(
                                cardStyle: v
                                    ? AppCardStyle.elevated
                                    : AppCardStyle.flat,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
                          title:const Text('¿Restablecer aspecto?'),content:const Text('Se restaurarán solo las preferencias visuales.'),
                          actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Conservar')),
                            FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Restablecer'))]));
                        if(confirmed==true&&mounted)await _save(const AppearanceSettings());
                      },
                icon: const Icon(Icons.restart_alt),
                label: const Text('Restablecer aspecto'),
              ),
              if (_saving) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
    );
  }
}
