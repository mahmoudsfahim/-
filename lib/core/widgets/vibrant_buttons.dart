import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';

enum VibrantButtonVariant {
  emerald,
  gold,
  goldOutline,
}

/// Wraps any tappable surface in a subtle scale-on-press feedback animation.
class TactilePressWrapper extends StatefulWidget {
  final Widget child;
  final double pressedScale;
  final Duration duration;

  const TactilePressWrapper({
    super.key,
    required this.child,
    this.pressedScale = 0.96,
    this.duration = const Duration(milliseconds: 110),
  });

  @override
  State<TactilePressWrapper> createState() => _TactilePressWrapperState();
}

class _TactilePressWrapperState extends State<TactilePressWrapper> {
  bool _isPressed = false;

  void _setPressed(bool value) {
    if (_isPressed != value && mounted) {
      setState(() => _isPressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _isPressed ? widget.pressedScale : 1.0,
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Reusable vibrant gradient button matching Jood's emerald & gold identity
/// with soft glowing shadows, InkWell ripple, scale animation, and light haptics.
class VibrantGradientButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final VibrantButtonVariant variant;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double fontSize;
  final double iconSize;
  final bool enableHaptics;

  const VibrantGradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = VibrantButtonVariant.emerald,
    this.borderRadius = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    this.fontSize = 13.5,
    this.iconSize = 19,
    this.enableHaptics = true,
  });

  const VibrantGradientButton.emerald({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.borderRadius = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    this.fontSize = 13.5,
    this.iconSize = 19,
    this.enableHaptics = true,
  }) : variant = VibrantButtonVariant.emerald;

  const VibrantGradientButton.gold({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.borderRadius = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    this.fontSize = 13.5,
    this.iconSize = 19,
    this.enableHaptics = true,
  }) : variant = VibrantButtonVariant.gold;

  const VibrantGradientButton.goldOutline({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.borderRadius = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    this.fontSize = 13.5,
    this.iconSize = 19,
    this.enableHaptics = true,
  }) : variant = VibrantButtonVariant.goldOutline;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = onPressed != null;

    final BoxDecoration decoration;
    final Color textColor;
    final Color iconColor;
    final Color splashColor;

    switch (variant) {
      case VibrantButtonVariant.emerald:
        decoration = BoxDecoration(
          gradient: AppColors.vibrantEmeraldGradient,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(
            color: AppColors.vibrantGoldStart.withValues(alpha: 0.65),
            width: 1.1,
          ),
          boxShadow: enabled ? AppColors.emeraldGlowShadow() : null,
        );
        textColor = Colors.white;
        iconColor = AppColors.accentGoldLight;
        splashColor = AppColors.accentGoldLight.withValues(alpha: 0.24);
        break;
      case VibrantButtonVariant.gold:
        decoration = BoxDecoration(
          gradient: AppColors.vibrantGoldGradient,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.35),
            width: 1.0,
          ),
          boxShadow: enabled ? AppColors.goldGlowShadow() : null,
        );
        textColor = AppColors.primaryDeepEmerald;
        iconColor = AppColors.primaryDeepEmerald;
        splashColor = Colors.white.withValues(alpha: 0.30);
        break;
      case VibrantButtonVariant.goldOutline:
        decoration = BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [
                    AppColors.vibrantGoldStart.withValues(alpha: 0.22),
                    AppColors.vibrantEmeraldEnd.withValues(alpha: 0.30),
                  ]
                : [
                    AppColors.vibrantGoldStart.withValues(alpha: 0.16),
                    AppColors.bgCreamLight,
                  ],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(
            color: AppColors.vibrantGoldStart.withValues(alpha: 0.85),
            width: 1.3,
          ),
          boxShadow: enabled ? AppColors.goldGlowShadow(intensity: 0.45) : null,
        );
        textColor = isDark ? AppColors.accentGoldLight : AppColors.primaryDarkGreen;
        iconColor = isDark ? AppColors.vibrantGoldStart : AppColors.vibrantGoldEnd;
        splashColor = AppColors.vibrantGoldStart.withValues(alpha: 0.20);
        break;
    }

    return Opacity(
      opacity: enabled ? 1.0 : 0.5,
      child: TactilePressWrapper(
        child: Container(
          decoration: decoration,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(borderRadius),
            child: InkWell(
              borderRadius: BorderRadius.circular(borderRadius),
              splashColor: splashColor,
              highlightColor: splashColor.withValues(alpha: 0.5),
              onTap: onPressed == null
                  ? null
                  : () {
                      if (enableHaptics) {
                        HapticFeedback.lightImpact();
                      }
                      onPressed!();
                    },
              child: Padding(
                padding: padding,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: iconSize, color: iconColor),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: fontSize,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
