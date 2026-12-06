import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/vibrant_buttons.dart';
import '../../data/jannah_service.dart';

/// Compact interactive banner shared on Home & Progress screens to launch 'ابني جنتك'.
class JannahLaunchCard extends ConsumerWidget {
  const JannahLaunchCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jannah = ref.watch(jannahProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return TactilePressWrapper(
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [const Color(0xFF1A352A), const Color(0xFF10221B)]
                : [AppColors.bgCreamLight, AppColors.surfaceWarmLight],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppColors.vibrantGoldStart.withValues(alpha: 0.6),
            width: 1.2,
          ),
          boxShadow: AppColors.goldGlowShadow(intensity: isDark ? 0.25 : 0.35),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              HapticFeedback.lightImpact();
              context.push('/jannah');
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: AppColors.vibrantEmeraldGradient,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: AppColors.vibrantGoldStart, width: 1.2),
                      boxShadow: AppColors.emeraldGlowShadow(intensity: 0.45),
                    ),
                    child: const Icon(
                      Icons.mosque_rounded,
                      color: AppColors.accentGoldLight,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'ابني جنتك',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.adaptiveHeading(isDark),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                              decoration: BoxDecoration(
                                gradient: AppColors.vibrantGoldGradient,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'اليوم: ${jannah.todayTotal}',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryDeepEmerald,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'اغرس نخلاً وقصوراً بالأذكار • الإجمالي: ${jannah.allTimeTotal}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            color: AppColors.adaptiveSecondaryText(isDark),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: AppColors.adaptiveHeading(isDark),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
