import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// شاشة بداية خفيفة تعرض اسم التطبيق «جُود» بالتشكيل الكامل عند التشغيل ثم تتلاشى بسلاسة.
class JoodSplashOverlay extends StatefulWidget {
  final Duration holdDuration;
  final Duration fadeDuration;

  const JoodSplashOverlay({
    super.key,
    this.holdDuration = const Duration(milliseconds: 950),
    this.fadeDuration = const Duration(milliseconds: 350),
  });

  @override
  State<JoodSplashOverlay> createState() => _JoodSplashOverlayState();
}

class _JoodSplashOverlayState extends State<JoodSplashOverlay> {
  Timer? _dismissTimer;
  Timer? _removeTimer;
  bool _fadingOut = false;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _dismissTimer = Timer(widget.holdDuration, () {
      if (!mounted) return;
      setState(() => _fadingOut = true);
      _removeTimer = Timer(widget.fadeDuration, () {
        if (!mounted) return;
        setState(() => _dismissed = true);
      });
    });
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _removeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();

    return Positioned.fill(
      child: IgnorePointer(
        ignoring: _fadingOut,
        child: AnimatedOpacity(
          opacity: _fadingOut ? 0.0 : 1.0,
          duration: widget.fadeDuration,
          curve: Curves.easeOutCubic,
          child: Material(
            type: MaterialType.transparency,
            child: DecoratedBox(
            decoration: const BoxDecoration(
              color: Color(0xFF0F3D2E),
            ),
            child: SafeArea(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/images/app_icon.png',
                      width: 136,
                      height: 136,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const _SplashEmblem(),
                    ),
                    const SizedBox(height: 14),
                    const Padding(
                      padding: EdgeInsets.only(top: 8, bottom: 4, left: 16, right: 16),
                      child: Text(
                        'جُود',
                        textAlign: TextAlign.center,
                        textHeightBehavior: TextHeightBehavior(
                          applyHeightToFirstAscent: true,
                          applyHeightToLastDescent: true,
                        ),
                        strutStyle: StrutStyle(
                          fontFamily: 'Amiri',
                          fontSize: 48,
                          height: 1.65,
                          forceStrutHeight: true,
                        ),
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: 48,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFFAF6EE),
                          height: 1.65,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'منصة إتقان القرآن وأحكام التجويد',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.accentGoldLight,
                      ),
                    ),
                  ],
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

class _SplashEmblem extends StatelessWidget {
  const _SplashEmblem();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 78,
      height: 78,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [
            AppColors.bgCreamLight,
            AppColors.surfaceWarmLight,
          ],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        border: Border.all(
          color: AppColors.accentGoldLight,
          width: 2.0,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.vibrantGoldStart.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: const SizedBox.expand(
        child: Align(
          alignment: Alignment(0.0, -0.35),
          child: Text(
            'ج',
            textAlign: TextAlign.center,
            textHeightBehavior: TextHeightBehavior(
              applyHeightToFirstAscent: false,
              applyHeightToLastDescent: false,
            ),
            strutStyle: StrutStyle(
              forceStrutHeight: true,
              height: 1.0,
            ),
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: 45,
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
