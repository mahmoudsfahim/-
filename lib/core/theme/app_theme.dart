import 'package:flutter/material.dart';
import 'app_colors.dart';

/// ثيم تطبيق «جود» المتكامل بدعم Material 3 والوضعين النهاري والليلي
class AppTheme {
  AppTheme._();

  static const String fontUi = 'Cairo';
  static const String fontQuran = 'AmiriQuran';
  static const String fontAmiri = 'Amiri';

  // 1. الثيم النهاري الدافئ (Warm Cream & Royal Emerald)
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: fontUi,
      colorScheme: const ColorScheme.light(
        primary: AppColors.primaryDarkGreen,
        onPrimary: Colors.white,
        secondary: AppColors.accentGold,
        onSecondary: Colors.white,
        surface: AppColors.bgCreamLight,
        onSurface: AppColors.textDark,
        surfaceContainerHighest: AppColors.surfaceWarmLight,
        outline: AppColors.borderWarmLight,
      ),
      scaffoldBackgroundColor: AppColors.bgCreamLight,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.primaryDarkGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: fontUi,
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0.5,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.borderWarmLight, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.vibrantEmeraldStart,
          foregroundColor: Colors.white,
          elevation: 3,
          shadowColor: AppColors.vibrantEmeraldStart.withValues(alpha: 0.35),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: fontUi, fontWeight: FontWeight.bold),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.vibrantEmeraldStart,
          side: const BorderSide(color: AppColors.vibrantGoldStart, width: 1.4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: fontUi, fontWeight: FontWeight.bold),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 20,
        shadowColor: Colors.black54,
        barrierColor: Colors.black.withValues(alpha: 0.65),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: Colors.white,
        modalBackgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 20,
        modalElevation: 20,
        shadowColor: Colors.black54,
        modalBarrierColor: Colors.black.withValues(alpha: 0.65),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.white,
        selectedItemColor: AppColors.primaryDarkGreen,
        unselectedItemColor: AppColors.textMutedLight,
        selectedLabelStyle: TextStyle(fontFamily: fontUi, fontWeight: FontWeight.bold, fontSize: 11),
        unselectedLabelStyle: TextStyle(fontFamily: fontUi, fontSize: 10),
      ),
    );
  }

  // 2. الثيم الليلي الهادئ (Dark Slate & Andalusian Gold)
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontUi,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.accentGold,
        onPrimary: Colors.black,
        secondary: AppColors.accentGoldLight,
        onSecondary: Colors.black,
        surface: AppColors.bgDarkSlate,
        onSurface: AppColors.textLight,
        surfaceContainerHighest: AppColors.surfaceDark,
        outline: AppColors.borderDark,
      ),
      scaffoldBackgroundColor: AppColors.bgDarkSlate,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surfaceDark,
        foregroundColor: AppColors.accentGoldLight,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: fontUi,
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: AppColors.accentGoldLight,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surfaceDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.borderDark, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.vibrantEmeraldStart,
          foregroundColor: Colors.white,
          elevation: 3,
          shadowColor: AppColors.vibrantGoldStart.withValues(alpha: 0.25),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: fontUi, fontWeight: FontWeight.bold),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.accentGoldLight,
          side: const BorderSide(color: AppColors.vibrantGoldStart, width: 1.4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontFamily: fontUi, fontWeight: FontWeight.bold),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceDark,
        surfaceTintColor: Colors.transparent,
        elevation: 20,
        shadowColor: Colors.black87,
        barrierColor: Colors.black.withValues(alpha: 0.65),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.surfaceDark,
        modalBackgroundColor: AppColors.surfaceDark,
        surfaceTintColor: Colors.transparent,
        elevation: 20,
        modalElevation: 20,
        shadowColor: Colors.black87,
        modalBarrierColor: Colors.black.withValues(alpha: 0.65),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.surfaceDark,
        selectedItemColor: AppColors.accentGold,
        unselectedItemColor: AppColors.textMutedDark,
        selectedLabelStyle: TextStyle(fontFamily: fontUi, fontWeight: FontWeight.bold, fontSize: 11),
        unselectedLabelStyle: TextStyle(fontFamily: fontUi, fontSize: 10),
      ),
    );
  }
}
