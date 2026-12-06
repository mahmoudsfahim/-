import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// خدمة التحقق من صلاحية المشرف (الأدمن) لإظهار إعدادات الذكاء الاصطناعي وإدارة دروس التجويد
class AdminAuthService {
  AdminAuthService._();

  static const String _prefsKey = 'jood_is_admin_unlocked';

  // رموز التحقق المحلية لوضع المشرف
  static const List<String> _validAdminCodes = [
    '2026',
    'jood2026',
    'jood@2026',
    'admin@jood.quran',
  ];

  static bool verifyCredentials(String input) {
    final normalized = input.trim().toLowerCase();
    return _validAdminCodes.any((code) => code.toLowerCase() == normalized);
  }
}

class AdminAuthNotifier extends StateNotifier<bool> {
  AdminAuthNotifier() : super(false) {
    _loadSavedAdminState();
  }

  Future<void> _loadSavedAdminState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(AdminAuthService._prefsKey) ?? false;
      if (mounted && saved != state) {
        state = saved;
      }
    } catch (_) {}
  }

  Future<bool> loginAsAdmin(String pinOrEmail) async {
    if (!AdminAuthService.verifyCredentials(pinOrEmail)) {
      return false;
    }
    state = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(AdminAuthService._prefsKey, true);
    } catch (_) {}
    return true;
  }

  Future<void> logoutAdmin() async {
    state = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(AdminAuthService._prefsKey, false);
    } catch (_) {}
  }
}

final adminAuthProvider = StateNotifierProvider<AdminAuthNotifier, bool>((ref) {
  return AdminAuthNotifier();
});
