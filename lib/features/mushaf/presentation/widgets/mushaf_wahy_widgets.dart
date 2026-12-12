import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/services/audio_player_service.dart';
import '../../../../core/services/user_progress_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/qcf_lines_repository.dart';
import '../../data/quran_repository.dart';
import '../../domain/models/ayah.dart';

/// Formats an Ayah for clipboard copying (with or without Uthmani diacritics/marks).
/// Example: ﴿نص الآية هنا﴾ [سورة النساء: آية 43]
String formatAyahForCopy(Ayah ayah, {required bool withDiacritics}) {
  String body = ayah.text.trim();
  if (!withDiacritics) {
    body = body
        .replaceAll('ٱ', 'ا')
        .replaceAll(
          RegExp(r'[ؐ-ًؚ-ٰٟۖ-ۭـ]'),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
  return '﴿$body﴾ [سورة ${ayah.surahName}: آية ${ayah.numberInSurah}]';
}

/// Copies the formatted Ayah to the clipboard with haptic feedback and a clear SnackBar.
Future<void> copyAyahWithFeedback(
  BuildContext context,
  Ayah ayah, {
  required bool withDiacritics,
}) async {
  HapticFeedback.lightImpact();
  final formatted = formatAyahForCopy(ayah, withDiacritics: withDiacritics);
  await Clipboard.setData(ClipboardData(text: formatted));
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.hideCurrentSnackBar();
  messenger?.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
      backgroundColor: AppColors.deepEmerald,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      content: Text(
        withDiacritics
            ? 'تم نسخ الآية بنجاح (بالتشكيل)'
            : 'تم نسخ الآية بنجاح (بدون تشكيل)',
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    ),
  );
}

/// Tracks the active Mushaf page (1..604) so unified overlays in MainScaffold can recite it.
final mushafCurrentPageProvider = StateProvider<int>((ref) => 1);

/// Tracks the currently selected Ayah in MushafScreen for the unified quick action bar.
class MushafSelectedAyahState {
  final Ayah ayah;
  final List<Ayah> pageAyahs;

  const MushafSelectedAyahState({
    required this.ayah,
    required this.pageAyahs,
  });
}

final mushafSelectedAyahProvider =
    StateProvider<MushafSelectedAyahState?>((ref) => null);

/// Four eye-friendly reading paper themes inspired by Wahy Mushaf.
enum MushafPaperTheme {
  warmPaper,
  pureWhite,
  darkSlate,
  amoledBlack,
}

class MushafPaperPalette {
  final MushafPaperTheme theme;
  final String label;
  final Color background;
  final Color surfaceBg;
  final Color surfaceBorder;
  final Color textColor;
  final Color subtleText;
  final Color ornamentColor;
  final Color accentColor;
  final Color selectionHighlight;
  final Color playingHighlight;
  final Color headerPillBg;
  final bool isDark;

  const MushafPaperPalette({
    required this.theme,
    required this.label,
    required this.background,
    required this.surfaceBg,
    required this.surfaceBorder,
    required this.textColor,
    required this.subtleText,
    required this.ornamentColor,
    required this.accentColor,
    required this.selectionHighlight,
    required this.playingHighlight,
    required this.headerPillBg,
    required this.isDark,
  });

  static MushafPaperPalette of(MushafPaperTheme theme) {
    switch (theme) {
      case MushafPaperTheme.warmPaper:
        return MushafPaperPalette(
          theme: theme,
          label: 'ورقي دافئ',
          background: const Color(0xFFFAF4E6),
          surfaceBg: const Color(0xFFFFFDF8),
          surfaceBorder: const Color(0xFFB58E43).withValues(alpha: 0.42),
          textColor: Colors.black,
          subtleText: const Color(0xFF4A4032),
          ornamentColor: const Color(0xFFB58E43),
          accentColor: const Color(0xFF0A2E22),
          selectionHighlight: const Color(0xFFC5A059).withValues(alpha: 0.22),
          playingHighlight: const Color(0xFF114232).withValues(alpha: 0.16),
          headerPillBg: const Color(0xFFC5A059).withValues(alpha: 0.12),
          isDark: false,
        );
      case MushafPaperTheme.pureWhite:
        return MushafPaperPalette(
          theme: theme,
          label: 'أبيض ناصع',
          background: const Color(0xFFFFFFFF),
          // Distinct soft pearl-emerald tint so bars/cards never look white-on-white
          surfaceBg: const Color(0xFFF3F6F4),
          surfaceBorder: const Color(0xFF0F3D2E).withValues(alpha: 0.22),
          textColor: Colors.black,
          subtleText: const Color(0xFF42484C),
          ornamentColor: const Color(0xFF9E7B2F),
          accentColor: const Color(0xFF0F3D2E),
          selectionHighlight: const Color(0xFF114232).withValues(alpha: 0.16),
          playingHighlight: const Color(0xFFC5A059).withValues(alpha: 0.20),
          headerPillBg: const Color(0xFF114232).withValues(alpha: 0.08),
          isDark: false,
        );
      case MushafPaperTheme.darkSlate:
        return MushafPaperPalette(
          theme: theme,
          label: 'ليلي مريح',
          background: const Color(0xFF1A2226),
          surfaceBg: const Color(0xFF222D32),
          surfaceBorder: const Color(0xFFCFA958).withValues(alpha: 0.38),
          textColor: const Color(0xFFF4F7F8),
          subtleText: const Color(0xFFA7B7C0),
          ornamentColor: const Color(0xFFCFA958),
          accentColor: const Color(0xFFE2BE6E),
          selectionHighlight: const Color(0xFFD9B664).withValues(alpha: 0.20),
          playingHighlight: const Color(0xFF4CA67C).withValues(alpha: 0.22),
          headerPillBg: const Color(0xFFCFA958).withValues(alpha: 0.14),
          isDark: true,
        );
      case MushafPaperTheme.amoledBlack:
        return MushafPaperPalette(
          theme: theme,
          label: 'ليلي AMOLED',
          background: const Color(0xFF000000),
          // Elevated charcoal card surface so controls stand out clearly on pure black
          surfaceBg: const Color(0xFF141917),
          surfaceBorder: const Color(0xFFCBA656).withValues(alpha: 0.45),
          textColor: const Color(0xFFFFFFFF),
          subtleText: const Color(0xFFA4B0AC),
          ornamentColor: const Color(0xFFCBA656),
          accentColor: const Color(0xFFE2BE6E),
          selectionHighlight: const Color(0xFFD8B563).withValues(alpha: 0.20),
          playingHighlight: const Color(0xFF4CA67C).withValues(alpha: 0.24),
          headerPillBg: const Color(0xFFCBA656).withValues(alpha: 0.15),
          isDark: true,
        );
    }
  }
}

class MushafPaperThemeNotifier extends StateNotifier<MushafPaperTheme> {
  static const _prefsKey = 'mushaf_paper_theme_v1';

  MushafPaperThemeNotifier() : super(MushafPaperTheme.warmPaper) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final idx = prefs.getInt(_prefsKey);
      if (idx != null && idx >= 0 && idx < MushafPaperTheme.values.length) {
        state = MushafPaperTheme.values[idx];
      }
    } catch (_) {}
  }

  Future<void> setTheme(MushafPaperTheme theme) async {
    state = theme;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefsKey, theme.index);
    } catch (_) {}
  }
}

