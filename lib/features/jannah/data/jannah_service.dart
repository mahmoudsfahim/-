import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/models/jannah_models.dart';
import 'jannah_overlay_service.dart';

/// Persisted state notifier for 'ابني جنتك' with SharedPreferences storage
/// and automatic daily reset of the 'اليوم' counters across calendar days.
class JannahNotifier extends StateNotifier<JannahState> {
  static const String _keyDay = 'jannah_active_day';
  static const String _keyTodayCat = 'jannah_today_categories';
  static const String _keyTotalCat = 'jannah_total_categories';
  static const String _keyTodayDeeds = 'jannah_today_deeds';
  static const String _keyTotalDeeds = 'jannah_total_deeds';

  SharedPreferences? _prefs;
  final DateTime Function() _nowProvider;
  late final Future<void> ready;

  JannahNotifier({
    SharedPreferences? prefs,
    DateTime Function()? nowProvider,
  })  : _prefs = prefs,
        _nowProvider = nowProvider ?? DateTime.now,
        super(const JannahState()) {
    ready = _load();
    JannahOverlayService.registerCountChangedCallback(() {
      reloadFromStorage();
    });
  }

  static String formatDayKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Map<JannahCategory, int> _decodeCategoryMap(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) return {};
    try {
      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      final Map<JannahCategory, int> result = {};
      for (final entry in decoded.entries) {
        final match = JannahCategory.values.where((c) => c.name == entry.key).firstOrNull;
        if (match != null && entry.value is num) {
          result[match] = (entry.value as num).toInt();
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Map<String, int> _decodeDeedMap(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty) return {};
    try {
      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      return {
        for (final e in decoded.entries)
          if (e.value is num) e.key: (e.value as num).toInt(),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _load() async {
    _prefs ??= await SharedPreferences.getInstance();
    final todayKey = formatDayKey(_nowProvider());
    final savedDay = _prefs?.getString(_keyDay) ?? '';

    final totalCats = _decodeCategoryMap(_prefs?.getString(_keyTotalCat));
    final totalDeeds = _decodeDeedMap(_prefs?.getString(_keyTotalDeeds));

    final isSameDay = savedDay == todayKey;
    final todayCats = isSameDay
        ? _decodeCategoryMap(_prefs?.getString(_keyTodayCat))
        : <JannahCategory, int>{};
    final todayDeeds = isSameDay
        ? _decodeDeedMap(_prefs?.getString(_keyTodayDeeds))
        : <String, int>{};

    state = state.copyWith(
      todayCounts: todayCats,
      totalCounts: totalCats,
      todayDeedCounts: todayDeeds,
      totalDeedCounts: totalDeeds,
      activeDayKey: todayKey,
    );

    if (!isSameDay) {
      await _persist();
    }
  }

  /// Reloads persisted counts from SharedPreferences (e.g., after tasbeeh from
  /// the native Android Floating Bubble while the app was in background).
  Future<void> reloadFromStorage() async {
    _prefs ??= await SharedPreferences.getInstance();
    try {
      await _prefs!.reload();
    } catch (_) {}
    await _load();
  }

  Future<void> ensureDailyRollover() async {
    await ready;
    final todayKey = formatDayKey(_nowProvider());
    if (state.activeDayKey != todayKey) {
      state = state.copyWith(
        todayCounts: const {},
        todayDeedCounts: const {},
        activeDayKey: todayKey,
      );
      await _persist();
    }
  }

  void setFilter(JannahPeriodFilter filter) {
    state = state.copyWith(filter: filter);
  }

  Future<void> recordDeed(JannahDeedItem deed) async {
    await ensureDailyRollover();
    final nextTodayCats = Map<JannahCategory, int>.from(state.todayCounts);
    final nextTotalCats = Map<JannahCategory, int>.from(state.totalCounts);
    final nextTodayDeeds = Map<String, int>.from(state.todayDeedCounts);
    final nextTotalDeeds = Map<String, int>.from(state.totalDeedCounts);

    nextTodayCats[deed.category] = (nextTodayCats[deed.category] ?? 0) + 1;
    nextTotalCats[deed.category] = (nextTotalCats[deed.category] ?? 0) + 1;
    nextTodayDeeds[deed.id] = (nextTodayDeeds[deed.id] ?? 0) + 1;
    nextTotalDeeds[deed.id] = (nextTotalDeeds[deed.id] ?? 0) + 1;

    state = state.copyWith(
      todayCounts: nextTodayCats,
      totalCounts: nextTotalCats,
      todayDeedCounts: nextTodayDeeds,
      totalDeedCounts: nextTotalDeeds,
    );

    await _persist();
    await JannahOverlayService.refreshIfRunning();
  }

  Future<void> _persist() async {
    _prefs ??= await SharedPreferences.getInstance();
    await Future.wait([
      _prefs!.setString(_keyDay, state.activeDayKey),
      _prefs!.setString(
        _keyTodayCat,
        jsonEncode({for (final e in state.todayCounts.entries) e.key.name: e.value}),
      ),
      _prefs!.setString(
        _keyTotalCat,
        jsonEncode({for (final e in state.totalCounts.entries) e.key.name: e.value}),
      ),
      _prefs!.setString(_keyTodayDeeds, jsonEncode(state.todayDeedCounts)),
      _prefs!.setString(_keyTotalDeeds, jsonEncode(state.totalDeedCounts)),
    ]);
  }
}

final jannahProvider = StateNotifierProvider<JannahNotifier, JannahState>((ref) {
  return JannahNotifier();
});
