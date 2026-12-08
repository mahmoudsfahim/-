import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/mushaf/presentation/mushaf_screen.dart';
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

    // إذا كان المستخدم في أي تبويب غير الرئيسية: العودة فوراً إلى الرئيسية (index = 0)
    if (widget.currentIndex != 0) {
      _lastBackPressedAt = null;
      widget.onNavigateHome();
      return;
    }

    // في الشاشة الرئيسية: تأكيد الخروج بالضغط مرتين خلال ثانيتين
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

  void _onTap(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentIndex = navigationShell.currentIndex;
    final isFullscreen = ref.watch(mushafFullscreenProvider);
    final hideBottomBar = currentIndex == 1 && isFullscreen;

    return JoodBackScope(
      currentIndex: currentIndex,
      onNavigateHome: () {
        if (isFullscreen) {
          ref.read(mushafFullscreenProvider.notifier).state = false;
        }
        navigationShell.goBranch(0, initialLocation: true);
      },
      child: Scaffold(
        key: mainScaffoldKey,
        drawer: const JoodSideDrawer(),
        drawerScrimColor: Colors.black54,
        body: navigationShell,
        bottomNavigationBar: hideBottomBar
            ? null
            : JoodNavigationBar(
                currentIndex: currentIndex,
                isDark: isDark,
                onDestinationSelected: _onTap,
              ),
      ),
    );
  }
}

/// شريط التنقل السفلي بتصميم Material 3 عائم ومتكامل مع اتجاه RTL
class JoodNavigationBar extends StatelessWidget {
  final int currentIndex;
  final bool isDark;
  final ValueChanged<int> onDestinationSelected;

  const JoodNavigationBar({
    super.key,
    required this.currentIndex,
    required this.isDark,
    required this.onDestinationSelected,
  });

  @override
  Widget build(BuildContext context) {
    final barSurface =
        isDark ? AppColors.surfaceDark : Colors.white;
    final borderColor = isDark
        ? AppColors.accentGold.withValues(alpha: 0.22)
        : AppColors.borderWarmLight;
    final indicatorColor = isDark
        ? AppColors.accentGold.withValues(alpha: 0.22)
        : AppColors.accentGold.withValues(alpha: 0.20);
    final selectedColor =
        isDark ? AppColors.accentGoldLight : AppColors.primaryDarkGreen;
    final unselectedColor =
        isDark ? AppColors.textMutedDark : AppColors.textMutedLight;

    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Center(
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Container(
              decoration: BoxDecoration(
                color: barSurface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: borderColor, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(21),
                child: NavigationBarTheme(
                  data: NavigationBarThemeData(
                    height: 66,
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
      ),
    );
  }
}
