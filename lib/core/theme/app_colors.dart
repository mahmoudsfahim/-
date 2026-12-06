import 'package:flutter/material.dart';

/// الألوان الملكية المعتمدة لهوية تطبيق «جود»
class AppColors {
  AppColors._();

  // الألوان الأساسية (الزمردي الملكي والذهب الأندلسي)
  static const Color primaryDarkGreen = Color(0xFF0D3B2E);
  static const Color primaryDeepEmerald = Color(0xFF08281F);
  static const Color primaryLightGreen = Color(0xFF1B5E4B);

  // اختصارات شائعة للون الأخضر
  static const Color deepEmerald = primaryDarkGreen;
  static const Color emerald = primaryDarkGreen;
  static const Color vibrantEmeraldStart = Color(0xFF145A43);
  static const Color vibrantEmeraldEnd = Color(0xFF0E3D2D);

  // ألوان الذهب الأندلسي
  static const Color accentGold = Color(0xFFC59B4B);
  static const Color accentGoldLight = Color(0xFFDFCA8E);
  static const Color accentGoldDark = Color(0xFF85622C);
  static const Color vibrantGoldStart = Color(0xFFD4AF37);
  static const Color vibrantGoldEnd = Color(0xFFB88E28);

  // تدرجات لونية حيوية للزراير والبطاقات
  static const LinearGradient vibrantEmeraldGradient = LinearGradient(
    colors: [vibrantEmeraldStart, vibrantEmeraldEnd],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );

  static const LinearGradient vibrantGoldGradient = LinearGradient(
    colors: [vibrantGoldStart, vibrantGoldEnd],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );

  static List<BoxShadow> emeraldGlowShadow({double intensity = 1.0}) => [
        BoxShadow(
          color: vibrantEmeraldStart.withValues(alpha: (0.34 * intensity).clamp(0.0, 1.0)),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
        BoxShadow(
          color: vibrantGoldStart.withValues(alpha: (0.14 * intensity).clamp(0.0, 1.0)),
          blurRadius: 6,
          offset: const Offset(0, 1),
        ),
      ];

  static List<BoxShadow> goldGlowShadow({double intensity = 1.0}) => [
        BoxShadow(
          color: vibrantGoldStart.withValues(alpha: (0.36 * intensity).clamp(0.0, 1.0)),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ];

  // اختصارات شائعة للون الذهبي
  static const Color gold = accentGold;
  static const Color darkGold = accentGoldDark;
  static const Color goldLight = accentGoldLight;

  // الخلفيات المريحة للقراءة
  static const Color bgCreamLight = Color(0xFFFAF8F2);
  static const Color creamPaper = bgCreamLight;
  static const Color surfaceWarmLight = Color(0xFFF4EEDF);
  static const Color borderWarmLight = Color(0xFFDDD1B4);

  static const Color bgDarkSlate = Color(0xFF15201C);
  static const Color surfaceDark = Color(0xFF1E1B16);
  static const Color borderDark = Color(0xFF3B342B);

  // ألوان النصوص
  static const Color textDark = Color(0xFF2A241A);
  static const Color textMutedLight = Color(0xFF706553);
  static const Color textSecondary = textMutedLight;
  static const Color textLight = Color(0xFFFAF6EE);
  static const Color textMutedDark = Color(0xFFAFA28D);

  // ألوان التجويد والتصحيح
  static const Color correctGreen = Color(0xFF2E7D32);
  static const Color errorRed = Color(0xFFC62828);
  static const Color warningOrange = Color(0xFFEF6C00);
  static const Color tajweedBlue = Color(0xFF1565C0);

  // ألوان متكيفة مع الوضع الليلي والنهاري لضمان وضوح التباين دائماً
  static Color adaptivePrimaryText(bool isDark) =>
      isDark ? textLight : primaryDarkGreen;

  static Color adaptiveHeading(bool isDark) =>
      isDark ? accentGoldLight : primaryDarkGreen;

  static Color adaptiveSecondaryText(bool isDark) =>
      isDark ? textMutedDark : textMutedLight;

  static Color adaptiveCardBackground(bool isDark) =>
      isDark ? const Color(0xFF1B2823) : Colors.white;

  static Color adaptiveMushafPaper(bool isDark) =>
      isDark ? const Color(0xFF192620) : creamPaper;

  static Color adaptiveBorder(bool isDark) =>
      isDark ? Colors.white12 : Colors.black12;
}
