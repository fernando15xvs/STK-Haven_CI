import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_card_surface.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';

/// Haven Dock: one opaque, theme-aware surface above the flat navigation bar.
/// The modal route owns focus, back navigation and outside dismissal.
class QuickAccessMenu extends StatelessWidget {
  const QuickAccessMenu({super.key, required this.children});
  final List<QuickAccessOption> children;

  static Color scrimFor(Brightness brightness) => Colors.black.withValues(
    alpha: brightness == Brightness.light ? 0.32 : 0.42,
  );

  static Color iconSurface(AppColors colors) {
    // The accent is contrast-corrected against the main surfaces. The tinted
    // variant is used only if it also meets the icon contrast requirement.
    return AppColors.contrast(colors.primary, colors.primaryFaded) >= 4.5
        ? colors.primaryFaded : colors.surfaceHigh;
  }

  static Future<T?> open<T>({
    required BuildContext context,
    required Rect anchor,
    required List<QuickAccessOption> Function(BuildContext) options,
  }) {
    // A tab SafeArea consumes its bottom padding before the FAB sees it.
    // Use the Navigator's unconsumed system insets for the modal geometry.
    final media = MediaQuery.of(Navigator.of(context).context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    // The tab bar's center is stable; preserve distance from the safe area
    // instead of retaining an absolute screen coordinate after rotation.
    final bottomOffset = (media.size.height - anchor.bottom -
        media.viewPadding.bottom).clamp(0.0, 96.0).toDouble();
    return showGeneralDialog<T>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: true,
      barrierLabel: 'Cerrar menú de accesos rápidos',
      barrierColor: Colors.transparent,
      transitionDuration: reduceMotion ? Duration.zero : AppMotion.standard,
      transitionBuilder: (_, _, _, child) => child,
      pageBuilder: (routeContext, animation, _) => InheritedTheme.captureAll(
        context,
        _QuickAccessRoute(
          animation: animation,
          bottomOffset: bottomOffset,
          reduceMotion: reduceMotion,
          children: options(routeContext),
          onClose: () => dismiss<T>(routeContext),
        ),
      ),
    );
  }

  static void dismiss<T>(BuildContext context, [T? result]) {
    // Ignore a second tap once the modal has begun its reverse transition.
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop<T>(context, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = AppUiTokens.of(context);
    return DecoratedBox(
      key: const ValueKey('quick_access_dock'),
      decoration: AppCardSurface.decoration(context),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(ui.cardRadius),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: EdgeInsets.all(ui.cardPadding),
          child: LayoutBuilder(builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
            final width = constraints.maxWidth;
            final columns = scale > 1.85 || width < 160 ? 1
                : scale > 1.3 || width < 240 ? 2 : 3;
            final gap = ui.itemGap;
            final itemWidth = (width - (columns - 1) * gap) / columns;
            return SingleChildScrollView(
              key: const ValueKey('quick_access_scroll'),
              child: SizedBox(
                width: width,
                child: Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                  Text('Explorar Haven',style:AppTypography.headlineSmall),
                  SizedBox(height:ui.itemGap),
                  Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.start,
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final option in children)
                      SizedBox(width: itemWidth, child: option),
                  ],
                  ),
                ]),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// The scrim stops above the nav button; the nav stays visually recognizable
/// while the modal barrier prevents interaction with the background.
class _QuickAccessRoute extends StatelessWidget {
  const _QuickAccessRoute({
    required this.animation, required this.bottomOffset,
    required this.reduceMotion, required this.children, required this.onClose,
  });
  final Animation<double> animation;
  final double bottomOffset;
  final bool reduceMotion;
  final List<QuickAccessOption> children;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final ui = AppUiTokens.of(context);
    final bottom = media.viewPadding.bottom + bottomOffset;
    final navTop = bottom + 48;
    final top = media.viewPadding.top + ui.itemGap;
    final horizontal = ui.pageHorizontalPadding;
    final progress = reduceMotion ? const AlwaysStoppedAnimation<double>(1)
        : animation.drive(CurveTween(curve: AppMotion.curve));
    final slide = Tween<Offset>(begin: const Offset(0, 0.07), end: Offset.zero).animate(progress);
    final panel = QuickAccessMenu(children: children);
    return Stack(children: [
      Positioned(top: media.viewPadding.top, left: 0, right: 0, bottom: navTop,
        child: IgnorePointer(child: FadeTransition(opacity: progress,
          child: ColoredBox(key: const ValueKey('quick_access_scrim'),
            color: QuickAccessMenu.scrimFor(Theme.of(context).brightness))))),
      Positioned(left: horizontal, right: horizontal, top: top,
        bottom: navTop + ui.itemGap,
        child: Align(alignment: Alignment.bottomCenter,
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380),
            child: FadeTransition(opacity: progress,
              child: SlideTransition(position: slide, child: panel))))),
      Positioned(bottom: bottom, left: 0, right: 0,
        child: Center(child: Material(color: Colors.transparent,
          child: Semantics(button: true, label: 'Cerrar accesos rápidos', onTap: onClose,
            child: ExcludeSemantics(child: QuickAccessToggle(
              key: const ValueKey('quick_access_close'),
              onTap: onClose,
              turns: Tween<double>(begin: 0, end: 0.125).animate(progress),
            )))))),
    ]);
  }
}

/// Shared central button: no new gradient or independent accent palette.
class QuickAccessToggle extends StatelessWidget {
  const QuickAccessToggle({super.key, required this.onTap, required this.turns});
  final VoidCallback? onTap;
  final Animation<double> turns;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Material(
      color: colors.primary,
      shape: const CircleBorder(),
      elevation: colors.elevatedCards ? 3 : 0,
      shadowColor: colors.primary.withValues(alpha: 0.30),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 48,
          height: 48,
          child: RotationTransition(turns: turns,
            child: Icon(Icons.add, color: colors.onPrimary, size: 28)),
        ),
      ),
    );
  }
}

class QuickAccessOption extends StatelessWidget {
  const QuickAccessOption({
    super.key, required this.icon, required this.label, required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ui = AppUiTokens.of(context);
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(ui.buttonRadius),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    key: ValueKey('quick_access_icon_$label'),
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: QuickAccessMenu.iconSurface(colors),
                      borderRadius: BorderRadius.circular(ui.buttonRadius),
                      border: Border.all(color: colors.decorativeCardBorder, width: ui.borderWidth),
                    ),
                    child: Icon(icon, color: colors.primary, size: 26),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    label,
                    key: ValueKey('quick_access_label_$label'),
                    textAlign: TextAlign.center,
                    softWrap: true,
                    overflow: TextOverflow.visible,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colors.textPrimary,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
