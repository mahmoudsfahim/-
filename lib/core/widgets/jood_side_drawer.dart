import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../features/home/presentation/widgets/hijri_calendar_card.dart';
import '../../features/jannah/data/jannah_overlay_service.dart';
import '../router/app_router.dart';
import '../services/app_update_service.dart';
import '../services/user_progress_service.dart';
import '../theme/app_colors.dart';
import 'app_update_dialog.dart';
import 'brand_logo.dart';

class JoodSideDrawer extends ConsumerStatefulWidget {
  const JoodSideDrawer({super.key});

  @override
  ConsumerState<JoodSideDrawer> createState() => _JoodSideDrawerState();
}

class _JoodSideDrawerState extends ConsumerState<JoodSideDrawer> {
  late final Future<String> _versionFuture;

  @override
  void initState() {
    super.initState();
    _versionFuture = ref.read(appUpdateServiceProvider).getInstalledVersion();
  }

  void _closeThen(VoidCallback action) {
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) => action());
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenW = MediaQuery.sizeOf(context).width;
    final drawerWidth = (screenW * 0.78).clamp(270.0, 340.0);
    final bookmarksCount = ref.watch(userProgressProvider).bookmarks.length;
    final overlayEnabled = ref.watch(jannahOverlayEnabledProvider);

    final bodyBg = isDark ? const Color(0xFF13221B) : AppColors.creamPaper;
    final dividerColor = isDark
        ? AppColors.gold.withValues(alpha: 0.18)
        : AppColors.gold.withValues(alpha: 0.25);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Drawer(
        width: drawerWidth,
        backgroundColor: bodyBg,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(left: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Deep Emerald Header with subtle Islamic geometric motif & Close (X)
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? const [Color(0xFF0D281E), Color(0xFF143D2E)]
                      : const [Color(0xFF104735), Color(0xFF1A654C)],
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                ),
                border: Border(
                  bottom: BorderSide(
                    color: AppColors.gold.withValues(alpha: 0.45),
                    width: 1.2,
                  ),
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Stack(
                  children: [
                    // Subtle ornamental Islamic star/circle watermark
                    Positioned(
                      left: -22,
                      bottom: -22,
                      child: Icon(
                        Icons.auto_awesome_mosaic_outlined,
                        size: 112,
                        color: AppColors.gold.withValues(alpha: 0.09),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 18, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Align(
                            alignment: AlignmentDirectional.topEnd,
                            child: IconButton(
                              tooltip: 'إغلاق القائمة',
                              visualDensity: VisualDensity.compact,
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white.withValues(alpha: 0.12),
                              ),
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ),
                          const BrandLogo(
                            size: 38,
                            showTagline: true,
                            onDarkBackground: true,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Warm Cream Body
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                children: [
                  // Group 1
                  _DrawerNavItem(
                    icon: Icons.cloud_download_outlined,
                    title: 'تحميل التلاوات',
                    subtitle: 'الاستماع أوفلاين',
                    isDark: isDark,
                    onTap: () => _closeThen(() => context.push('/downloads')),
                  ),
                  _DrawerNavItem(
                    icon: Icons.bookmark_border_rounded,
                    title: 'الإشارات المرجعية',
                    subtitle: bookmarksCount > 0 ? '$bookmarksCount آية محفوظة' : null,
                    isDark: isDark,
                    onTap: () => _closeThen(() => context.push('/bookmarks')),
                  ),
                  _DrawerNavItem(
                    icon: Icons.calendar_month_outlined,
                    title: 'التقويم الهجري والأشهر الحرم',
                    isDark: isDark,
                    onTap: () => _closeThen(() {
                      final ctx = rootNavigatorKey.currentContext ?? context;
                      if (ctx.mounted) showHijriCalendarSheet(ctx);
                    }),
                  ),

                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Divider(height: 1, color: dividerColor),
                  ),

                  // Group 2
                  if (JannahOverlayService.isSupported)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: SwitchListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        secondary: const Icon(
                          Icons.spa_outlined,
                          color: AppColors.gold,
                          size: 22,
                        ),
                        title: Text(
                          'الأيقونة العائمة (ابني جنتك)',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.adaptivePrimaryText(isDark),
                          ),
                        ),
                        value: overlayEnabled,
                        activeThumbColor: AppColors.gold,
                        onChanged: (val) async {
                          await ref
                              .read(jannahOverlayEnabledProvider.notifier)
                              .setEnabled(context, val);
                        },
                      ),
                    ),
                  _DrawerNavItem(
                    icon: Icons.settings_outlined,
                    title: 'الإعدادات العامة',
                    isDark: isDark,
                    onTap: () => _closeThen(() => context.push('/settings')),
                  ),
                  _DrawerNavItem(
                    icon: Icons.system_update_outlined,
                    title: 'التحقق من التحديثات',
                    isDark: isDark,
                    onTap: () => _closeThen(() {
                      AppUpdateDialog.checkAndPrompt(
                        contextResolver: () => rootNavigatorKey.currentContext,
                        service: ref.read(appUpdateServiceProvider),
                        userInitiated: true,
                      );
                    }),
                  ),
                ],
              ),
            ),

            // Footer: Share App + Dynamic Version
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Divider(height: 1, color: dividerColor),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                child: Column(
                  children: [
                    _DrawerNavItem(
                      icon: Icons.share_outlined,
                      title: 'مشاركة التطبيق',
                      showChevron: false,
                      isDark: isDark,
                      onTap: () {
                        Navigator.of(context).pop();
                        SharePlus.instance.share(
                          ShareParams(
                            text:
                                'تطبيق «جَوِّدْ» - منصة إتقان القرآن الكريم وأحكام التجويد والتسميع:\nhttps://github.com/mahmoudsfahim/-/releases/latest',
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    FutureBuilder<String>(
                      future: _versionFuture,
                      builder: (context, snapshot) {
                        final ver = snapshot.data ?? '1.0.0';
                        return Text(
                          'الإصدار v$ver',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            color: isDark ? Colors.white54 : Colors.black45,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerNavItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool isDark;
  final bool showChevron;
  final VoidCallback onTap;

  const _DrawerNavItem({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.isDark,
    this.showChevron = true,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Icon(icon, color: AppColors.gold, size: 22),
      title: Text(
        title,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: AppColors.adaptivePrimaryText(isDark),
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
                color: isDark ? Colors.white60 : AppColors.textSecondary,
              ),
            ),
      trailing: showChevron
          ? Icon(
              Icons.chevron_left_rounded,
              size: 20,
              color: isDark ? Colors.white54 : Colors.black38,
            )
          : null,
      onTap: onTap,
    );
  }
}