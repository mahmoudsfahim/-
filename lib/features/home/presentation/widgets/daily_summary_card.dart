import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/vibrant_buttons.dart';

/// بطاقة ملخص التلاوة اليومي في أعلى الشاشة الرئيسية بتصميم RTL أنيق وقابل لإعادة الاستخدام
class DailySummaryCard extends StatelessWidget {
  final int streakDays;
  final int todayPagesCount;
  final int dailyGoalPages;
  final int lastReadPage;
  final VoidCallback onContinueReading;
  final VoidCallback? onQuickPractice;

  const DailySummaryCard({
    super.key,
    required this.streakDays,
    required this.todayPagesCount,
    required this.dailyGoalPages,
    required this.lastReadPage,
    required this.onContinueReading,
    this.onQuickPractice,
  });

  String _formatStreakText(int days) {
    if (days == 1) return 'يوم واحد متتالي';
    if (days == 2) return 'يومان متتاليان';
    return '$days أيام متتالية';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final goal = dailyGoalPages > 0 ? dailyGoalPages : 4;
    final fraction = (todayPagesCount / goal).clamp(0.0, 1.0);
    final remaining = (goal - todayPagesCount).clamp(0, goal);
    final isGoalCompleted = todayPagesCount >= goal;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1A3229), const Color(0xFF0E1F19)]
              : [AppColors.primaryDarkGreen, const Color(0xFF14523E)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.accentGold.withValues(alpha: 0.35),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : AppColors.primaryDarkGreen)
                .withValues(alpha: isDark ? 0.35 : 0.18),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: AppColors.accentGold.withValues(alpha: 0.18),
                  border: Border.all(color: AppColors.accentGold, width: 1.5),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.local_fire_department_rounded,
                  color: AppColors.accentGoldLight,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'سلسلة التعلّم والتلاوة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: Colors.white70,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_formatStreakText(streakDays)} 🔥',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textLight,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: VibrantGradientButton.gold(
                  label: 'متابعة صـ $lastReadPage',
                  icon: Icons.menu_book_rounded,
                  iconSize: 16,
                  fontSize: 12,
                  borderRadius: 12,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  onPressed: onContinueReading,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'اليوم: $todayPagesCount/$goal صـ',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    color: AppColors.accentGoldLight,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isGoalCompleted
                      ? 'أتممت وِرد اليوم بحمد الله'
                      : 'متبقّي $remaining صفحات لوِرد اليوم',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: fraction,
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.accentGoldLight,
                    ),
                    minHeight: 7,
                  ),
                ),
              ),
              if (onQuickPractice != null) ...[
                const SizedBox(width: 10),
                TactilePressWrapper(
                  child: Material(
                    color: AppColors.vibrantGoldStart.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(9),
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        onQuickPractice!();
                      },
                      borderRadius: BorderRadius.circular(9),
                      splashColor: AppColors.accentGoldLight.withValues(alpha: 0.25),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: AppColors.vibrantGoldStart.withValues(alpha: 0.75),
                          ),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.mic_rounded,
                              size: 14,
                              color: AppColors.accentGoldLight,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'تسميع',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
