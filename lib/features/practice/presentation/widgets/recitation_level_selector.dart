import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/vibrant_buttons.dart';
import '../../domain/models/evaluation_models.dart';

/// 3-tier progressive Recitation & Tajweed strictness selector card:
/// - مبتدئ (كلمات فقط)
/// - متوسط (تشكيل ونطق)
/// - متقن (تجويد ومخارج وأزمنة)
class RecitationLevelSelectorCard extends StatelessWidget {
  final EvaluationStrictness selectedLevel;
  final ValueChanged<EvaluationStrictness> onSelectLevel;
  final bool isDark;

  const RecitationLevelSelectorCard({
    super.key,
    required this.selectedLevel,
    required this.onSelectLevel,
    required this.isDark,
  });

  static IconData _iconFor(EvaluationStrictness level) => switch (level) {
        EvaluationStrictness.beginner => Icons.looks_one_rounded,
        EvaluationStrictness.intermediate => Icons.looks_two_rounded,
        EvaluationStrictness.advanced => Icons.workspace_premium_rounded,
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.adaptiveCardBackground(isDark),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.school_outlined, size: 18, color: AppColors.gold),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'مستوى التسميع والتصحيح',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.adaptiveHeading(isDark),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  gradient: AppColors.vibrantGoldGradient,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: AppColors.goldGlowShadow(intensity: 0.55),
                ),
                child: Text(
                  selectedLevel.subtitleBadge,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDeepEmerald,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (int i = 0; i < EvaluationStrictness.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: _LevelChipButton(
                    level: EvaluationStrictness.values[i],
                    icon: _iconFor(EvaluationStrictness.values[i]),
                    isSelected: EvaluationStrictness.values[i] == selectedLevel,
                    isDark: isDark,
                    onTap: () => onSelectLevel(EvaluationStrictness.values[i]),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : AppColors.surfaceWarmLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.info_outline, size: 14, color: AppColors.gold),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    selectedLevel.description,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      height: 1.4,
                      color: AppColors.adaptiveSecondaryText(isDark),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LevelChipButton extends StatelessWidget {
  final EvaluationStrictness level;
  final IconData icon;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _LevelChipButton({
    required this.level,
    required this.icon,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = isSelected
        ? AppColors.vibrantGoldStart
        : AppColors.vibrantGoldStart.withValues(alpha: isDark ? 0.25 : 0.35);

    return TactilePressWrapper(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          gradient: isSelected
              ? AppColors.vibrantEmeraldGradient
              : LinearGradient(
                  colors: isDark
                      ? [
                          Colors.white.withValues(alpha: 0.07),
                          Colors.white.withValues(alpha: 0.03),
                        ]
                      : [
                          Colors.white,
                          AppColors.surfaceWarmLight,
                        ],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: borderColor,
            width: isSelected ? 1.5 : 1.0,
          ),
          boxShadow: isSelected
              ? AppColors.emeraldGlowShadow(intensity: 0.85)
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.14 : 0.04),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(13),
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            splashColor: (isSelected
                    ? AppColors.accentGoldLight
                    : AppColors.vibrantEmeraldStart)
                .withValues(alpha: 0.2),
            onTap: () {
              HapticFeedback.lightImpact();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 19,
                    color: isSelected
                        ? AppColors.vibrantGoldStart
                        : AppColors.adaptiveHeading(isDark),
                  ),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      level.shortLabel,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: isSelected
                            ? Colors.white
                            : AppColors.adaptiveHeading(isDark),
                      ),
                    ),
                  ),
                  const SizedBox(height: 1),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      level.subtitleBadge,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: isSelected
                            ? AppColors.accentGoldLight
                            : AppColors.adaptiveSecondaryText(isDark),
                      ),
                    ),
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
