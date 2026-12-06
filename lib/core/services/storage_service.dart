import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static const String _keyLastPage = 'jood_last_page';
  static const String _keyLastSurah = 'jood_last_surah';
  static const String _keyLastAyah = 'jood_last_ayah';
  static const String _keyMemorized = 'jood_memorized_ayahs';
  static const String _keyReviewed = 'jood_reviewed_ayahs';
  static const String _keyStreak = 'jood_streak_days';
  static const String _keyLastActiveDate = 'jood_last_active_date';
  static const String _keyDailyGoal = 'jood_daily_goal_pages';
  static const String _keyNotifications = 'jood_notif_enabled';

  final SharedPreferences _prefs;

  StorageService(this._prefs);

  static Future<StorageService> init() async {
    final prefs = await SharedPreferences.getInstance();
    return StorageService(prefs);
  }

  // Last Read Position
  int getLastPage() => _prefs.getInt(_keyLastPage) ?? 1;
  Future<void> saveLastPage(int page) => _prefs.setInt(_keyLastPage, page);

  int getLastSurah() => _prefs.getInt(_keyLastSurah) ?? 1;
  Future<void> saveLastSurah(int surah) => _prefs.setInt(_keyLastSurah, surah);

  int getLastAyah() => _prefs.getInt(_keyLastAyah) ?? 1;
  Future<void> saveLastAyah(int ayah) => _prefs.setInt(_keyLastAyah, ayah);

  // Memorized Ayahs
  List<String> getMemorizedAyahs() => _prefs.getStringList(_keyMemorized) ?? [];
  Future<void> toggleMemorizedAyah(int surah, int ayah) async {
    final list = getMemorizedAyahs();
    final key = '$surah:$ayah';
    if (list.contains(key)) {
      list.remove(key);
    } else {
      list.add(key);
    }
    await _prefs.setStringList(_keyMemorized, list);
  }

  bool isAyahMemorized(int surah, int ayah) {
    return getMemorizedAyahs().contains('$surah:$ayah');
  }

  // Reviewed Ayahs
  List<String> getReviewedAyahs() => _prefs.getStringList(_keyReviewed) ?? [];
  Future<void> markAyahReviewed(int surah, int ayah) async {
    final list = getReviewedAyahs();
    final key = '$surah:$ayah';
    if (!list.contains(key)) {
      list.add(key);
      await _prefs.setStringList(_keyReviewed, list);
    }
  }

  // Streak Logic
  int getStreak() {
    _updateStreakIfNeeded();
    return _prefs.getInt(_keyStreak) ?? 1;
  }

  void _updateStreakIfNeeded() {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final lastDate = _prefs.getString(_keyLastActiveDate);

    if (lastDate == null) {
      _prefs.setString(_keyLastActiveDate, today);
      _prefs.setInt(_keyStreak, 1);
    } else if (lastDate != today) {
      final last = DateTime.tryParse(lastDate);
      if (last != null) {
        final diff = DateTime.now().difference(last).inDays;
        if (diff == 1) {
          final current = _prefs.getInt(_keyStreak) ?? 1;
          _prefs.setInt(_keyStreak, current + 1);
        } else if (diff > 1) {
          _prefs.setInt(_keyStreak, 1);
        }
      }
      _prefs.setString(_keyLastActiveDate, today);
    }
  }

  // Daily Goal
  int getDailyGoalPages() => _prefs.getInt(_keyDailyGoal) ?? 4;
  Future<void> setDailyGoalPages(int pages) => _prefs.setInt(_keyDailyGoal, pages);

  // Notifications
  bool isNotificationEnabled() => _prefs.getBool(_keyNotifications) ?? true;
  Future<void> setNotificationEnabled(bool enabled) => _prefs.setBool(_keyNotifications, enabled);
}
