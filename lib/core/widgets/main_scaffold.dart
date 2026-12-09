import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/mushaf/presentation/mushaf_screen.dart';
import '../../features/mushaf/presentation/widgets/ayah_action_sheet.dart';
import '../../features/mushaf/presentation/widgets/mushaf_audio_bar.dart';
import '../../features/mushaf/presentation/widgets/mushaf_wahy_widgets.dart';
import '../services/audio_player_service.dart';
import '../theme/app_colors.dart';
import 'jood_side_drawer.dart';

/// مُغلف للتحكم الذكي في زر الرجوع (PopScope):
/// - إذا لم يكن المستخدم في الشاشة الرئيسية (index != 0) يعود فوراً إلى الرئيسية.
/// - في الشاشة الرئيسية يتطلب الضغط مرتين خلال ثانيتين («اضغط مرة أخرى للخروج») قبل الخروج.
class JoodBackScope extends StatefulWidget {
  final int currentIndex;
  final VoidCallback onNavigateHome;
  final VoidCallback? onExitApp;
  final Widget child;

  const JoodBackScope({
    super.key,
    required this.currentIndex,
    required this.onNavigateHome,
    this.onExitApp,
    required this.child,
  });

  @override
  State<JoodBackScope> createState() => _JoodBackScopeState();
}

class _JoodBackScopeState extends State<JoodBackScope> {
  DateTime? _lastBackPressedAt;

  void _handlePopInvoked(bool didPop, Object? result) {
    if (didPop) return;

    if (widget.currentIndex != 0) {
      _lastBackPressedAt = null;
      widget.onNavigateHome();
      return;
    }

    final now = DateTime.now();
    final pressedRecently = _lastBackPressedAt != null &&
        now.difference(_lastBackPressedAt!) <= const Duration(seconds: 2);

    if (pressedRecently) {
      _lastBackPressedAt = null;
      if (widget.onExitApp != null) {
        widget.onExitApp!();
      } else {
        SystemNavigator.pop();
      }
      return;
    }

    _lastBackPressedAt = now;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text(
          'اضغط مرة أخرى للخروج',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handlePopInvoked,
      child: widget.child,
    );
  }
}

final GlobalKey<ScaffoldState> mainScaffoldKey = GlobalKey<ScaffoldState>();

