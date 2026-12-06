import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/data/quran_data_provider.dart';
import '../../../core/services/user_progress_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/responsive_container.dart';
import '../../jannah/presentation/widgets/jannah_launch_card.dart';

class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quranData = ref.watch(quranDataProvider);
    final progressState = ref.watch(userProgressProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final hPad = ResponsiveContainer.adaptiveHorizontalPadding(screenWidth);

    return Scaffold(
      appBar: AppBar(
        leading: const Center(child: BrandEmblemButton(size: 32)),
        title: const Text('سجل الإتقان والختمة'),
      ),
      body: ResponsiveContainer(
        maxWidth: 840,
        applyAdaptiveHorizontalPadding: false,
        child: ListView(
          padding: EdgeInsets.all(hPad),
          children: [
          // Highlight Stats Grid (Real persisted data from SQLite)
          _buildSummaryCards(context, progressState, isDark),
          const SizedBox(height: 16),

          // Build Your Jannah ('ابني جنتك') interactive entry card
          const JannahLaunchCard(),
          const SizedBox(height: 20),

          // Khatma Progress Card (Dynamic from SQLite with Edit button)
          _buildKhatmaCard(context, progressState, ref, isDark),
          const SizedBox(height: 20),

          // Memorization Sessions Section (From SQLite memorization_records)
          if (progressState.memorizationRecords.isNotEmpty) ...[
            _buildMemorizationSection(context, progressState, isDark),
            const SizedBox(height: 20),
          ],

          // Bookmarks Section
          _buildBookmarksSection(context, progressState, ref, isDark),
          const SizedBox(height: 20),

          // Juz Progress Breakdown
          Text(
            'تقدّم الأجزاء (30 جزء)',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontFamily: 'Cairo',
                ),
          ),
          const SizedBox(height: 12),
          if (quranData.isLoading && !quranData.isLoaded)
            const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
          else
            ...quranData.juzList.asMap().entries.map((entry) {
              final idx = entry.key;
              final juz = entry.value;
              final startPage = juz.startPage;
              final endPage = (idx + 1 < quranData.juzList.length)
                  ? (quranData.juzList[idx + 1].startPage - 1)
                  : 604;
              final totalJuzPages = (endPage - startPage + 1).clamp(1, 30);
              int readInJuz = 0;
              for (int p = startPage; p <= endPage; p++) {
                if (progressState.readPages.contains(p)) {
                  readInJuz++;
                }
              }
              final juzProgress = (readInJuz / totalJuzPages).clamp(0.0, 1.0);

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1B2823) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          juz.name,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '${(juzProgress * 100).toInt()}%',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.bold,
                            color: juzProgress > 0.5 ? AppColors.gold : AppColors.adaptiveSecondaryText(isDark),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'يبدأ من: ${juz.startAyahDesc} (صـ ${juz.startPage})',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        color: isDark ? Colors.white60 : AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: juzProgress,
                        minHeight: 6,
                        backgroundColor: isDark ? Colors.white10 : Colors.grey[200],
                        valueColor: AlwaysStoppedAnimation<Color>(
                          juzProgress == 1.0 ? Colors.green : AppColors.gold,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCards(BuildContext context, UserProgressState progress, bool isDark) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final crossAxisCount = screenWidth >= ResponsiveBreakpoints.desktop ? 4 : 2;
    final aspectRatio = screenWidth >= ResponsiveBreakpoints.desktop ? 1.15 : 1.4;
    final stats = [
      {
        'title': 'الآيات المتقنة',
        'value': '${progress.correctPracticedAyahs}',
        'unit': 'آية',
        'icon': Icons.check_circle_outline,
        'color': AppColors.deepEmerald
      },
      {
        'title': 'تحتاج مراجعة',
        'value': '${progress.reviewNeededAyahs}',
        'unit': 'آية',
        'icon': Icons.repeat,
        'color': AppColors.gold
      },
      {
        'title': 'سلسلة الأيام',
        'value': '${progress.streakDays}',
        'unit': 'يوم',
        'icon': Icons.local_fire_department,
        'color': const Color(0xFFE65100)
      },
      {
        'title': 'نسبة الإتقان',
        'value': '${progress.masteryScore}%',
        'unit': 'تسميع',
        'icon': Icons.stars,
        'color': const Color(0xFF2E7D32)
      },
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: stats.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: aspectRatio,
      ),
      itemBuilder: (context, index) {
        final st = stats[index];
        final col = st['color'] as Color;
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1B2823) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: col.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    st['title'] as String,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      color: isDark ? Colors.white70 : AppColors.textSecondary,
                    ),
                  ),
                  Icon(st['icon'] as IconData, color: col, size: 20),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    st['value'] as String,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : col,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    st['unit'] as String,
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
        );
      },
    );
  }

  Widget _buildKhatmaCard(BuildContext context, UserProgressState progress, WidgetRef ref, bool isDark) {
    final khatma = progress.khatmaPlan;
    final remainingPages = progress.remainingPages;
    final percent = (progress.khatmaPercentage * 100).toInt();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF22362C), const Color(0xFF14231C)]
              : [AppColors.deepEmerald, const Color(0xFF0A2B21)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          khatma.name,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        IconButton(
                          tooltip: 'تعديل خطة الختمة',
                          icon: const Icon(Icons.edit_note, color: AppColors.gold, size: 20),
                          onPressed: () => _showEditKhatmaDialog(context, ref, khatma),
                        ),
                      ],
                    ),
                    Text(
                      'قُرئت ${progress.pagesReadCount} صفحة • متبقي $remainingPages من 604 صـ',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'الهدف اليومي: ${khatma.dailyGoal} صفحات • آخر صـ ${progress.lastReadPage}',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        color: AppColors.gold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 68,
                    height: 68,
                    child: CircularProgressIndicator(
                      value: progress.khatmaPercentage,
                      strokeWidth: 6,
                      backgroundColor: Colors.white24,
                      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.gold),
                    ),
                  ),
                  Text(
                    '$percent%',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    context.go('/mushaf?page=${progress.lastReadPage}');
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.deepEmerald,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: const Icon(Icons.menu_book, size: 16),
                  label: Text(
                    'متابعة من صـ ${progress.lastReadPage}',
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _showEditKhatmaDialog(context, ref, khatma),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.white38),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.tune, size: 16),
                label: const Text('تعديل الخطة', style: TextStyle(fontFamily: 'Cairo', fontSize: 12)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showEditKhatmaDialog(BuildContext context, WidgetRef ref, KhatmaPlan current) {
    final nameCtrl = TextEditingController(text: current.name);
    int selectedGoal = current.dailyGoal;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Text('تعديل خطة الختمة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('اسم الختمة:', style: TextStyle(fontFamily: 'Cairo', fontSize: 13)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('الهدف اليومي (عدد الصفحات):', style: TextStyle(fontFamily: 'Cairo', fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [2, 4, 10, 20].map((goal) {
                      final isSel = selectedGoal == goal;
                      return ChoiceChip(
                        label: Text('$goal صفحات', style: const TextStyle(fontFamily: 'Cairo')),
                        selected: isSel,
                        selectedColor: AppColors.gold,
                        onSelected: (val) {
                          if (val) setDialogState(() => selectedGoal = goal);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.deepEmerald,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await ref.read(userProgressProvider.notifier).updateKhatmaPlan(
                          name: nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : 'ختمة القرآن الكريم',
                          dailyGoal: selectedGoal,
                        );
                  },
                  child: const Text('حفظ التعديلات', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildMemorizationSection(BuildContext context, UserProgressState progress, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'سجل جلسات التسميع (${progress.memorizationRecords.length})',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Cairo',
                  ),
            ),
            if (progress.memorizationRecords.length > 5)
              TextButton(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      title: Text(
                        'كامل سجل التسميع (${progress.memorizationRecords.length})',
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      content: SizedBox(
                        width: double.maxFinite,
                        height: 360,
                        child: ListView.builder(
                          itemCount: progress.memorizationRecords.length,
                          itemBuilder: (_, idx) {
                            final r = progress.memorizationRecords[idx];
                            final ok = r.status == 'mastered';
                            return ListTile(
                              dense: true,
                              leading: Icon(ok ? Icons.check_circle : Icons.refresh, color: ok ? Colors.green : Colors.orange),
                              title: Text('سورة ${r.surahName} • آية ${r.ayahNumber}', style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                              subtitle: Text(r.notes ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                              trailing: Text('${r.lastScore}%', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: ok ? Colors.green : Colors.orange)),
                              onTap: () {
                                Navigator.pop(ctx);
                                context.go('/practice?surah=${r.surahNumber}&ayah=${r.ayahNumber}');
                              },
                            );
                          },
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق', style: TextStyle(fontFamily: 'Cairo')),
                        ),
                      ],
                    ),
                  );
                },
                child: const Text('عرض الكل', style: TextStyle(fontFamily: 'Cairo', color: AppColors.gold, fontWeight: FontWeight.bold)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        ...progress.memorizationRecords.take(5).map((rec) {
          final isMastered = rec.status == 'mastered';
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: (isMastered ? Colors.green : Colors.orange).withValues(alpha: 0.15),
                child: Icon(
                  isMastered ? Icons.check_circle : Icons.refresh,
                  color: isMastered ? Colors.green : Colors.orange,
                  size: 20,
                ),
              ),
              title: Text(
                'سورة ${rec.surahName} • آية ${rec.ayahNumber}',
                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13),
              ),
              subtitle: Text(
                rec.notes ?? (isMastered ? 'تم إتقان الآية بحمد الله' : 'تحتاج مراجعة وتكرار'),
                style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: isDark ? Colors.white60 : AppColors.textSecondary),
              ),
              trailing: Chip(
                backgroundColor: (isMastered ? Colors.green : Colors.orange).withValues(alpha: 0.1),
                label: Text(
                  '${rec.lastScore}%',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                    color: isMastered ? Colors.green : Colors.orange,
                  ),
                ),
              ),
              onTap: () {
                context.go('/practice?surah=${rec.surahNumber}&ayah=${rec.ayahNumber}');
              },
            ),
          );
        }),
      ],
    );
  }

  Widget _buildBookmarksSection(BuildContext context, UserProgressState progress, WidgetRef ref, bool isDark) {
    if (progress.bookmarks.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF192620) : const Color(0xFFF7F5EE),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.gold.withValues(alpha: 0.2)),
        ),
        child: const Row(
          children: [
            Icon(Icons.bookmark_border, color: AppColors.gold),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'لم تقم بإضافة أي إشارات مرجعية بعد. يمكنك حفظ أي آية أثناء القراءة بالضغط عليها.',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 12),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'الإشارات المرجعية (${progress.bookmarks.length})',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Cairo',
                  ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...progress.bookmarks.map((b) {
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            elevation: 0.5,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              leading: const Icon(Icons.bookmark, color: AppColors.gold),
              title: Text(
                'سورة ${b.surahName} • آية ${b.ayahNumber}',
                style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13),
              ),
              subtitle: Text(
                b.ayahText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: 'AmiriQuran', fontSize: 14),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.copy, size: 18),
                    tooltip: 'نسخ نص الآية',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: '﴿ ${b.ayahText} ﴾ [سورة ${b.surahName}: ${b.ayahNumber}]'));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ الآية')));
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                    tooltip: 'حذف الإشارة',
                    onPressed: () => ref.read(userProgressProvider.notifier).removeBookmark(b.id),
                  ),
                ],
              ),
              onTap: () {
                context.go('/mushaf?page=${b.pageNumber}');
              },
            ),
          );
        }),
      ],
    );
  }
}
