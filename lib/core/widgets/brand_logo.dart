import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_colors.dart';
import 'vibrant_buttons.dart';

/// Shared visually dead-centered cream & gold 'ج' square emblem badge.
class _BrandJeemBadge extends StatelessWidget {
  final double size;
  final Color borderColor;
  final double borderWidth;
  final double shadowOpacity;

  const _BrandJeemBadge({
    required this.size,
    required this.borderColor,
    this.borderWidth = 1.4,
    this.shadowOpacity = 0.16,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.30),
        gradient: const LinearGradient(
          colors: [
            AppColors.bgCreamLight,
            AppColors.surfaceWarmLight,
          ],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        border: Border.all(
          color: borderColor.withValues(alpha: 0.95),
          width: borderWidth,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.vibrantGoldStart.withValues(alpha: 0.22),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: shadowOpacity),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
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
              fontSize: size * 0.58,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryDarkGreen,
              height: 1.0,
            ),
          ),
        ),
      ),
    );
  }
}

/// شارة حرف «ج» المستقلة القابلة للضغط للعودة الفورية إلى الشاشة الرئيسية
class BrandEmblemButton extends StatelessWidget {
  final double size;
  final VoidCallback? onTap;
  final Color? borderColor;

  const BrandEmblemButton({
    super.key,
    this.size = 32,
    this.onTap,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'العودة إلى الرئيسية',
      child: Semantics(
        button: true,
        label: 'شعار جُود - العودة إلى الرئيسية',
        child: TactilePressWrapper(
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(size * 0.32),
            child: InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                if (onTap != null) {
                  onTap!();
                } else {
                  GoRouter.maybeOf(context)?.go('/home');
                }
              },
              borderRadius: BorderRadius.circular(size * 0.32),
              splashColor: AppColors.vibrantGoldStart.withValues(alpha: 0.25),
              child: _BrandJeemBadge(
                size: size,
                borderColor: borderColor ?? AppColors.accentGoldLight,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// شعار تطبيق «جُود» بتصميم عربي أنيق مستوحى من ألوان التطبيق الفاتحة (العاجي الدافئ والذهب الأندلسي والزمردي)
class BrandLogo extends StatelessWidget {
  final double size;
  final bool showTagline;
  final Color? color;
  final bool isCentered;
  final bool? onDarkBackground;
  final VoidCallback? onTap;

  const BrandLogo({
    super.key,
    this.size = 36,
    this.showTagline = true,
    this.color,
    this.isCentered = false,
    this.onDarkBackground,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inheritedLuminance =
        DefaultTextStyle.of(context).style.color?.computeLuminance();
    final useLightForeground =
        onDarkBackground ??
        (isDark || (inheritedLuminance != null && inheritedLuminance > 0.45));

    final goldColor =
        color ?? (useLightForeground ? AppColors.accentGoldLight : AppColors.gold);
    final primaryTextColor =
        useLightForeground ? AppColors.textLight : AppColors.deepEmerald;
    final taglineColor = useLightForeground
        ? AppColors.accentGoldLight.withValues(alpha: 0.92)
        : AppColors.deepEmerald.withValues(alpha: 0.82);

    // شارة حرف «ج» مستوحاة من خلفية المصحف الفاتحة (#FAF8F2 / #F4EEDF) مع إطار ذهبي وخط زمردي واضح
    final emblemBadge = _BrandJeemBadge(
      size: size,
      borderColor: goldColor,
      borderWidth: 1.5,
      shadowOpacity: useLightForeground ? 0.22 : 0.08,
    );

    final wordmark = Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Text(
        'جُود',
        textHeightBehavior: const TextHeightBehavior(
          applyHeightToFirstAscent: true,
          applyHeightToLastDescent: true,
        ),
        strutStyle: StrutStyle(
          fontFamily: 'Amiri',
          fontSize: (size * 0.70).clamp(18.0, 26.0),
          height: 1.45,
          forceStrutHeight: true,
        ),
        style: TextStyle(
          fontFamily: 'Amiri',
          fontSize: (size * 0.70).clamp(18.0, 26.0),
          fontWeight: FontWeight.bold,
          color: primaryTextColor,
          height: 1.45,
        ),
      ),
    );

    final Widget content = isCentered
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    emblemBadge,
                    const SizedBox(width: 9),
                    wordmark,
                  ],
                ),
                if (showTagline) ...[
                  const SizedBox(height: 3),
                  Text(
                    'منصة إتقان القرآن وأحكام التجويد',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: (size * 0.30).clamp(9.5, 11.5),
                      color: taglineColor,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                    ),
                  ),
                ],
              ],
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              emblemBadge,
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    wordmark,
                    if (showTagline) ...[
                      const SizedBox(height: 2),
                      Text(
                        'منصة إتقان القرآن وأحكام التجويد',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: (size * 0.27).clamp(9.5, 11.5),
                          color: taglineColor,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap ?? () => GoRouter.maybeOf(context)?.go('/home'),
      child: content,
    );
  }
}
