import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/services/user_progress_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/tajweed_parser.dart';

class BookmarksScreen extends ConsumerWidget {
  const BookmarksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bookmarks = ref.watch(userProgressProvider).bookmarks;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text('الإشارات المرجعية (${bookmarks.length})'),
        ),
        body: bookmarks.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.bookmark_border_rounded,
                        size: 64,
                        color: AppColors.gold.withValues(alpha: 0.65),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'لا توجد إشارات مرجعية محفوظة بعد',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.adaptiveHeading(isDark),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'اضغط على أي آية في المصحف أو أيقونة الحفظ في «آية اليوم» لحفظها والعودة إليها سريعاً.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          color: isDark ? Colors.white60 : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: bookmarks.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final b = bookmarks[index];
                  return Card(
                    elevation: 0.6,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: AppColors.gold.withValues(alpha: 0.35),
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        Navigator.of(context).pop();
                        context.go(
                          '/mushaf?page=${b.pageNumber}&surah=${b.surahNumber}&ayah=${b.ayahNumber}',
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.bookmark_rounded, color: AppColors.gold, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'سورة ${b.surahName} • آية ${b.ayahNumber} • صـ ${b.pageNumber}',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.adaptiveHeading(isDark),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'حذف الإشارة المرجعية',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.delete_outline, size: 20, color: Colors.redAccent),
                                  onPressed: () {
                                    ref.read(userProgressProvider.notifier).removeBookmark(b.id);
                                  },
                                ),
                              ],
                            ),
                            if (b.ayahText.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                TajweedParser.sanitizeUthmaniGlyphs(b.ayahText),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'AmiriQuran',
                                  fontSize: 18,
                                  height: 1.7,
                                  color: AppColors.adaptivePrimaryText(isDark),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}