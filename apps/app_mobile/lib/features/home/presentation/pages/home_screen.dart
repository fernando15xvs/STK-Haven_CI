import 'package:gym_tracker/features/coach/presentation/pages/coach_hub_page.dart';
import 'package:core/features/coach_pro/application/coach_pro_entitlement_provider.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:gym_tracker/features/habits/presentation/study_habits_mobile_page.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/layout/mobile_content_frame.dart';
import '../../../ai/presentation/pages/ai_chat_page.dart';
import '../../../faith/presentation/pages/faith_path_page.dart';
import '../../../profile/presentation/pages/profile_page.dart';
import '../../../nutrition/presentation/pages/nutrition_intelligence_page_mobile.dart';
import '../../../progress/presentation/pages/progress_page.dart';
import '../../../motivation/presentation/motivation_page.dart';
import '../../../motivation/presentation/widgets/motivation_home_mini_player.dart';
import '../../../routines/presentation/pages/routines_page.dart';
import 'program_dashboard_page.dart';
import '../widgets/quick_access_menu.dart';
import '../../application/home_tab_return_request.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _currentIndex = 0;

  // Only Home is constructed on first paint. Tabs are created on first visit
  // and then retained in IndexedStack so navigation preserves their state
  // without paying the cost of building Progress/Profile/Routines up front.
  late final List<Widget?> _pages;
  final GlobalKey _progressSummaryAnchorKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _pages = <Widget?>[
      ProgramDashboardPage(
        onOpenProgress: _openProgress,
        isVisible: true,
      ),
      null,
      null,
      null,
    ];
  }

  void _openProgress() {
    _selectTab(2);
    // A link from the weekly summary must open Resumen, not whichever
    // analytical subtab (possibly Medidas) was last visited.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final anchor = _progressSummaryAnchorKey.currentContext;
      if (anchor != null) {
        DefaultTabController.of(anchor).animateTo(0);
      }
    });
  }

  Widget _createPage(int index) {
    return switch (index) {
      0 => ProgramDashboardPage(
        onOpenProgress: _openProgress,
        isVisible: true,
      ),
      1 => const RoutinesPage(),
      2 => ProgressPage(summaryAnchorKey: _progressSummaryAnchorKey,onOpenTraining:()=>_selectTab(1)),
      3 => const ProfilePage(),
      _ => const SizedBox.shrink(),
    };
  }

  void _selectTab(int index) {
    if (_currentIndex == index) return;
    MobileKeyboard.dismiss();
    setState(() {
      _pages[index] ??= _createPage(index);
      _currentIndex = index;
      // IndexedStack retains the Home widget state. Explicit visibility
      // allows sensor/clock polling to stop on the other tabs.
      _pages[0] = ProgramDashboardPage(
        onOpenProgress: _openProgress,
        isVisible: index == 0,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(homeTabReturnRequestProvider, (previous, next) {
      if (previous != next) _selectTab(0);
    });
    final experienceProfile = ref.watch(userExperienceProfileProvider).value;
    final faithEnabled = experienceProfile?.faithEnabled ?? false;
    final coachCapability = experienceProfile?.isCoach ?? false;
    final signedIn = ref.watch(
      appIdentityProvider.select((identity) => identity.signedIn),
    );
    final entitlement=signedIn?ref.watch(coachProEntitlementProvider):null;
    final coachProAccess=entitlement!=null&&!entitlement.isLoading&&!entitlement.hasError&&(entitlement.value?.accessActive??false);
    final coachEnabled = coachCapability || coachProAccess;

    return PrimaryTabSafeArea(child: Scaffold(
      // Keeping the body out from underneath the navigation surface avoids an
      // extra translucent compositing layer while scrolling on Android.
      extendBody: false,
      body: IndexedStack(
        index: _currentIndex,
        children: List<Widget>.generate(
          _pages.length,
          (index) => _pages[index] ?? const SizedBox.shrink(),
          growable: false,
        ),
      ),
      // No card, border, background panel or shadow: the tabs float on the
      // same Scaffold background as the page, while honoring iOS safe areas.
      bottomNavigationBar: SafeArea(
        top: false,
        child: Offstage(
          offstage: MobileKeyboard.isVisible(context),
          child: ExcludeFocus(
            excluding: MobileKeyboard.isVisible(context),
            child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Keep the player mounted; hiding its controls never stops audio.
            const MotivationHomeMiniPlayer(),
            Padding(
              key: const ValueKey('flat_bottom_navigation'),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(child: _BottomNavItem(
                    icon: Icons.home_outlined,
                    activeIcon: Icons.home,
                    label: 'Inicio',
                    isSelected: _currentIndex == 0,
                    onTap: () => _selectTab(0),
                  )),
                  Expanded(child: _BottomNavItem(
                    icon: Icons.fitness_center_outlined,
                    activeIcon: Icons.fitness_center,
                    label: 'Entrenar',
                    isSelected: _currentIndex == 1,
                    onTap: () => _selectTab(1),
                  )),
                  _FloatingMenuButton(
                    faithEnabled: faithEnabled,
                    coachEnabled: coachEnabled,
                  ),
                  Expanded(child: _BottomNavItem(
                    icon: Icons.bar_chart_outlined,
                    activeIcon: Icons.bar_chart,
                    label: 'Progreso',
                    isSelected: _currentIndex == 2,
                    onTap: () => _selectTab(2),
                  )),
                  Expanded(child: _BottomNavItem(
                    icon: Icons.person_outline,
                    activeIcon: Icons.person,
                    label: 'Perfil',
                    isSelected: _currentIndex == 3,
                    onTap: () => _selectTab(3),
                  )),
                ],
              ),
            ),
          ],
        ),
          ),
        ),
      ),
    ));
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
              // Reduce the space *below* the labels: icons settle 8 dp lower
              // without approaching the iPhone home indicator.
              padding: const EdgeInsets.only(top: 10, bottom: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isSelected ? activeIcon : icon,
                    color: isSelected
                        ? AppColors.of(context).primary
                        : AppColors.of(context).textSecondary,
                    size: 24,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    softWrap: true,
                    maxLines: 2,
                    overflow: TextOverflow.visible,
                    style: AppTypography.labelSmall.copyWith(
                    color: isSelected
                        ? AppColors.of(context).primary
                        : AppColors.of(context).textSecondary,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    fontVariations: [
                      FontVariation('wght', isSelected ? 700 : 600),
                    ],
                    letterSpacing: 0,
                  ),
                  ),
                ],
              ),
          ),
        ),
      ),
    );
  }
}

