import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/services/user_progress_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../jannah/data/jannah_overlay_service.dart';

/// شارة دائرية تفاعلية تعرض حرف «ج» داخل حلقة ذهبية متحركة تمثل نسبة إنجاز الورد اليومي.
class DailyWirdProgressBadge extends StatelessWidget {
  final double progress;
  final double size;
  final VoidCallback onTap;

  const DailyWirdProgressBadge({
    super.key,
    required this.progress,
    required this.onTap,
    this.size = 40.0,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    final isCompleted = clamped >= 1.0;

    return Tooltip(
      message: 'ملخص الورد اليومي (${(clamped * 100).round()}%)',
      child: Semantics(
        button: true,
        label: 'ملخص الورد اليومي ${(clamped * 100).round()} بالمئة',
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0.0, end: clamped),
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeOutCubic,
          builder: (context, animatedProgress, child) {
            return Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: isCompleted
                    ? [
                        BoxShadow(
                          color: const Color(0xFFE6C15A).withValues(alpha: 0.35),
                          blurRadius: 12,
                          spreadRadius: 1.5,
                        ),
                      ]
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: Material(
                type: MaterialType.circle,
                color: Colors.transparent,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  splashColor: const Color(0xFFE6C15A).withValues(alpha: 0.30),
                  highlightColor: const Color(0xFFE6C15A).withValues(alpha: 0.16),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    onTap();
                  },
                  child: CustomPaint(
                    painter: _GoldenProgressRingPainter(
                      progress: animatedProgress,
                      strokeWidth: 3.2,
                    ),
                    child: child,
                  ),
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(4.2),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFFFAF6EE),
              ),
              child: SizedBox.expand(
                child: Align(
                  alignment: const Alignment(0.0, -0.35),
                  child: Text(
                    'ج',
                    textAlign: TextAlign.center,
                    textHeightBehavior: const TextHeightBehavior(
                      applyHeightToFirstAscent: false,
                      applyHeightToLastDescent: false,
                    ),
                    strutStyle: const StrutStyle(
                      forceStrutHeight: true,
                      height: 1.0,
                    ),
                    style: TextStyle(
                      fontFamily: 'Amiri',
                      fontSize: size * 0.52,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F3D2E),
                      height: 1.0,
                    ),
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

class _GoldenProgressRingPainter extends CustomPainter {
  final double progress;
  final double strokeWidth;

  const _GoldenProgressRingPainter({
    required this.progress,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (radius <= 0) return;

    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = const Color(0xFFD4AF37).withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0.001) return;

    final sweepAngle = 2 * math.pi * progress.clamp(0.0, 1.0);
    const startAngle = -math.pi / 2;

    final activePaint = Paint()
      ..shader = const SweepGradient(
        startAngle: 0.0,
        endAngle: 2 * math.pi,
        colors: [
          Color(0xFFE6C15A),
          Color(0xFFC99A2E),
          Color(0xFFE6C15A),
        ],
        stops: [0.0, 0.55, 1.0],
        transform: GradientRotation(startAngle),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, startAngle, sweepAngle, false, activePaint);
  }

  @override
  bool shouldRepaint(covariant _GoldenProgressRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

/// نافذة ملخص سريعة لإنجاز الورد اليومي وأزرار المتابعة الفورية والتسبيح العائم.
Future<void> showDailyWirdQuickSummarySheet(
  BuildContext hostContext,
  WidgetRef ref,
) {
  return showModalBottomSheet<void>(
    context: hostContext,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      return Consumer(
        builder: (context, sheetRef, _) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final progress = sheetRef.watch(userProgressProvider);
          final overlayEnabled = sheetRef.watch(jannahOverlayEnabledProvider);

          final dailyGoal = progress.khatmaPlan.dailyGoal.clamp(1, 604);
          final todayPages = progress.todayPagesCount;
          final ratio = (todayPages / dailyGoal).clamp(0.0, 1.0);
          final percent = (ratio * 100).round();
          final remaining = (dailyGoal - todayPages).clamp(0, dailyGoal);
          final statusText = remaining == 0
              ? 'أتممت وردك اليومي بحمد الله'
              : 'تبقّى $remaining ${remaining == 1 ? 'صفحة' : 'صفحات'} لإتمام ورد اليوم';

          final sheetBg = isDark ? const Color(0xFF13241D) : const Color(0xFFFAF6EE);
          final cardBg = isDark ? const Color(0xFF1A3127) : Colors.white;
          final headingColor = AppColors.adaptiveHeading(isDark);
          final subTextColor = AppColors.adaptiveSecondaryText(isDark);

          return Directionality(
            textDirection: TextDirection.rtl,
            child: Container(
              decoration: BoxDecoration(
                color: sheetBg,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(
                  top: BorderSide(
                    color: const Color(0xFFD4AF37).withValues(alpha: 0.45),
                    width: 1.2,
                  ),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF0F3D2E),
                            border: Border.all(
                              color: const Color(0xFFE6C15A),
                              width: 1.5,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$percent%',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFFAF6EE),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ملخص ورد اليوم',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: headingColor,
                                ),
                              ),
                              Text(
                                statusText,
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  color: subTextColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _SummaryMetricTile(
                            cardBg: cardBg,
                            icon: Icons.menu_book_rounded,
                            label: 'صفحات اليوم',
                            value: '$todayPages / $dailyGoal',
                            valueColor: headingColor,
                            labelColor: subTextColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SummaryMetricTile(
                            cardBg: cardBg,
                            icon: Icons.local_fire_department_rounded,
                            label: 'السلسلة الحالية',
                            value: '${progress.streakDays} ${progress.streakDays == 1 ? 'يوم' : 'أيام'}',
                            valueColor: headingColor,
                            labelColor: subTextColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SummaryMetricTile(
                            cardBg: cardBg,
                            icon: Icons.verified_rounded,
                            label: 'آيات التسميع',
                            value: '${progress.totalPracticedAyahs}',
                            valueColor: headingColor,
                            labelColor: subTextColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF0F3D2E),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () {
                              Navigator.of(sheetCtx).pop();
                              GoRouter.maybeOf(hostContext)?.go(
                                '/mushaf?page=${progress.lastReadPage}',
                              );
                            },
                            icon: const Icon(Icons.menu_book_rounded, size: 18),
                            label: const Text(
                              'متابعة التلاوة',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: overlayEnabled
                                  ? const Color(0xFFE6C15A).withValues(alpha: 0.16)
                                  : Colors.transparent,
                              foregroundColor: isDark
                                  ? const Color(0xFFE6C15A)
                                  : const Color(0xFF8A6518),
                              side: BorderSide(
                                color: overlayEnabled
                                    ? const Color(0xFFE6C15A)
                                    : AppColors.gold.withValues(alpha: 0.7),
                                width: overlayEnabled ? 1.5 : 1.1,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () async {
                              HapticFeedback.lightImpact();
                              if (JannahOverlayService.isSupported) {
                                await sheetRef
                                    .read(jannahOverlayEnabledProvider.notifier)
                                    .setEnabled(context, !overlayEnabled);
                              } else {
                                Navigator.of(sheetCtx).pop();
                                GoRouter.maybeOf(hostContext)?.push('/jannah');
                              }
                            },
                            icon: Icon(
                              overlayEnabled
                                  ? Icons.bubble_chart_rounded
                                  : Icons.bubble_chart_outlined,
                              size: 18,
                            ),
                            label: Text(
                              overlayEnabled ? 'إيقاف التسبيح العائم' : 'التسبيح العائم',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

class _SummaryMetricTile extends StatelessWidget {
  final Color cardBg;
  final IconData icon;
  final String label;
  final String value;
  final Color valueColor;
  final Color labelColor;

  const _SummaryMetricTile({
    required this.cardBg,
    required this.icon,
    required this.label,
    required this.value,
    required this.valueColor,
    required this.labelColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: AppColors.gold),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: valueColor,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 10.5,
              color: labelColor,
            ),
          ),
        ],
      ),
    );
  }
}
