import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/data/quran_data_provider.dart';
import '../../../core/services/audio_player_service.dart';
import '../../../core/services/daily_verse_service.dart';
import '../../../core/services/user_progress_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/main_scaffold.dart';
import '../../../core/widgets/responsive_container.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/vibrant_buttons.dart';
import '../../jannah/presentation/widgets/jannah_launch_card.dart';
import 'widgets/daily_summary_card.dart';
import 'widgets/hijri_calendar_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quranData = ref.watch(quranDataProvider);
    final progress = ref.watch(userProgressProvider);
    final dailyVerse = ref.watch(dailyVerseProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget bodyContent;
    if (quranData.isLoading && !quranData.isLoaded) {
      bodyContent = const AppLoadingView(message: 'جاري تحميل بيانات المصحف الشريف...');
    } else if (quranData.errorMessage != null && !quranData.isLoaded) {
      bodyContent = AppErrorView(
        title: 'تعذر تحميل بيانات المصحف',
        message: quranData.errorMessage!,
        onRetry: () => ref.read(quranDataProvider.notifier).loadAll(),
      );
    } else if (quranData.isLoaded && quranData.surahs.isEmpty) {
      bodyContent = AppEmptyView(
        title: 'لا توجد سور متاحة',
        message: 'تعذر العثور على قائمة السور في النظام.',
        actionLabel: 'إعادة التحميل',
        onAction: () => ref.read(quranDataProvider.notifier).loadAll(),
      );
    } else {
      final screenWidth = MediaQuery.sizeOf(context).width;
      final isTwoCol = ResponsiveContainer.isTwoColumnWidth(screenWidth);
      final hPad = ResponsiveContainer.adaptiveHorizontalPadding(screenWidth);
      final audioState = ref.watch(quranAudioProvider);
      final savedListening = audioState.currentAyah == null ? audioState.savedProgress : null;

      final Widget? resumeListeningPill = savedListening == null
          ? null
          : Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF172720) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.gold.withValues(alpha: 0.45), width: 1),
              ),
              child: ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                leading: const CircleAvatar(
                  radius: 17,
                  backgroundColor: Color(0x22C8A24A),
                  child: Icon(Icons.headphones_rounded, color: AppColors.gold, size: 19),
                ),
                title: Text(
                  'متابعة الاستماع: سورة ${savedListening.surahName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.adaptiveHeading(isDark),
                  ),
                ),
                subtitle: Text(
                  'الاستكمال من آية ${savedListening.ayahInSurah} • صـ ${savedListening.pageNumber}',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: isDark ? Colors.white70 : AppColors.textSecondary,
                  ),
                ),
                trailing: IconButton(
                  tooltip: 'إخفاء',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => ref
                      .read(quranAudioProvider.notifier)
                      .clearSavedListeningProgress(),
                ),
                onTap: () {
                  ref.read(quranAudioProvider.notifier).resumeLastListening();
                  context.go(
                    '/mushaf?page=${savedListening.pageNumber}&surah=${savedListening.surahNumber}&ayah=${savedListening.ayahInSurah}',
                  );
                },
              ),
            );

      final summaryCard = DailySummaryCard(
        streakDays: progress.streakDays,
        todayPagesCount: progress.todayPagesCount,
        dailyGoalPages: progress.khatmaPlan.dailyGoal,
        lastReadPage: progress.lastReadPage,
        onContinueReading: () =>
            context.go('/mushaf?page=${progress.lastReadPage}'),
        onQuickPractice: () => context.go(
          '/practice?surah=${dailyVerse.surahNumber}&ayah=${dailyVerse.ayahNumber}',
        ),
      );
      final dailyVerseCard = _buildDailyVerseCard(context, ref, dailyVerse, progress, isDark);

      bodyContent = RefreshIndicator(
        onRefresh: () async {
          await ref.read(quranDataProvider.notifier).loadAll();
        },
        child: ResponsiveContainer(
          maxWidth: 960,
          applyAdaptiveHorizontalPadding: false,
          child: ListView(
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 12),
            children: [
              if (isTwoCol)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const HijriCalendarCard(),
                          if (resumeListeningPill != null) resumeListeningPill,
                          summaryCard,
                          const SizedBox(height: 16),
                          const JannahLaunchCard(),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 5,
                      child: dailyVerseCard,
                    ),
                  ],
                )
              else ...[
                const HijriCalendarCard(),
                if (resumeListeningPill != null) resumeListeningPill,
                // Sleek Reusable Summary Widget Card at top of Home Screen
                summaryCard,
                const SizedBox(height: 16),

                // Daily Verse Card (Changes automatically each day)
                dailyVerseCard,
                const SizedBox(height: 16),

                // Build Your Jannah ('ابني جنتك') interactive entry card
                const JannahLaunchCard(),
              ],
              const SizedBox(height: 20),

              // Section Title: Quick Actions
              Text(
                'الوصول السريع',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 12),
              _buildQuickActionsGrid(context, isDark, screenWidth),
              const SizedBox(height: 24),

            // Section Title: Surahs of the Quran
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'سور القرآن الكريم',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                TextButton.icon(
                  onPressed: () => context.go('/mushaf'),
                  icon: const Icon(Icons.menu_book, size: 18),
                  label: const Text('فتح المصحف'),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // List of first 7 Surahs preview
            ...quranData.surahs.take(7).map((surah) {
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                elevation: 0.5,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: isDark ? Colors.white12 : Colors.black12,
                  ),
                ),
                child: ListTile(
                  onTap: () {
                    context.go('/mushaf?page=${surah.pageNumber}&surah=${surah.number}');
                  },
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.gold.withValues(alpha: 0.12),
                      border: Border.all(color: AppColors.gold, width: 1),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${surah.number}',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: AppColors.adaptiveHeading(isDark),
                      ),
                    ),
                  ),
                  title: Text(
                    'سورة ${surah.name}',
                    style: const TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    '${surah.revelationType} • ${surah.numberOfAyahs} آيات • صـ ${surah.pageNumber}',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      color: isDark ? Colors.white60 : AppColors.textSecondary,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'جزء ${surah.juzNumber}',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.gold,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_forward_ios, size: 14),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 16),
            Center(
              child: OutlinedButton.icon(
                onPressed: () => context.go('/mushaf'),
                icon: const Icon(Icons.grid_view),
                label: const Text('عرض جميع السور (114 سورة)'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        centerTitle: true,
        leading: IconButton(
          tooltip: 'القائمة الجانبية',
          icon: const Icon(Icons.menu_rounded),
          onPressed: () => mainScaffoldKey.currentState?.openDrawer(),
        ),
        titleSpacing: 8,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: BrandLogo(
            size: 32,
            showTagline: true,
            isCentered: true,
            onDarkBackground: true,
            onTap: () => context.go('/home'),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 1,
            color: AppColors.accentGold.withValues(alpha: 0.22),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'الإعدادات',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
          IconButton(
            tooltip: 'البحث في المصحف',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.search),
            onPressed: () => context.go('/mushaf?search=true'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: bodyContent,
    );
  }

  Widget _buildDailyVerseCard(
    BuildContext context,
    WidgetRef ref,
    DailyVerse verse,
    UserProgressState progress,
    bool isDark,
  ) {
    final isBookmarked = progress.bookmarks.any(
      (b) => b.surahNumber == verse.surahNumber && b.ayahNumber == verse.ayahNumber,
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B2823) : AppColors.creamPaper,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'آية اليوم وسكينة القلب',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.gold,
                  ),
                ),
              ),
              IconButton(
                tooltip: isBookmarked
                    ? 'إزالة من الإشارات المرجعية'
                    : 'حفظ في الإشارات المرجعية',
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                padding: const EdgeInsets.all(6),
                icon: Icon(
                  isBookmarked
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_outline_rounded,
                  size: 22,
                  color: AppColors.gold,
                ),
                onPressed: () async {
                  HapticFeedback.lightImpact();
                  final wasBookmarked = isBookmarked;
                  await ref.read(userProgressProvider.notifier).toggleBookmark(
                        surahNumber: verse.surahNumber,
                        surahName: verse.surahName,
                        ayahNumber: verse.ayahNumber,
                        pageNumber: verse.pageNumber,
                        ayahText: verse.text,
                        label: 'آية اليوم',
                      );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        duration: const Duration(seconds: 2),
                        content: Text(
                          wasBookmarked
                              ? 'تمت الإزالة من الإشارات المرجعية'
                              : 'تم حفظ الآية في الإشارات المرجعية',
                          style: const TextStyle(fontFamily: 'Cairo'),
                        ),
                      ),
                    );
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '﴿ ${verse.text} ﴾',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: 22,
              height: 1.8,
              fontWeight: FontWeight.bold,
              color: AppColors.adaptivePrimaryText(isDark),
            ),
          ),
          const SizedBox(height: 10),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                HapticFeedback.selectionClick();
                context.go(
                  '/mushaf?page=${verse.pageNumber}&surah=${verse.surahNumber}&ayah=${verse.ayahNumber}',
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: isDark ? 0.12 : 0.10),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.35),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.menu_book_rounded, size: 14, color: AppColors.gold),
                    const SizedBox(width: 6),
                    Text(
                      'سورة ${verse.surahName} • آية ${verse.ayahNumber}',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.adaptivePrimaryText(isDark),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 11,
                      color: AppColors.adaptiveSecondaryText(isDark),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Expanded(
                child: VibrantGradientButton.emerald(
                  label: 'استمع وتدبّر',
                  icon: Icons.play_circle_outline,
                  iconSize: 18,
                  fontSize: 13,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  onPressed: () {
                    context.go('/mushaf?page=${verse.pageNumber}&surah=${verse.surahNumber}&ayah=${verse.ayahNumber}');
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: VibrantGradientButton.goldOutline(
                  label: 'سمّع الآن',
                  icon: Icons.mic_rounded,
                  iconSize: 18,
                  fontSize: 13,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  onPressed: () {
                    context.go('/practice?surah=${verse.surahNumber}&ayah=${verse.ayahNumber}');
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsGrid(BuildContext context, bool isDark, double screenWidth) {
    final crossAxisCount = screenWidth >= ResponsiveBreakpoints.desktop ? 4 : 2;
    final aspectRatio = screenWidth >= ResponsiveBreakpoints.desktop
        ? 0.92
        : (screenWidth >= ResponsiveBreakpoints.tablet ? 1.55 : 0.96);

    final actions = [
      {
        'title': 'المصحف الشريف',
        'subtitle': 'عرض مصحف المدينة وتلاوة الآيات',
        'icon': Icons.menu_book,
        'route': '/mushaf',
        'color': AppColors.deepEmerald,
      },
      {
        'title': 'استوديو التسميع',
        'subtitle': 'تسجيل القراءة وتقييم التجويد الآلي',
        'icon': Icons.mic_none_outlined,
        'route': '/practice',
        'color': const Color(0xFFC59B4B),
      },
      {
        'title': 'مكتبة التجويد',
        'subtitle': '25 حكماً تجويدياً مع الأمثلة الصوتية',
        'icon': Icons.school_outlined,
        'route': '/tajweed',
        'color': const Color(0xFF1E88E5),
      },
      {
        'title': 'سجل الإتقان',
        'subtitle': 'إحصائيات الحفظ وسجل المراجعة',
        'icon': Icons.analytics_outlined,
        'route': '/progress',
        'color': const Color(0xFF43A047),
      },
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: actions.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: aspectRatio,
      ),
      itemBuilder: (context, index) {
        final item = actions[index];
        final col = item['color'] as Color;

        return TactilePressWrapper(
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1B2823) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: col.withValues(alpha: isDark ? 0.28 : 0.20),
              ),
              boxShadow: [
                BoxShadow(
                  color: col.withValues(alpha: isDark ? 0.16 : 0.10),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: () {
                  HapticFeedback.lightImpact();
                  context.go(item['route'] as String);
                },
                borderRadius: BorderRadius.circular(16),
                splashColor: col.withValues(alpha: 0.16),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              col.withValues(alpha: 0.20),
                              col.withValues(alpha: 0.08),
                            ],
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: col.withValues(alpha: 0.30),
                          ),
                        ),
                        child: Icon(item['icon'] as IconData, color: col, size: 24),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item['title'] as String,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item['subtitle'] as String,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11,
                              color: isDark ? Colors.white60 : AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
