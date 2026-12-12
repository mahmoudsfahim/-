import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/data/quran_data_provider.dart';
import '../../../core/services/audio_player_service.dart';
import '../../../core/services/daily_verse_service.dart';
import '../../../core/services/hijri_calendar_service.dart';
import '../../../core/services/user_progress_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/main_scaffold.dart';
import '../../../core/widgets/responsive_container.dart';
import '../../../core/widgets/state_views.dart';
import '../../jannah/data/jannah_service.dart';
import '../../jannah/domain/models/jannah_models.dart';
import '../../settings/presentation/settings_screen.dart';
import 'widgets/daily_wird_progress_badge.dart';
import 'widgets/hijri_calendar_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  String _surahNameForPage(QuranDataState quranData, int page) {
    if (quranData.surahs.isEmpty) return 'الفاتحة';
    var matched = quranData.surahs.first;
    for (final s in quranData.surahs) {
      if (s.pageNumber <= page) {
        matched = s;
      } else {
        break;
      }
    }
    return matched.name;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quranData = ref.watch(quranDataProvider);
    final progress = ref.watch(userProgressProvider);
    final dailyVerse = ref.watch(dailyVerseProvider);
    final audioState = ref.watch(quranAudioProvider);
    final jannah = ref.watch(jannahProvider);
    final hijriOffset = ref.watch(hijriDayOffsetProvider);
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
    } else {
      final screenWidth = MediaQuery.sizeOf(context).width;
      final hPad = screenWidth >= 600 ? 20.0 : 14.0;
      final lastSurahName = _surahNameForPage(quranData, progress.lastReadPage);

      bodyContent = RefreshIndicator(
        onRefresh: () async => ref.read(quranDataProvider.notifier).loadAll(),
        child: ResponsiveContainer(
          maxWidth: 680,
          applyAdaptiveHorizontalPadding: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 16),
            children: [
              _buildUnifiedHeroCard(
                context: context,
                ref: ref,
                progress: progress,
                audioState: audioState,
                lastSurahName: lastSurahName,
              ),
              const SizedBox(height: 12),
              _buildDailyVerseCard(
                context: context,
                ref: ref,
                verse: dailyVerse,
                progress: progress,
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              _buildCompactJannahBar(
                context: context,
                ref: ref,
                jannah: jannah,
                isDark: isDark,
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: Column(
        children: [
          _buildIntegratedHeader(context, ref, progress, hijriOffset, isDark),
          Expanded(child: bodyContent),
        ],
      ),
    );
  }

  Widget _buildIntegratedHeader(
    BuildContext context,
    WidgetRef ref,
    UserProgressState progress,
    int hijriOffset,
    bool isDark,
  ) {
    final dailyGoal = progress.khatmaPlan.dailyGoal.clamp(1, 604);
    final wirdProgress = (progress.todayPagesCount / dailyGoal).clamp(0.0, 1.0);
    final now = DateTime.now();
    final hijri = HijriCalendarService.fromGregorian(now, dayOffset: hijriOffset);
    final daysToRajab = HijriCalendarService.daysUntilNextRajab(now, dayOffset: hijriOffset);

    String pillText;
    if (hijri.isFirstOfRajab) {
      pillText = '${hijri.formattedShortAr} • أول أيام رجب';
    } else if (hijri.isSacredMonth) {
      pillText = '${hijri.formattedShortAr} • من الأشهر الحرم';
    } else if (daysToRajab == 1) {
      pillText = '${hijri.formattedShortAr} • غداً 1 رجب';
    } else if (daysToRajab > 1 && daysToRajab <= 30) {
      pillText = '${hijri.formattedShortAr} • باقي $daysToRajab أيام على رجب';
    } else {
      pillText = hijri.formattedAr;
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C261D) : const Color(0xFF103F2E),
        border: Border(
          bottom: BorderSide(color: AppColors.gold.withValues(alpha: 0.25), width: 1),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'القائمة الجانبية',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.menu_rounded, color: Colors.white),
                        onPressed: () => mainScaffoldKey.currentState?.openDrawer(),
                      ),
                      const SizedBox(width: 2),
                      DailyWirdProgressBadge(
                        size: 40,
                        progress: wirdProgress,
                        onTap: () => showDailyWirdQuickSummarySheet(context, ref),
                      ),
                    ],
                  ),
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Text(
                                'جَوِّدْ',
                                textAlign: TextAlign.center,
                                textHeightBehavior: TextHeightBehavior(
                                  applyHeightToFirstAscent: false,
                                  applyHeightToLastDescent: false,
                                ),
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textLight,
                                  height: 1.12,
                                ),
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              'منصة إتقان القرآن وأحكام التجويد',
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.accentGoldLight.withValues(alpha: 0.92),
                                height: 1.15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'الإعدادات',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.settings_outlined, color: Colors.white),
                        onPressed: () => context.push('/settings'),
                      ),
                      IconButton(
                        tooltip: 'البحث في المصحف',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.search, color: Colors.white),
                        onPressed: () => context.go('/mushaf?search=true'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => showHijriCalendarSheet(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.gold.withValues(alpha: 0.55), width: 0.9),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.nights_stay_rounded, size: 14, color: Color(0xFFE3C066)),
                        const SizedBox(width: 6),
                        Text(
                          pillText,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFF5E6C4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  Widget _buildUnifiedHeroCard({
    required BuildContext context,
    required WidgetRef ref,
    required UserProgressState progress,
    required QuranAudioState audioState,
    required String lastSurahName,
  }) {
    final dailyGoal = progress.khatmaPlan.dailyGoal.clamp(1, 604);
    final todayPages = progress.todayPagesCount;
    final ratio = (todayPages / dailyGoal).clamp(0.0, 1.0);
    final remaining = (dailyGoal - todayPages).clamp(0, dailyGoal);
    final statusLine = remaining == 0
        ? 'أتممت ورد اليوم بحمد الله'
        : 'تبقّى $remaining ${remaining == 1 ? 'صفحة' : 'صفحات'} لإتمام ورد اليوم';

    final saved = audioState.savedProgress;
    final activeAyah = audioState.currentAyah;
    final isPlaying = audioState.isPlaying;
    final streakLabel = progress.streakDays == 1
        ? '1 يوم متتالي'
        : '${progress.streakDays} أيام متتالية';
    final subPositionText = (saved != null && saved.pageNumber == progress.lastReadPage)
        ? 'صـ ${progress.lastReadPage} • آية ${saved.ayahInSurah}'
        : 'صـ ${progress.lastReadPage}';

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0E4432), Color(0xFF155A43)],
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.35), width: 1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0E4432).withValues(alpha: 0.22),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Stack(
          children: [
            Positioned(
              left: -24,
              top: -18,
              child: Icon(
                Icons.auto_awesome_mosaic_outlined,
                size: 130,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'سلسلة التعلّم والتلاوة',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFFE3C066).withValues(alpha: 0.7),
                                width: 0.9,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.local_fire_department_rounded, size: 14, color: Color(0xFFF6C453)),
                                const SizedBox(width: 4),
                                Text(
                                  streakLabel,
                                  softWrap: false,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFF5E6C4),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'متابعة التلاوة: سورة $lastSurahName',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFEBD089),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subPositionText,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        statusLine,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11.5,
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 5,
                          color: const Color(0xFFE3C066),
                          backgroundColor: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 44,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFDFB43A),
                            foregroundColor: const Color(0xFF0E3325),
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => context.go('/mushaf?page=${progress.lastReadPage}'),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.menu_book_rounded, size: 19),
                              SizedBox(width: 8),
                              Text(
                                'متابعة التلاوة',
                                style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold),
                              ),
                              SizedBox(width: 6),
                              Icon(Icons.play_arrow_rounded, size: 18),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (saved != null) ...[
                  Divider(height: 1, thickness: 1, color: Colors.white.withValues(alpha: 0.14)),
                  Container(
                    color: Colors.black.withValues(alpha: 0.16),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(
                      children: [
                        const Icon(Icons.headphones_rounded, size: 16, color: Color(0xFFE3C066)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              ref.read(quranAudioProvider.notifier).resumeLastListening();
                              context.go(
                                '/mushaf?page=${saved.pageNumber}&surah=${saved.surahNumber}&ayah=${saved.ayahInSurah}',
                              );
                            },
                            child: Text(
                              'متابعة الاستماع: سورة ${saved.surahName} • آية ${saved.ayahInSurah} • صـ ${saved.pageNumber}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => ref.read(quranAudioProvider.notifier).clearSavedListeningProgress(),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(Icons.close_rounded, size: 16, color: Colors.white.withValues(alpha: 0.75)),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            final notifier = ref.read(quranAudioProvider.notifier);
                            if (activeAyah != null && isPlaying) {
                              notifier.togglePlayPause();
                            } else {
                              notifier.resumeLastListening();
                            }
                          },
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFE3C066)),
                            child: Icon(
                              (activeAyah != null && isPlaying) ? Icons.pause_rounded : Icons.play_arrow_rounded,
                              size: 17,
                              color: const Color(0xFF0E3325),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
  Widget _buildDailyVerseCard({
    required BuildContext context,
    required WidgetRef ref,
    required DailyVerse verse,
    required UserProgressState progress,
    required bool isDark,
  }) {
    final isBookmarked = progress.bookmarks.any(
      (b) => b.surahNumber == verse.surahNumber && b.ayahNumber == verse.ayahNumber,
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B2823) : const Color(0xFFFFFDF7),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.35), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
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
                  color: AppColors.gold.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'آية اليوم وسكينة القلب',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? AppColors.gold : const Color(0xFF7A5610),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'مشاركة الآية',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                    padding: const EdgeInsets.all(4),
                    icon: const Icon(Icons.ios_share_rounded, size: 19, color: AppColors.gold),
                    onPressed: () {
                      SharePlus.instance.share(
                        ShareParams(
                          text: '﴿ ${verse.text} ﴾\nسورة ${verse.surahName} • آية ${verse.ayahNumber}\n— تطبيق جَوِّدْ',
                        ),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: isBookmarked ? 'إزالة من الإشارات المرجعية' : 'حفظ في الإشارات المرجعية',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                    padding: const EdgeInsets.all(4),
                    icon: Icon(
                      isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
                      size: 21,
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
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '﴿ ${verse.text} ﴾',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: 20.5,
              height: 1.65,
              fontWeight: FontWeight.bold,
              color: AppColors.adaptivePrimaryText(isDark),
            ),
          ),
          const SizedBox(height: 8),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                HapticFeedback.selectionClick();
                context.go('/mushaf?page=${verse.pageNumber}&surah=${verse.surahNumber}&ayah=${verse.ayahNumber}');
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: isDark ? 0.14 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'سورة ${verse.surahName} • آية ${verse.ayahNumber}',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppColors.gold : const Color(0xFF7A5610),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_left_rounded,
                      size: 16,
                      color: isDark ? AppColors.gold : const Color(0xFF7A5610),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF104735),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => context.go(
                      '/mushaf?page=${verse.pageNumber}&surah=${verse.surahNumber}&ayah=${verse.ayahNumber}',
                    ),
                    icon: const Icon(Icons.headphones_rounded, size: 17),
                    label: const Text(
                      'استمع وتدبّر',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFFDF8EA),
                      foregroundColor: isDark ? AppColors.gold : const Color(0xFF6B4C12),
                      side: BorderSide(color: AppColors.gold.withValues(alpha: 0.7), width: 1.1),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => context.go('/practice?surah=${verse.surahNumber}&ayah=${verse.ayahNumber}'),
                    icon: const Icon(Icons.mic_rounded, size: 17, color: AppColors.gold),
                    label: const Text(
                      'سمّع الآن',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompactJannahBar({
    required BuildContext context,
    required WidgetRef ref,
    required JannahState jannah,
    required bool isDark,
  }) {
    return Material(
      color: isDark ? const Color(0xFF1B2823) : const Color(0xFFFFFDF7),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push('/jannah'),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.gold.withValues(alpha: 0.35), width: 1),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFF104735),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.gold.withValues(alpha: 0.65), width: 1),
                ),
                alignment: Alignment.center,
                child: const Text('🌴', style: TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ابني جنتك',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.adaptiveHeading(isDark),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'اغرس نخلاً وقصوراً بالأذكار • اليوم: ${jannah.todayTotal}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        color: isDark ? Colors.white70 : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1D6B4E),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  ref.read(jannahProvider.notifier).recordDeed(jannahDeedsCatalog[1]);
                },
                child: const Text(
                  'سبّح 1+',
                  style: TextStyle(fontFamily: 'Cairo', fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}