class _FloatingMenuButton extends StatefulWidget {
  const _FloatingMenuButton({
    required this.faithEnabled,
    required this.coachEnabled,
  });

  final bool faithEnabled;
  final bool coachEnabled;

  @override
  State<_FloatingMenuButton> createState() => _FloatingMenuButtonState();
}

class _FloatingMenuButtonState extends State<_FloatingMenuButton> {
  bool _isOpen = false;

  Future<void> _toggleMenu() async {
    // The modal route owns dismissal, system back, focus and animation.
    if (_isOpen) return;
    final renderBox = context.findRenderObject() as RenderBox;
    final anchor = renderBox.localToGlobal(Offset.zero) & renderBox.size;
    setState(() => _isOpen = true);
    Widget? destination;
    try {
      destination = await QuickAccessMenu.open<Widget>(
        context: context,
        anchor: anchor,
        options: (routeContext) => [
          if (widget.coachEnabled)
            QuickAccessOption(icon: Icons.groups_2_outlined, label: 'Coach',
              onTap: () => QuickAccessMenu.dismiss<Widget>(routeContext, const CoachHubPage())),
          QuickAccessOption(icon: Icons.task_alt_outlined, label: 'Hábitos',
            onTap: () => QuickAccessMenu.dismiss<Widget>(routeContext, const StudyHabitsMobilePage())),
          if (widget.faithEnabled) ...[
            QuickAccessOption(icon: Icons.menu_book, label: 'Mi camino de fe',
              onTap: () => QuickAccessMenu.dismiss<Widget>(routeContext, const FaithPathPage())),
            QuickAccessOption(icon: Icons.auto_awesome, label: 'Haven Faith',
              onTap: () => QuickAccessMenu.dismiss<Widget>(routeContext, const AiChatPage())),
          ],
          QuickAccessOption(icon: Icons.favorite_outline_rounded, label: 'Bienestar',
            onTap: () => QuickAccessMenu.dismiss<Widget>(routeContext, const NutritionIntelligencePageMobile())),
          QuickAccessOption(icon: Icons.headphones_outlined, label: 'Motivation',
            onTap: () => QuickAccessMenu.dismiss<Widget>(routeContext, const MotivationPage())),
        ],
      );
    } finally {
      if (mounted) setState(() => _isOpen = false);
    }
    if (!mounted || destination == null) return;
    // Recheck gated destinations in case access changed while the dock was open.
    if (destination is CoachHubPage && !widget.coachEnabled ||
        (destination is FaithPathPage || destination is AiChatPage) && !widget.faithEnabled) return;
    final page = destination;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: _isOpen ? 'Cerrar accesos rápidos' : 'Abrir accesos rápidos',
      onTap: _isOpen ? null : _toggleMenu,
      child: ExcludeSemantics(
        child: QuickAccessToggle(
          onTap: _isOpen ? null : _toggleMenu,
          turns: AlwaysStoppedAnimation<double>(_isOpen ? 0.125 : 0),
        ),
      ),
    );
  }
}
