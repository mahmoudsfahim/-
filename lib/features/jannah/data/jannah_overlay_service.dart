import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/theme/app_colors.dart';

/// Bridge between Flutter UI and Android's native `JannahOverlayService`
/// (`WindowManager` Foreground Service). Automatically disabled on iOS & Web.
class JannahOverlayService {
  JannahOverlayService._();

  static const MethodChannel _channel = MethodChannel('com.jood.quran/jannah_overlay');
  static VoidCallback? _onCountChanged;
  static bool _handlerRegistered = false;

  static void registerCountChangedCallback(VoidCallback? callback) {
    _onCountChanged = callback;
    if (!isSupported || _handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onOverlayCountChanged') {
        _onCountChanged?.call();
      }
      return null;
    });
  }
  static const String _prefEnabledKey = 'jannah_overlay_enabled';

  /// System overlay bubbles are only supported on Android.
  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> hasPermission() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('hasPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openPermissionSettings() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('openPermissionSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> startOverlay() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('startOverlay') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> stopOverlay() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('stopOverlay') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isOverlayRunning() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('isOverlayRunning') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> refreshIfRunning() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>('refreshOverlay');
    } catch (_) {}
  }

  static Future<bool> showPermissionExplanationDialog(BuildContext context) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              const Icon(Icons.layers_outlined, color: AppColors.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'صلاحية الظهور فوق التطبيقات',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.adaptiveHeading(isDark),
                  ),
                ),
              ),
            ],
          ),
          content: const Text(
            'لعرض الأيقونة العائمة للتسبيح السريع في ميزة «ابني جنتك» فوق التطبيقات الأخرى دون الحاجة لفتح التطبيق، يرجى منح تطبيق «جَوِّدْ» صلاحية الظهور فوق التطبيقات الأخرى من إعدادات أندرويد، ثم العودة وتفعيل الخيار.',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 13, height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.emerald,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              icon: const Icon(Icons.settings_outlined, size: 18),
              label: const Text(
                'فتح الإعدادات',
                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
    return result == true;
  }
}

class JannahOverlayNotifier extends StateNotifier<bool> {
  JannahOverlayNotifier() : super(false) {
    syncFromNative();
  }

  Future<void> syncFromNative() async {
    if (!JannahOverlayService.isSupported) {
      state = false;
      return;
    }
    try {
      final running = await JannahOverlayService.isOverlayRunning();
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      await prefs.setBool(JannahOverlayService._prefEnabledKey, running);
      if (mounted) state = running;
    } catch (_) {}
  }

  Future<bool> setEnabled(BuildContext context, bool enable) async {
    if (!JannahOverlayService.isSupported) return false;
    final prefs = await SharedPreferences.getInstance();

    if (!enable) {
      await JannahOverlayService.stopOverlay();
      await prefs.setBool(JannahOverlayService._prefEnabledKey, false);
      if (mounted) state = false;
      return true;
    }

    final permitted = await JannahOverlayService.hasPermission();
    if (!permitted) {
      if (!context.mounted) return false;
      final goSettings = await JannahOverlayService.showPermissionExplanationDialog(context);
      if (goSettings) {
        await JannahOverlayService.openPermissionSettings();
      }
      if (mounted) state = false;
      return false;
    }

    final started = await JannahOverlayService.startOverlay();
    await prefs.setBool(JannahOverlayService._prefEnabledKey, started);
    if (mounted) state = started;
    return started;
  }
}

final jannahOverlayEnabledProvider =
    StateNotifierProvider<JannahOverlayNotifier, bool>((ref) {
  return JannahOverlayNotifier();
});