class MainScaffold extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const MainScaffold({
    super.key,
    required this.navigationShell,
  });

  void _onTap(WidgetRef ref, int index) {
    if (index != 1) {
      if (ref.read(mushafFullscreenProvider)) {
        ref.read(mushafFullscreenProvider.notifier).state = false;
      }
      if (ref.read(mushafSelectedAyahProvider) != null) {
        ref.read(mushafSelectedAyahProvider.notifier).state = null;
      }
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  void _openFullAyahDetails(
    BuildContext context,
    WidgetRef ref,
    MushafSelectedAyahState selection,
  ) {
    ref.read(mushafSelectedAyahProvider.notifier).state = null;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      backgroundColor: Colors.transparent,
      builder: (_) => SafeArea(
        top: false,
        child: AyahActionSheet(
          ayah: selection.ayah,
          pageAyahs: selection.pageAyahs,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appIsDark = Theme.of(context).brightness == Brightness.dark;
    final currentIndex = navigationShell.currentIndex;
    final isFullscreen = ref.watch(mushafFullscreenProvider);
    final isHomeTab = currentIndex == 0;
    final isMushafTab = currentIndex == 1;
    final audioState = ref.watch(quranAudioProvider);
    final hasActiveAudio = audioState.currentAyah != null;
    // Hide the global bottom mini-player on HomeScreen (which has its own built-in player)
    // without pausing or resetting playback, and keep it visible on all other tabs.
    final showNonMushafMiniPlayer = hasActiveAudio && !isHomeTab;
    final mushafPalette =
        MushafPaperPalette.of(ref.watch(mushafPaperThemeProvider));
    final selectedAyahState = ref.watch(mushafSelectedAyahProvider);

    return JoodBackScope(
      currentIndex: currentIndex,
      onNavigateHome: () {
        if (isFullscreen) {
          ref.read(mushafFullscreenProvider.notifier).state = false;
        }
        if (selectedAyahState != null) {
          ref.read(mushafSelectedAyahProvider.notifier).state = null;
        }
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        navigationShell.goBranch(0, initialLocation: true);
      },
      child: Scaffold(
        key: mainScaffoldKey,
        drawer: const JoodSideDrawer(),
        drawerScrimColor: Colors.black54,
        body: isMushafTab
            ? Stack(
                children: [
                  Positioned.fill(child: navigationShell),

                  // Case A: Unified Bottom Column when Overlay Bars are Visible
                  // (Media Player / Quick Ayah Bar / Recite Pill + 8px gap + Bottom Nav Bar)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      ignoring: isFullscreen,
                      child: AnimatedSlide(
                        offset: isFullscreen ? const Offset(0, 1.2) : Offset.zero,
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOutCubic,
                        child: AnimatedOpacity(
                          opacity: isFullscreen ? 0.0 : 1.0,
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOutCubic,
                          child: SafeArea(
                            top: false,
                            minimum: const EdgeInsets.fromLTRB(0, 0, 0, 8),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (selectedAyahState != null) ...[
                                  WahyAyahQuickBar(
                                    ayah: selectedAyahState.ayah,
                                    pageAyahs: selectedAyahState.pageAyahs,
                                    palette: mushafPalette,
                                    onClose: () => ref
                                        .read(mushafSelectedAyahProvider.notifier)
                                        .state = null,
                                    onOpenFullDetails: () => _openFullAyahDetails(
                                      context,
                                      ref,
                                      selectedAyahState,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ] else if (hasActiveAudio) ...[
                                  MushafAudioBar(
                                    palette: mushafPalette,
                                    margin: const EdgeInsets.symmetric(horizontal: 12),
                                  ),
                                  const SizedBox(height: 8),
                                ] else ...[
                                  MushafRecitePagePill(palette: mushafPalette),
                                  const SizedBox(height: 8),
                                ],
                                JoodNavigationBar(
                                  currentIndex: currentIndex,
                                  isDark: mushafPalette.isDark,
                                  mushafPalette: mushafPalette,
                                  floatingOverlay: true,
                                  includeBottomSafeArea: false,
                                  onDestinationSelected: (i) => _onTap(ref, i),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Case B: Fullscreen / Immersive Mode
                  // Hidden completely when no audio/selection; shows compact Mini Pill when audio plays
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      ignoring: !isFullscreen ||
                          (!hasActiveAudio && selectedAyahState == null),
                      child: AnimatedSlide(
                        offset: (isFullscreen &&
                                (hasActiveAudio || selectedAyahState != null))
                            ? Offset.zero
                            : const Offset(0, 1.25),
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        child: AnimatedOpacity(
                          opacity: (isFullscreen &&
                                  (hasActiveAudio || selectedAyahState != null))
                              ? 1.0
                              : 0.0,
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: SafeArea(
                            top: false,
                            minimum: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                            child: selectedAyahState != null
                                ? WahyAyahQuickBar(
                                    ayah: selectedAyahState.ayah,
                                    pageAyahs: selectedAyahState.pageAyahs,
                                    palette: mushafPalette,
                                    onClose: () => ref
                                        .read(mushafSelectedAyahProvider.notifier)
                                        .state = null,
                                    onOpenFullDetails: () => _openFullAyahDetails(
                                      context,
                                      ref,
                                      selectedAyahState,
                                    ),
                                  )
                                : Align(
                                    alignment: AlignmentDirectional.bottomEnd,
                                    child: MushafMiniFloatingPill(
                                      palette: mushafPalette,
                                      onExpand: () {
                                        ref
                                            .read(mushafFullscreenProvider.notifier)
                                            .state = false;
                                        ref
                                            .read(mushafAudioExpandedProvider.notifier)
                                            .state = true;
                                      },
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : navigationShell,
        // Case C: Non-Mushaf Tabs — dock Media Player cleanly above Bottom Navigation Bar
        // (Scaffold automatically shrinks body above bottomNavigationBar so content is never covered)
        bottomNavigationBar: isMushafTab
            ? null
            : ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.fromLTRB(0, 4, 0, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showNonMushafMiniPlayer) ...[
                        const MushafAudioBar(
                          margin: EdgeInsets.symmetric(horizontal: 12),
                        ),
                        const SizedBox(height: 8),
                      ],
                      JoodNavigationBar(
                        currentIndex: currentIndex,
                        isDark: appIsDark,
                        includeBottomSafeArea: false,
                        onDestinationSelected: (i) => _onTap(ref, i),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

/// شريط التنقل السفلي بتصميم Material 3 عائم ومتكامل مع اتجاه RTL وجميع ثيمات المصحف
class JoodNavigationBar extends StatelessWidget {
  final int currentIndex;
  final bool isDark;
  final MushafPaperPalette? mushafPalette;
  final bool floatingOverlay;
  final bool includeBottomSafeArea;
  final ValueChanged<int> onDestinationSelected;

  const JoodNavigationBar({
    super.key,
    required this.currentIndex,
    required this.isDark,
    this.mushafPalette,
    this.floatingOverlay = false,
    this.includeBottomSafeArea = true,
    required this.onDestinationSelected,
  });

  @override
  Widget build(BuildContext context) {
    final p = mushafPalette;
    final barSurface = p?.surfaceBg ?? (isDark ? AppColors.surfaceDark : Colors.white);
    final borderColor = p?.surfaceBorder ??
        (isDark
            ? AppColors.accentGold.withValues(alpha: 0.22)
            : AppColors.borderWarmLight);
    final indicatorColor = p != null
        ? p.ornamentColor.withValues(alpha: p.isDark ? 0.24 : 0.18)
        : AppColors.accentGold.withValues(alpha: isDark ? 0.22 : 0.20);
    final selectedColor = p?.accentColor ??
        (isDark ? AppColors.accentGoldLight : AppColors.primaryDarkGreen);
    final unselectedColor = p?.subtleText ??
        (isDark ? AppColors.textMutedDark : AppColors.textMutedLight);

    Widget barCard = Center(
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: barSurface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: borderColor, width: 1.15),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: floatingOverlay
                      ? (isDark ? 0.50 : 0.16)
                      : (isDark ? 0.35 : 0.08),
                ),
                blurRadius: floatingOverlay ? 22 : 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(21),
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              removeBottom: true,
              child: NavigationBarTheme(
                data: NavigationBarThemeData(
                  height: 62,
                  backgroundColor: barSurface,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  indicatorColor: indicatorColor,
                  indicatorShape: const StadiumBorder(),
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  iconTheme: WidgetStateProperty.resolveWith((states) {
                    final selected = states.contains(WidgetState.selected);
                    return IconThemeData(
                      size: selected ? 24 : 22,
                      color: selected ? selectedColor : unselectedColor,
                    );
                  }),
                  labelTextStyle: WidgetStateProperty.resolveWith((states) {
                    final selected = states.contains(WidgetState.selected);
                    return TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? selectedColor : unselectedColor,
                      overflow: TextOverflow.ellipsis,
                    );
                  }),
                ),
                child: NavigationBar(
                  selectedIndex: currentIndex,
                  onDestinationSelected: onDestinationSelected,
                  animationDuration: const Duration(milliseconds: 280),
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: 'الرئيسية',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.menu_book_outlined),
                      selectedIcon: Icon(Icons.menu_book_rounded),
                      label: 'المصحف',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.mic_none_rounded),
                      selectedIcon: Icon(Icons.mic_rounded),
                      label: 'تسميع',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.school_outlined),
                      selectedIcon: Icon(Icons.school_rounded),
                      label: 'التجويد',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.military_tech_outlined),
                      selectedIcon: Icon(Icons.military_tech_rounded),
                      label: 'تقدّمي',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (!includeBottomSafeArea) {
      return barCard;
    }

    return ColoredBox(
      color: floatingOverlay
          ? Colors.transparent
          : Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(0, 0, 0, 8),
        child: barCard,
      ),
    );
  }
}