final mushafPaperThemeProvider =
    StateNotifierProvider<MushafPaperThemeNotifier, MushafPaperTheme>(
  (ref) => MushafPaperThemeNotifier(),
);

/// Opens the 4-theme selector sheet on the ROOT navigator so it always renders
/// cleanly above JoodNavigationBar and MushafAudioBar without any Z-index overlap.
Future<void> showMushafPaperThemeSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    barrierColor: Colors.black.withValues(alpha: 0.65),
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return Consumer(
        builder: (context, ref, _) {
          final currentTheme = ref.watch(mushafPaperThemeProvider);
          final palette = MushafPaperPalette.of(currentTheme);

          return SafeArea(
            top: false,
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
              decoration: BoxDecoration(
                color: palette.surfaceBg,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: palette.surfaceBorder, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: palette.isDark ? 0.5 : 0.22),
                    blurRadius: 22,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: palette.subtleText.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.auto_stories_rounded, color: palette.ornamentColor, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'مظهر ورق المصحف',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: palette.textColor,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.close_rounded, size: 20, color: palette.subtleText),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: MushafPaperTheme.values.map((t) {
                      final p = MushafPaperPalette.of(t);
                      final selected = t == currentTheme;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref.read(mushafPaperThemeProvider.notifier).setTheme(t);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                              decoration: BoxDecoration(
                                color: p.background,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: selected
                                      ? AppColors.gold
                                      : p.ornamentColor.withValues(alpha: 0.4),
                                  width: selected ? 2.3 : 1.0,
                                ),
                                boxShadow: selected
                                    ? [
                                        BoxShadow(
                                          color: AppColors.gold.withValues(alpha: 0.30),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'أبجد',
                                    style: TextStyle(
                                      fontFamily: 'UthmanicHafs',
                                      fontFamilyFallback: const ['AmiriQuran', 'Amiri'],
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: p.textColor,
                                      height: 1.3,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    p.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 10.5,
                                      fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                                      color: p.textColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Classic Islamic vector cartouche for Surah titles (Wahy-style).
class WahySurahHeaderOrnament extends StatelessWidget {
  final String surahName;
  final int? surahNumber;
  final MushafPaperPalette palette;
  final double availableHeight;

  const WahySurahHeaderOrnament({
    super.key,
    required this.surahName,
    this.surahNumber,
    required this.palette,
    required this.availableHeight,
  });

  @override
  Widget build(BuildContext context) {
    final verticalMargin = availableHeight < 28 ? 0.5 : 1.5;
    final useQcfSurahGlyph = surahNumber != null && surahNumber! >= 1 && surahNumber! <= 114;
    final qcfGlyphStyle = TextStyle(
      fontFamily: 'SurahNames',
      fontFamilyFallback: const ['Amiri'],
      fontSize: (availableHeight * 0.72).clamp(16.0, 28.0),
      color: palette.accentColor,
      height: 1.2,
    );

    return Semantics(
      label: 'سُورَةُ $surahName',
      child: Container(
        margin: EdgeInsets.symmetric(vertical: verticalMargin),
        child: CustomPaint(
          painter: _IslamicSurahCartouchePainter(
            strokeColor: palette.ornamentColor,
            fillColor: palette.ornamentColor.withValues(alpha: palette.isDark ? 0.13 : 0.09),
            accentColor: palette.accentColor.withValues(alpha: palette.isDark ? 0.45 : 0.25),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 24,
              vertical: (availableHeight * 0.08).clamp(1.5, 4.5),
            ),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: useQcfSurahGlyph
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        textDirection: TextDirection.rtl,
                        children: [
                          Text(
                            qcfSurahWordPrefixGlyph,
                            maxLines: 1,
                            textHeightBehavior: const TextHeightBehavior(
                              applyHeightToFirstAscent: true,
                              applyHeightToLastDescent: true,
                            ),
                            style: qcfGlyphStyle,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            qcfSurahTitleOnlyGlyph(surahNumber!),
                            maxLines: 1,
                            textHeightBehavior: const TextHeightBehavior(
                              applyHeightToFirstAscent: true,
                              applyHeightToLastDescent: true,
                            ),
                            style: qcfGlyphStyle,
                          ),
                        ],
                      )
                    : Text(
                        'سُورَةُ $surahName',
                        maxLines: 1,
                        textDirection: TextDirection.rtl,
                        textHeightBehavior: const TextHeightBehavior(
                          applyHeightToFirstAscent: true,
                          applyHeightToLastDescent: true,
                        ),
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontSize: (availableHeight * 0.56).clamp(13.0, 21.0),
                          fontWeight: FontWeight.bold,
                          color: palette.accentColor,
                          height: 1.3,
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

class _IslamicSurahCartouchePainter extends CustomPainter {
  final Color strokeColor;
  final Color fillColor;
  final Color accentColor;

  const _IslamicSurahCartouchePainter({
    required this.strokeColor,
    required this.fillColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final h = size.height;
    final w = size.width;
    final midY = h / 2;
    final tip = (h * 0.42).clamp(8.0, 18.0);
    const inset = 2.0;

    Path buildCartouche(double pad) {
      final t = (tip - pad * 0.4).clamp(5.0, tip);
      final left = pad;
      final right = w - pad;
      final top = pad;
      final bottom = h - pad;
      return Path()
        ..moveTo(left + t, top)
        ..lineTo(right - t, top)
        ..quadraticBezierTo(right - t * 0.35, top + (midY - top) * 0.35, right, midY)
        ..quadraticBezierTo(right - t * 0.35, bottom - (bottom - midY) * 0.35, right - t, bottom)
        ..lineTo(left + t, bottom)
        ..quadraticBezierTo(left + t * 0.35, bottom - (bottom - midY) * 0.35, left, midY)
        ..quadraticBezierTo(left + t * 0.35, top + (midY - top) * 0.35, left + t, top)
        ..close();
    }

    final outerPath = buildCartouche(inset);
    final innerPath = buildCartouche(inset + 2.6);

    canvas.drawPath(
      outerPath,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );

    canvas.drawPath(
      outerPath,
      Paint()
        ..color = strokeColor.withValues(alpha: 0.78)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.05,
    );
    canvas.drawPath(
      innerPath,
      Paint()
        ..color = strokeColor.withValues(alpha: 0.38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7,
    );

    final diamondR = (h * 0.13).clamp(2.5, 4.5);
    final diamondPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.fill;

    for (final cx in [inset + tip * 0.72, w - inset - tip * 0.72]) {
      final diamond = Path()
        ..moveTo(cx, midY - diamondR)
        ..lineTo(cx + diamondR, midY)
        ..lineTo(cx, midY + diamondR)
        ..lineTo(cx - diamondR, midY)
        ..close();
      canvas.drawPath(diamond, diamondPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _IslamicSurahCartouchePainter oldDelegate) {
    return oldDelegate.strokeColor != strokeColor ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.accentColor != accentColor;
  }
}

/// Converts Western ASCII digits ('0'..'9') to Arabic-Indic numerals ('٠'..'٩').
String toArabicIndicDigits(Object value) {
  const digits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  final raw = value.toString();
  final buf = StringBuffer();
  for (int i = 0; i < raw.length; i++) {
    final code = raw.codeUnitAt(i);
    if (code >= 48 && code <= 57) {
      buf.write(digits[code - 48]);
    } else {
      buf.writeCharCode(code);
    }
  }
  return buf.toString();
}

/// Converts a [TextSpan] tree into a stroke-only [TextSpan] tree for crisp
/// bold ink thickening on single-weight calligraphic fonts (like MadinahMushaf).
TextSpan buildStrokeTextSpan(TextSpan source, double strokeWidth, Color defaultColor) {
  final effectiveColor = source.style?.color ?? defaultColor;
  final strokeStyle = (source.style ?? const TextStyle()).copyWith(
    color: null,
    backgroundColor: null,
    background: null,
    foreground: Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeJoin = StrokeJoin.round
      ..color = effectiveColor,
  );
  return TextSpan(
    text: source.text,
    style: strokeStyle,
    children: source.children
        ?.map((child) {
          if (child is TextSpan) {
            return buildStrokeTextSpan(child, strokeWidth, effectiveColor);
          }
          if (child is WidgetSpan) {
            return WidgetSpan(
              alignment: child.alignment,
              baseline: child.baseline,
              style: child.style,
              child: Opacity(opacity: 0.0, child: child.child),
            );
          }
          return child;
        })
        .toList(),
  );
}

/// Renders crisp, bold calligraphic Quran text by pairing a subtle round
/// stroke pass behind the solid ink fill pass (synthesizing authentic bold
/// Madinah Mushaf ink weight without blurring diacritics).
class CrispMadinahText extends StatelessWidget {
  final TextSpan span;
  final Color defaultColor;
  final double strokeWidth;
  final TextAlign textAlign;
  final int? maxLines;
  final bool softWrap;
  final TextHeightBehavior? textHeightBehavior;

  const CrispMadinahText({
    super.key,
    required this.span,
    required this.defaultColor,
    required this.strokeWidth,
    this.textAlign = TextAlign.start,
    this.maxLines,
    this.softWrap = true,
    this.textHeightBehavior,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        IgnorePointer(
          child: Text.rich(
            buildStrokeTextSpan(span, strokeWidth, defaultColor),
            textDirection: TextDirection.rtl,
            textAlign: textAlign,
            maxLines: maxLines,
            softWrap: softWrap,
            textHeightBehavior: textHeightBehavior,
          ),
        ),
        Text.rich(
          span,
          textDirection: TextDirection.rtl,
          textAlign: textAlign,
          maxLines: maxLines,
          softWrap: softWrap,
          textHeightBehavior: textHeightBehavior,
        ),
      ],
    );
  }
}

/// Classic scalloped Madinah Mushaf Ayah-end medallion rendered with crisp
/// vector gold ornament petals and centered Arabic-Indic numeral.
class MadinahAyahMedallion extends StatelessWidget {
  final String numberText;
  final double baseFontSize;
  final Color ornamentColor;
  final Color textColor;
  final bool isHighlighted;

  const MadinahAyahMedallion({
    super.key,
    required this.numberText,
    required this.baseFontSize,
    required this.ornamentColor,
    required this.textColor,
    this.isHighlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final size = (baseFontSize * 0.96).clamp(18.0, 29.0);
    final digitCount = numberText.trim().length;
    final numFontSize = (size * (digitCount >= 3 ? 0.36 : 0.43)).clamp(8.5, 13.5);

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MadinahRosettePainter(
          strokeColor: ornamentColor,
          fillColor: ornamentColor.withValues(alpha: isHighlighted ? 0.24 : 0.10),
        ),
        child: Center(
          child: Text(
            toArabicIndicDigits(numberText.trim()),
            textDirection: TextDirection.rtl,
            textHeightBehavior: const TextHeightBehavior(
              applyHeightToFirstAscent: false,
              applyHeightToLastDescent: false,
            ),
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: numFontSize,
              fontWeight: FontWeight.bold,
              color: textColor,
              height: 1.0,
            ),
          ),
        ),
      ),
    );
  }
}

class _MadinahRosettePainter extends CustomPainter {
  final Color strokeColor;
  final Color fillColor;

  const _MadinahRosettePainter({
    required this.strokeColor,
    required this.fillColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final outerR = (size.width.coerceMin(size.height) / 2) - 1.0;
    final innerR = outerR * 0.78;
    const lobes = 8;

    final path = Path();
    for (int i = 0; i < lobes; i++) {
      final a1 = (i * 2 * math.pi) / lobes;
      final aMid = ((i + 0.5) * 2 * math.pi) / lobes;
      final a2 = ((i + 1) * 2 * math.pi) / lobes;
      final x1 = cx + innerR * math.cos(a1);
      final y1 = cy + innerR * math.sin(a1);
      final xCtrl = cx + (outerR * 1.06) * math.cos(aMid);
      final yCtrl = cy + (outerR * 1.06) * math.sin(aMid);
      final x2 = cx + innerR * math.cos(a2);
      final y2 = cy + innerR * math.sin(a2);
      if (i == 0) path.moveTo(x1, y1);
      path.quadraticBezierTo(xCtrl, yCtrl, x2, y2);
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = strokeColor.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.05,
    );
    canvas.drawCircle(
      Offset(cx, cy),
      innerR * 0.82,
      Paint()
        ..color = strokeColor.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.65,
    );
  }

  @override
  bool shouldRepaint(covariant _MadinahRosettePainter oldDelegate) {
    return oldDelegate.strokeColor != strokeColor ||
        oldDelegate.fillColor != fillColor;
  }
}

extension on double {
  double coerceMin(double other) => this < other ? this : other;
}

/// Floating "تلاوة الصفحة كاملة" pill inside MainScaffold's unified bottom Column
/// when no audio is currently active and Mushaf overlay bars are visible.
class MushafRecitePagePill extends ConsumerWidget {
  final MushafPaperPalette palette;

  const MushafRecitePagePill({
    super.key,
    required this.palette,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentPage = ref.watch(mushafCurrentPageProvider);
    final saved = ref.watch(quranAudioProvider.select((s) => s.savedProgress));
    final pillBg = palette.isDark ? palette.surfaceBg : AppColors.deepEmerald;

    return Center(
      heightFactor: 1.0,
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          Material(
        color: pillBg,
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: palette.isDark ? 0.5 : 0.22),
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () async {
            HapticFeedback.lightImpact();
            try {
              final pageData =
                  await ref.read(quranRepositoryProvider).getPageData(currentPage);
              if (pageData.ayahs.isEmpty) return;
              ref.read(quranAudioProvider.notifier).playAyah(
                    pageData.ayahs.first,
                    playlist: pageData.ayahs,
                  );
            } catch (_) {}
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.70),
                width: 1.1,
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.play_circle_filled_rounded,
                  size: 20,
                  color: AppColors.goldLight,
                ),
                SizedBox(width: 8),
                Text(
                  'تلاوة الصفحة كاملة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
          if (saved != null)
            Material(
              color: palette.surfaceBg,
              elevation: 6,
              shadowColor: Colors.black.withValues(alpha: palette.isDark ? 0.5 : 0.20),
              borderRadius: BorderRadius.circular(24),
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () {
                  HapticFeedback.lightImpact();
                  ref.read(quranAudioProvider.notifier).resumeLastListening();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: palette.surfaceBorder, width: 1.15),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.restore_rounded, size: 18, color: palette.ornamentColor),
                      const SizedBox(width: 6),
                      Text(
                        'استكمال (${saved.surahName}: ${saved.ayahInSurah})',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: palette.textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Case B — Compact Mini Floating Media Pill shown in Fullscreen/Immersive Mushaf mode
/// ONLY when audio is active: Play/Pause + Surah/Ayah + Expand + Close (X).
class MushafMiniFloatingPill extends ConsumerWidget {
  final MushafPaperPalette palette;
  final VoidCallback onExpand;

  const MushafMiniFloatingPill({
    super.key,
    required this.palette,
    required this.onExpand,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audioState = ref.watch(quranAudioProvider);
    final ayah = audioState.currentAyah;
    if (ayah == null) return const SizedBox.shrink();
    final audioNotifier = ref.read(quranAudioProvider.notifier);

    return Material(
      color: palette.surfaceBg,
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: palette.isDark ? 0.55 : 0.20),
      borderRadius: BorderRadius.circular(26),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: palette.surfaceBorder, width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.drag_indicator_rounded,
              size: 14,
              color: palette.subtleText.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 2),
            audioState.isLoading
                ? SizedBox(
                    width: 26,
                    height: 26,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: palette.accentColor,
                      ),
                    ),
                  )
                : InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => audioNotifier.togglePlayPause(),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        audioState.isPlaying
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_filled_rounded,
                        size: 26,
                        color: palette.accentColor,
                      ),
                    ),
                  ),
            const SizedBox(width: 8),
            Flexible(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onExpand,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    'سورة ${ayah.surahName} • آية ${ayah.numberInSurah}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: palette.textColor,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onExpand,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.keyboard_arrow_up_rounded,
                  size: 20,
                  color: palette.ornamentColor,
                ),
              ),
            ),
            const SizedBox(width: 2),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => audioNotifier.stop(),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.close_rounded,
                  size: 17,
                  color: palette.subtleText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact, Wahy-style bottom action bar for a selected Ayah:
/// Play from Ayah, Inline Tafseer Muyassar, Bookmark, Copy, Share, and Full Details.
class WahyAyahQuickBar extends ConsumerStatefulWidget {
  final Ayah ayah;
  final List<Ayah> pageAyahs;
  final MushafPaperPalette palette;
  final VoidCallback onClose;
  final VoidCallback onOpenFullDetails;

  const WahyAyahQuickBar({
    super.key,
    required this.ayah,
    required this.pageAyahs,
    required this.palette,
    required this.onClose,
    required this.onOpenFullDetails,
  });

  @override
  ConsumerState<WahyAyahQuickBar> createState() => _WahyAyahQuickBarState();
}

class _WahyAyahQuickBarState extends ConsumerState<WahyAyahQuickBar> {
  bool _showTafseer = false;
  bool _showPlayModes = false;
  bool _showCopyModes = false;
  bool _loadingTafseer = false;
  String? _tafseerText;

  @override
  void didUpdateWidget(covariant WahyAyahQuickBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ayah.number != widget.ayah.number) {
      _showTafseer = false;
      _showPlayModes = false;
      _showCopyModes = false;
      _loadingTafseer = false;
      _tafseerText = null;
    }
  }

  Future<void> _toggleTafseer() async {
    if (_showTafseer) {
      setState(() => _showTafseer = false);
      return;
    }
    setState(() {
      _showTafseer = true;
      _showPlayModes = false;
      _showCopyModes = false;
    });
    if (_tafseerText != null || _loadingTafseer) return;

    setState(() => _loadingTafseer = true);
    try {
      final text = await ref
          .read(quranRepositoryProvider)
          .getAyahTafseer(widget.ayah.surahNumber, widget.ayah.numberInSurah);
      if (mounted) {
        setState(() {
          _tafseerText =
              text.trim().isEmpty ? 'لا يتوفر تفسير لهذه الآية حالياً.' : text;
          _loadingTafseer = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _tafseerText = 'تعذر تحميل التفسير الميسر.';
          _loadingTafseer = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final audioState = ref.watch(quranAudioProvider);
    final audioNotifier = ref.read(quranAudioProvider.notifier);
    final saved = audioState.savedProgress;
    final isBookmarked = ref.watch(userProgressProvider).bookmarks.any(
          (b) =>
              b.surahNumber == widget.ayah.surahNumber &&
              b.ayahNumber == widget.ayah.numberInSurah,
        );
    final iconColor = p.accentColor;

    return Center(
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: p.surfaceBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.surfaceBorder, width: 1.25),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: p.isDark ? 0.55 : 0.20),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: p.ornamentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'سورة ${widget.ayah.surahName} • آية ${widget.ayah.numberInSurah}',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: p.accentColor,
                      ),
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: widget.onOpenFullDetails,
                    icon: Icon(Icons.auto_awesome_outlined, size: 15, color: p.ornamentColor),
                    label: Text(
                      'التجويد والمزيد',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: p.ornamentColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: widget.onClose,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(Icons.close_rounded, size: 18, color: p.subtleText),
                    ),
                  ),
                ],
              ),

              // 1. Inline Playback Modes Drawer (4 modes)
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: _showPlayModes
                    ? Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: p.background,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: p.ornamentColor.withValues(alpha: 0.30),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _MiniModeButton(
                                    icon: Icons.looks_one_outlined,
                                    label: 'هذه الآية فقط',
                                    palette: p,
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      audioNotifier.playSingleAyah(widget.ayah);
                                      widget.onClose();
                                    },
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _MiniModeButton(
                                    icon: Icons.playlist_play_rounded,
                                    label: 'استكمال السورة من هنا',
                                    palette: p,
                                    isPrimary: true,
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      audioNotifier.playSurahFromAyah(widget.ayah);
                                      widget.onClose();
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: _MiniModeButton(
                                    icon: Icons.replay_rounded,
                                    label: 'السورة كاملة من البداية',
                                    palette: p,
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      audioNotifier.playFullSurah(widget.ayah.surahNumber);
                                      widget.onClose();
                                    },
                                  ),
                                ),
                                if (saved != null) ...[
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: _MiniModeButton(
                                      icon: Icons.restore_rounded,
                                      label: 'من آخر توقف (${saved.surahName}: ${saved.ayahInSurah})',
                                      palette: p,
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        audioNotifier.resumeLastListening();
                                        widget.onClose();
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),

              // 2. Inline Copy Options Drawer (With / Without Diacritics)
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                child: _showCopyModes
                    ? Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: p.background,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: p.ornamentColor.withValues(alpha: 0.30),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _MiniModeButton(
                                icon: Icons.text_format_rounded,
                                label: 'نسخ بالتشكيل',
                                palette: p,
                                isPrimary: true,
                                onTap: () async {
                                  await copyAyahWithFeedback(
                                    context,
                                    widget.ayah,
                                    withDiacritics: true,
                                  );
                                  if (mounted) {
                                    setState(() => _showCopyModes = false);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _MiniModeButton(
                                icon: Icons.notes_rounded,
                                label: 'نسخ بدون تشكيل',
                                palette: p,
                                onTap: () async {
                                  await copyAyahWithFeedback(
                                    context,
                                    widget.ayah,
                                    withDiacritics: false,
                                  );
                                  if (mounted) {
                                    setState(() => _showCopyModes = false);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),

              // 3. Inline Tafseer Muyassar Panel
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: _showTafseer
                    ? Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.all(10),
                        constraints: const BoxConstraints(maxHeight: 150),
                        decoration: BoxDecoration(
                          color: p.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: p.ornamentColor.withValues(alpha: 0.28),
                          ),
                        ),
                        child: _loadingTafseer
                            ? const SizedBox(
                                height: 24,
                                child: Center(
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.gold,
                                    ),
                                  ),
                                ),
                              )
                            : SingleChildScrollView(
                                child: Text(
                                  _tafseerText ?? '',
                                  textDirection: TextDirection.rtl,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12.5,
                                    height: 1.65,
                                    color: p.textColor,
                                  ),
                                ),
                              ),
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _QuickActionItem(
                    icon: Icons.mic_rounded,
                    label: 'تسميع',
                    color: iconColor,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      final router = GoRouter.maybeOf(context);
                      widget.onClose();
                      router?.go(
                        '/practice?surah=${widget.ayah.surahNumber}&ayah=${widget.ayah.numberInSurah}',
                      );
                    },
                  ),
                  _QuickActionItem(
                    icon: _showPlayModes
                        ? Icons.play_circle_filled_rounded
                        : Icons.play_arrow_rounded,
                    label: 'استماع',
                    color: _showPlayModes ? AppColors.gold : iconColor,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _showPlayModes = !_showPlayModes;
                        if (_showPlayModes) {
                          _showCopyModes = false;
                          _showTafseer = false;
                        }
                      });
                    },
                  ),
                  _QuickActionItem(
                    icon: _showTafseer ? Icons.menu_book_rounded : Icons.menu_book_outlined,
                    label: 'التفسير',
                    color: _showTafseer ? AppColors.gold : iconColor,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _toggleTafseer();
                    },
                  ),
                  _QuickActionItem(
                    icon: isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                    label: isBookmarked ? 'محفوظة' : 'علامة',
                    color: isBookmarked ? AppColors.gold : iconColor,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      ref.read(userProgressProvider.notifier).toggleBookmark(
                            surahNumber: widget.ayah.surahNumber,
                            surahName: widget.ayah.surahName,
                            ayahNumber: widget.ayah.numberInSurah,
                            pageNumber: widget.ayah.page,
                            ayahText: widget.ayah.text,
                          );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          duration: const Duration(seconds: 2),
                          content: Text(
                            isBookmarked
                                ? 'تمت إزالة العلامة المرجعية'
                                : 'تم حفظ الآية في العلامات المرجعية',
                            style: const TextStyle(fontFamily: 'Cairo'),
                          ),
                        ),
                      );
                    },
                  ),
                  _QuickActionItem(
                    icon: Icons.copy_rounded,
                    label: 'نسخ',
                    color: _showCopyModes ? AppColors.gold : iconColor,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _showCopyModes = !_showCopyModes;
                        if (_showCopyModes) {
                          _showPlayModes = false;
                          _showTafseer = false;
                        }
                      });
                    },
                  ),
                  _QuickActionItem(
                    icon: Icons.share_rounded,
                    label: 'مشاركة',
                    color: iconColor,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      final formatted =
                          '${formatAyahForCopy(widget.ayah, withDiacritics: true)}\n— تطبيق جوّد للقرآن الكريم';
                      SharePlus.instance.share(ShareParams(text: formatted));
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniModeButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final MushafPaperPalette palette;
  final bool isPrimary;
  final VoidCallback onTap;

  const _MiniModeButton({
    required this.icon,
    required this.label,
    required this.palette,
    this.isPrimary = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isPrimary
        ? (palette.isDark ? AppColors.deepEmerald : AppColors.deepEmerald)
        : palette.surfaceBg;
    final fg = isPrimary ? Colors.white : palette.textColor;
    final iconFg = isPrimary ? AppColors.goldLight : palette.ornamentColor;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: isPrimary
                  ? AppColors.gold.withValues(alpha: 0.65)
                  : palette.surfaceBorder,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: iconFg),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Forces bottom sheets pushed onto the root Navigator from Mushaf to match the
/// active MushafPaperPalette (Warm Paper, Pure White, Dark Slate, or AMOLED)
/// even when the OS/App global Brightness differs from the Mushaf paper theme!
class MushafSheetThemeScope extends StatelessWidget {
  final MushafPaperPalette palette;
  final Widget child;

  const MushafSheetThemeScope({
    super.key,
    required this.palette,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final base = palette.isDark ? ThemeData.dark() : ThemeData.light();
    final scheme = (palette.isDark
            ? const ColorScheme.dark()
            : const ColorScheme.light())
        .copyWith(
      primary: palette.accentColor,
      secondary: AppColors.gold,
      surface: palette.surfaceBg,
      onSurface: palette.textColor,
    );

    return Theme(
      data: base.copyWith(
        colorScheme: scheme,
        scaffoldBackgroundColor: palette.surfaceBg,
        canvasColor: palette.surfaceBg,
        dividerColor: palette.ornamentColor.withValues(alpha: 0.22),
        dialogTheme: DialogThemeData(
          backgroundColor: palette.surfaceBg,
          surfaceTintColor: Colors.transparent,
          elevation: 20,
          barrierColor: Colors.black.withValues(alpha: 0.65),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: palette.surfaceBg,
          modalBackgroundColor: palette.surfaceBg,
          surfaceTintColor: Colors.transparent,
          elevation: 20,
          modalElevation: 20,
          modalBarrierColor: Colors.black.withValues(alpha: 0.65),
        ),
        iconTheme: IconThemeData(color: palette.textColor),
        listTileTheme: ListTileThemeData(
          textColor: palette.textColor,
          iconColor: palette.ornamentColor,
        ),
        textTheme: base.textTheme.apply(
          fontFamily: 'Cairo',
          bodyColor: palette.textColor,
          displayColor: palette.textColor,
        ),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: palette.textColor, fontFamily: 'Cairo'),
        child: child,
      ),
    );
  }
}

/// Opens a 100% opaque bottom sheet from the Media Player (or anywhere in Mushaf)
/// letting the user choose among all 4 Quran playback modes + repeat count.
Future<void> showQuranPlaybackModesSheet(
  BuildContext context, {
  required Ayah targetAyah,
  MushafPaperPalette? palette,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    barrierColor: Colors.black.withValues(alpha: 0.65),
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return Consumer(
        builder: (context, ref, _) {
          final p = palette ??
              MushafPaperPalette.of(ref.watch(mushafPaperThemeProvider));
          final audioState = ref.watch(quranAudioProvider);
          final audioNotifier = ref.read(quranAudioProvider.notifier);
          final saved = audioState.savedProgress;

          Widget buildOptionTile({
            required IconData icon,
            required String title,
            required String subtitle,
            required bool isActive,
            required VoidCallback onTap,
          }) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: isActive
                    ? (p.isDark ? const Color(0xFF1A3429) : const Color(0xFFEAF3EE))
                    : p.background,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: onTap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isActive ? AppColors.gold : p.surfaceBorder,
                        width: isActive ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: p.surfaceBg,
                            shape: BoxShape.circle,
                            border: Border.all(color: p.surfaceBorder),
                          ),
                          child: Icon(icon, size: 19, color: p.ornamentColor),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color: p.textColor,
                                ),
                              ),
                              Text(
                                subtitle,
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11,
                                  color: p.subtleText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          isActive
                              ? Icons.check_circle_rounded
                              : Icons.play_circle_outline_rounded,
                          color: isActive ? AppColors.gold : p.accentColor,
                          size: 22,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          return MushafSheetThemeScope(
            palette: p,
            child: SafeArea(
              top: false,
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Container(
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                  decoration: BoxDecoration(
                    color: p.surfaceBg,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: p.surfaceBorder, width: 1.3),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black54,
                        blurRadius: 24,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: p.subtleText.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(Icons.headphones_rounded, color: p.ornamentColor, size: 21),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'خيارات الاستماع والتلاوة',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 15.5,
                                fontWeight: FontWeight.bold,
                                color: p.textColor,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.close_rounded, size: 20, color: p.subtleText),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      buildOptionTile(
                        icon: Icons.looks_one_outlined,
                        title: 'استماع لهذه الآية فقط',
                        subtitle:
                            'سورة ${targetAyah.surahName} • آية ${targetAyah.numberInSurah} (والتوقف بعدها)',
                        isActive: audioState.currentAyah?.number == targetAyah.number &&
                            audioState.playbackScope == AudioPlaybackScope.singleAyah,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.pop(ctx);
                          audioNotifier.playSingleAyah(targetAyah);
                        },
                      ),
                      buildOptionTile(
                        icon: Icons.playlist_play_rounded,
                        title: 'استكمال السورة من هذه الآية',
                        subtitle:
                            'من آية ${targetAyah.numberInSurah} حتى نهاية سورة ${targetAyah.surahName} مع تقليب الصفحات',
                        isActive: audioState.currentAyah != null &&
                            audioState.playbackScope == AudioPlaybackScope.surahFromAyah,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.pop(ctx);
                          audioNotifier.playSurahFromAyah(targetAyah);
                        },
                      ),
                      buildOptionTile(
                        icon: Icons.menu_book_rounded,
                        title: 'تشغيل السورة كاملة',
                        subtitle: 'بدء سورة ${targetAyah.surahName} من الآية رقم 1',
                        isActive: audioState.currentAyah != null &&
                            audioState.playbackScope == AudioPlaybackScope.fullSurah,
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.pop(ctx);
                          audioNotifier.playFullSurah(targetAyah.surahNumber);
                        },
                      ),
                      if (saved != null)
                        buildOptionTile(
                          icon: Icons.restore_rounded,
                          title: 'استكمال من آخر آية توقفت عندها',
                          subtitle:
                              'سورة ${saved.surahName} • آية ${saved.ayahInSurah} (صـ ${saved.pageNumber})',
                          isActive: false,
                          onTap: () {
                            HapticFeedback.lightImpact();
                            Navigator.pop(ctx);
                            audioNotifier.resumeLastListening();
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
