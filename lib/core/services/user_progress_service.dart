import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/database_helper.dart';
import '../data/local_database.dart';

class KhatmaPlan {
  final int? id;
  final String name;
  final int totalPages;
  final int dailyGoal;
  final DateTime? startDate;
  final DateTime? targetDate;
  final int completedPages;
  final int currentPage;
  final bool isActive;

  const KhatmaPlan({
    this.id,
    this.name = 'ختمة تلاوة وتدبّر',
    this.totalPages = 604,
    this.dailyGoal = 4,
    this.startDate,
    this.targetDate,
    this.completedPages = 0,
    this.currentPage = 1,
    this.isActive = true,
  });

  factory KhatmaPlan.fromDb(Map<String, dynamic> map) {
    return KhatmaPlan(
      id: map['id'] as int?,
      name: map['name'] as String? ?? 'ختمة تلاوة وتدبّر',
      totalPages: map['total_pages'] as int? ?? 604,
      dailyGoal: map['daily_goal'] as int? ?? 4,
      startDate: map['start_date'] != null
          ? DateTime.tryParse(map['start_date'] as String) ?? DateTime.now()
          : DateTime.now(),
      targetDate: map['target_date'] != null
          ? DateTime.tryParse(map['target_date'] as String)
          : null,
      completedPages: map['completed_pages'] as int? ?? 0,
      currentPage: map['current_page'] as int? ?? 1,
      isActive: (map['is_active'] as int? ?? 1) == 1,
    );
  }

  KhatmaPlan copyWith({
    int? id,
    String? name,
    int? totalPages,
    int? dailyGoal,
    DateTime? startDate,
    DateTime? targetDate,
    int? completedPages,
    int? currentPage,
    bool? isActive,
  }) {
    return KhatmaPlan(
      id: id ?? this.id,
      name: name ?? this.name,
      totalPages: totalPages ?? this.totalPages,
      dailyGoal: dailyGoal ?? this.dailyGoal,
      startDate: startDate ?? this.startDate,
      targetDate: targetDate ?? this.targetDate,
      completedPages: completedPages ?? this.completedPages,
      currentPage: currentPage ?? this.currentPage,
      isActive: isActive ?? this.isActive,
    );
  }
}

class MemorizationRecordItem {
  final int? id;
  final int surahNumber;
  final int ayahNumber;
  final String surahName;
  final String status;
  final int lastScore;
  final String? notes;
  final DateTime lastReviewedAt;

  const MemorizationRecordItem({
    this.id,
    required this.surahNumber,
    required this.ayahNumber,
    required this.surahName,
    required this.status,
    required this.lastScore,
    this.notes,
    required this.lastReviewedAt,
  });

  factory MemorizationRecordItem.fromDb(Map<String, dynamic> map) {
    return MemorizationRecordItem(
      id: map['id'] as int?,
      surahNumber: map['surah_number'] as int? ?? 1,
      ayahNumber: map['ayah_number'] as int? ?? 1,
      surahName: map['surah_name'] as String? ?? '',
      status: map['status'] as String? ?? 'needs_review',
      lastScore: map['last_score'] as int? ?? 0,
      notes: map['notes'] as String?,
      lastReviewedAt: map['last_reviewed_at'] != null
          ? DateTime.tryParse(map['last_reviewed_at'] as String) ??
                DateTime.now()
          : DateTime.now(),
    );
  }
}

class BookmarkItem {
  final String id;
  final int surahNumber;
  final String surahName;
  final int ayahNumber;
  final int pageNumber;
  final String ayahText;
  final String label;
  final String colorHex;
  final DateTime createdAt;

  const BookmarkItem({
    required this.id,
    required this.surahNumber,
    required this.surahName,
    required this.ayahNumber,
    required this.pageNumber,
    required this.ayahText,
    this.label = 'إشارة مرجعية',
    this.colorHex = '#C5A059',
    required this.createdAt,
  });

  factory BookmarkItem.fromJson(Map<String, dynamic> json) {
    return BookmarkItem(
      id:
          json['id'] as String? ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      surahNumber: json['surahNumber'] as int? ?? 1,
      surahName: json['surahName'] as String? ?? '',
      ayahNumber: json['ayahNumber'] as int? ?? 1,
      pageNumber: json['pageNumber'] as int? ?? 1,
      ayahText: json['ayahText'] as String? ?? '',
      label: json['label'] as String? ?? 'إشارة مرجعية',
      colorHex: json['colorHex'] as String? ?? '#C5A059',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  factory BookmarkItem.fromDb(Map<String, dynamic> row) {
    return BookmarkItem(
      id: row['id'] as String,
      surahNumber: row['surah_number'] as int? ?? 1,
      surahName: row['surah_name'] as String? ?? '',
      ayahNumber: row['ayah_number'] as int? ?? 1,
      pageNumber: row['page_number'] as int? ?? 1,
      ayahText: row['ayah_text'] as String? ?? '',
      label: row['label'] as String? ?? 'إشارة مرجعية',
      colorHex: row['color_hex'] as String? ?? '#C5A059',
      createdAt: row['created_at'] != null
          ? DateTime.tryParse(row['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'surahNumber': surahNumber,
    'surahName': surahName,
    'ayahNumber': ayahNumber,
    'pageNumber': pageNumber,
    'ayahText': ayahText,
    'label': label,
    'colorHex': colorHex,
    'createdAt': createdAt.toIso8601String(),
  };

  Map<String, dynamic> toDb() => {
    'id': id,
    'surah_number': surahNumber,
    'surah_name': surahName,
    'ayah_number': ayahNumber,
    'page_number': pageNumber,
    'ayah_text': ayahText,
    'label': label,
    'color_hex': colorHex,
    'created_at': createdAt.toIso8601String(),
  };
}

class UserProgressState {
  final int lastReadPage;
  final Set<int> readPages;
  final int streakDays;
  final String? lastActiveDateString;
  final int totalPracticedAyahs;
  final int correctPracticedAyahs;
  final int reviewNeededAyahs;
  final List<BookmarkItem> bookmarks;
  final KhatmaPlan khatmaPlan;
  final int todayPagesCount;
  final List<MemorizationRecordItem> memorizationRecords;

  const UserProgressState({
    this.lastReadPage = 1,
    this.readPages = const {},
    this.streakDays = 1,
    this.lastActiveDateString,
    this.totalPracticedAyahs = 0,
    this.correctPracticedAyahs = 0,
    this.reviewNeededAyahs = 0,
    this.bookmarks = const [],
    this.khatmaPlan = const KhatmaPlan(),
    this.todayPagesCount = 0,
    this.memorizationRecords = const [],
  });

  double get khatmaPercentage => (readPages.length / 604.0).clamp(0.0, 1.0);

  int get pagesReadCount => readPages.length;

  int get remainingPages => (604 - pagesReadCount).clamp(0, 604);

  int get masteryScore {
    if (totalPracticedAyahs == 0) return 0;
    return ((correctPracticedAyahs / totalPracticedAyahs) * 100).round();
  }

  UserProgressState copyWith({
    int? lastReadPage,
    Set<int>? readPages,
    int? streakDays,
    String? lastActiveDateString,
    int? totalPracticedAyahs,
    int? correctPracticedAyahs,
    int? reviewNeededAyahs,
    List<BookmarkItem>? bookmarks,
    KhatmaPlan? khatmaPlan,
    int? todayPagesCount,
    List<MemorizationRecordItem>? memorizationRecords,
  }) {
    return UserProgressState(
      lastReadPage: lastReadPage ?? this.lastReadPage,
      readPages: readPages ?? this.readPages,
      streakDays: streakDays ?? this.streakDays,
      lastActiveDateString: lastActiveDateString ?? this.lastActiveDateString,
      totalPracticedAyahs: totalPracticedAyahs ?? this.totalPracticedAyahs,
      correctPracticedAyahs:
          correctPracticedAyahs ?? this.correctPracticedAyahs,
      reviewNeededAyahs: reviewNeededAyahs ?? this.reviewNeededAyahs,
      bookmarks: bookmarks ?? this.bookmarks,
      khatmaPlan: khatmaPlan ?? this.khatmaPlan,
      todayPagesCount: todayPagesCount ?? this.todayPagesCount,
      memorizationRecords: memorizationRecords ?? this.memorizationRecords,
    );
  }
}

class UserProgressNotifier extends StateNotifier<UserProgressState> {
  SharedPreferences? _prefs;
  final LocalDatabase _localDb = LocalDatabase.instance;

  UserProgressNotifier()
    : super(
        UserProgressState(khatmaPlan: KhatmaPlan(startDate: DateTime.now())),
      ) {
    ready = _init();
    _tail = ready.catchError(_report);
  }

  late final Future<void> ready;
  late Future<void> _tail;

  void _report(Object error, StackTrace stack) {
    debugPrint('Unable to persist progress: $error\n$stack');
  }

  // Snapshot state only after hydration and previous writes have finished.
  Future<void> _write(Future<void> Function() action) {
    final task = _tail.then<void>((_) async {
      await ready;
      if (mounted) await action();
    });
    _tail = task.catchError(_report);
    return task;
  }

  Future<void> _init() async {
    _prefs = await SharedPreferences.getInstance();
    unawaited(DatabaseHelper.instance.ensureSeeded().catchError(_report));
    await _loadFromLocalDb();
  }

  Future<void> _loadFromLocalDb() async {
    // 1. Reading Progress from SQLite
    final progressRow = await _localDb.getReadingProgress();
    int lastPage = 1;
    Set<int> readPages = {};
    int streak = 1;
    String? lastActive;
    int dailyGoal = 4;

    if (progressRow != null) {
      lastPage = progressRow['last_read_page'] as int? ?? 1;
      final list =
          jsonDecode(progressRow['read_pages_json'] as String? ?? '[]')
              as List<dynamic>;
      readPages = list.map((e) => (e as num).toInt()).toSet();
      streak = progressRow['streak_days'] as int? ?? 1;
      lastActive = progressRow['last_active_date'] as String?;
      dailyGoal = progressRow['daily_goal_pages'] as int? ?? 4;
    } else {
      // Fallback to SharedPreferences if DB empty
      lastPage = _prefs?.getInt('jood_last_read_page') ?? 1;
      final readPagesList = _prefs?.getStringList('jood_read_pages') ?? [];
      readPages = readPagesList.map((e) => int.tryParse(e) ?? 1).toSet();
      streak = _prefs?.getInt('jood_streak_days') ?? 1;
      lastActive = _prefs?.getString('jood_last_active_date');
      dailyGoal = _prefs?.getInt('jood_daily_goal') ?? 4;
    }

    // 2. Khatma Plan from SQLite
    final khatmaRow = await _localDb.getActiveKhatma();
    KhatmaPlan khatma = khatmaRow != null
        ? KhatmaPlan.fromDb(khatmaRow)
        : KhatmaPlan(startDate: DateTime.now(), dailyGoal: dailyGoal);

    final bookmarks = await _loadBookmarks();

    // 4. Memorization records from SQLite (single source of truth -> no double counting)
    final memRows = await _localDb.getMemorizationRecords();
    final memorizationRecords = memRows
        .map((r) => MemorizationRecordItem.fromDb(r))
        .toList();

    final totalPracticed = memorizationRecords.isNotEmpty
        ? memorizationRecords.length
        : (_prefs?.getInt('jood_total_practiced') ?? 0);
    final correctPracticed = memorizationRecords.isNotEmpty
        ? memorizationRecords.where((m) => m.status == 'mastered').length
        : (_prefs?.getInt('jood_correct_practiced') ?? 0);
    final reviewPracticed = memorizationRecords.isNotEmpty
        ? memorizationRecords.where((m) => m.status == 'needs_review').length
        : (_prefs?.getInt('jood_review_practiced') ?? 0);

    // 5. Today's read pages count
    final today = _formatToday();
    final todayCount = await _localDb.getPagesReadOnDate(today);
    if (!mounted) return;

    state = state.copyWith(
      lastReadPage: lastPage,
      readPages: readPages,
      streakDays: streak,
      lastActiveDateString: lastActive,
      totalPracticedAyahs: totalPracticed,
      correctPracticedAyahs: correctPracticed,
      reviewNeededAyahs: reviewPracticed,
      bookmarks: bookmarks,
      khatmaPlan: khatma,
      todayPagesCount: todayCount,
      memorizationRecords: memorizationRecords,
    );

    await _updateStreakOnLaunch();
  }

  Future<List<BookmarkItem>> _loadBookmarks() async {
    final db = DatabaseHelper.instance;
    if (_prefs?.getBool('bookmark_colors_v2') != true) {
      final legacy = await _localDb.getBookmarks();
      await db.migrateLegacyBookmarks(prefs: _prefs, legacyDbBookmarks: legacy);
      // Only enrich existing records. A deletion from the new store is final.
      final colors = <String, String>{};
      for (final raw
          in _prefs?.getStringList('jood_bookmarks') ?? const <String>[]) {
        try {
          final item = BookmarkItem.fromJson(
            jsonDecode(raw) as Map<String, dynamic>,
          );
          colors['${item.surahNumber}:${item.ayahNumber}'] = item.colorHex;
        } on FormatException {
          continue;
        } on TypeError {
          continue;
        }
      }
      for (final row in legacy) {
        final item = BookmarkItem.fromDb(row);
        colors['${item.surahNumber}:${item.ayahNumber}'] = item.colorHex;
      }
      final connection = await db.database;
      if (connection == null) throw StateError('Bookmarks unavailable');
      await connection.transaction((txn) async {
        for (final entry in colors.entries) {
          await txn.update(
            'bookmarks',
            {'color_hex': entry.value},
            where: 'surah_number = ? AND ayah_number = ? AND color_hex IS NULL',
            whereArgs: entry.key.split(':'),
          );
        }
      });
      await _prefs?.setBool('bookmark_colors_v2', true);
    }
    final rows = await db.getBookmarksWithVerses();
    return rows.map(BookmarkItem.fromDb).toList();
  }

  /// Pure calendar-day difference in UTC to eliminate timezone/DST midnight drift
  static int calculateCalendarDayDifference(
    DateTime fromDate,
    DateTime toDate,
  ) {
    final startUtc = DateTime.utc(fromDate.year, fromDate.month, fromDate.day);
    final endUtc = DateTime.utc(toDate.year, toDate.month, toDate.day);
    return endUtc.difference(startUtc).inDays;
  }

  String _formatToday() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> _updateStreakOnLaunch() async {
    final today = _formatToday();
    final lastActive = state.lastActiveDateString;

    if (lastActive == null) {
      await _saveStreak(1, today);
      return;
    }

    if (lastActive == today) {
      return;
    }

    try {
      final lastDate = DateTime.parse(lastActive);
      final difference = calculateCalendarDayDifference(
        lastDate,
        DateTime.now(),
      );
      if (difference == 1) {
        await _saveStreak(state.streakDays + 1, today);
      } else if (difference > 1) {
        await _saveStreak(1, today);
      }
    } on FormatException {
      await _saveStreak(1, today);
    }
  }

  Future<void> _saveStreak(int streak, String dateStr) async {
    state = state.copyWith(streakDays: streak, lastActiveDateString: dateStr);
    await _prefs?.setInt('jood_streak_days', streak);
    await _prefs?.setString('jood_last_active_date', dateStr);
    await _localDb.saveReadingProgress(
      lastReadPage: state.lastReadPage,
      readPages: state.readPages,
      streakDays: streak,
      lastActiveDate: dateStr,
      dailyGoal: state.khatmaPlan.dailyGoal,
    );
  }

  Future<void> rememberPage(int page) => _write(() async {
    if (page == state.lastReadPage || page < 1 || page > 604) return;
    await _localDb.saveLastPosition(page);
    state = state.copyWith(lastReadPage: page);
  });

  /// Mark a mushaf page as read and update last read position
  Future<void> recordPageRead(int pageNumber) => _write(() async {
    if (pageNumber < 1 || pageNumber > 604) return;
    await _updateStreakOnLaunch();
    final result = await _localDb.completePage(_formatToday(), pageNumber);
    final updatedPages = result.pages;
    final todayCount = result.todayCount;
    if (!mounted) return;

    final updatedKhatma = state.khatmaPlan.copyWith(
      completedPages: updatedPages.length,
      currentPage: pageNumber,
    );

    state = state.copyWith(
      lastReadPage: pageNumber,
      readPages: updatedPages,
      khatmaPlan: updatedKhatma,
      todayPagesCount: todayCount,
    );
  });

  /// Update Khatma plan (name, daily goal, target date)
  Future<void> updateKhatmaPlan({
    required String name,
    required int dailyGoal,
    DateTime? targetDate,
  }) => _write(() async {
    final updated = state.khatmaPlan.copyWith(
      name: name,
      dailyGoal: dailyGoal,
      targetDate: targetDate,
    );
    state = state.copyWith(khatmaPlan: updated);

    await _localDb.updateKhatmaPlan(
      name: name,
      dailyGoal: dailyGoal,
      targetDate: targetDate,
    );
    await _prefs?.setInt('jood_daily_goal', dailyGoal);
  });

  /// Record genuine recitation session from Gemini API into SQLite
  Future<void> recordPracticeResult({
    required int surahNumber,
    required int ayahNumber,
    required String surahName,
    required int score,
    String? notes,
  }) => _write(() async {
    // Save to SQLite (upserts by surahNumber + ayahNumber so metrics never double-count!)
    await _localDb.saveMemorizationRecord(
      surahNumber: surahNumber,
      ayahNumber: ayahNumber,
      surahName: surahName,
      score: score,
      notes: notes,
    );

    final memRows = await _localDb.getMemorizationRecords();
    final memorizationRecords = memRows
        .map((r) => MemorizationRecordItem.fromDb(r))
        .toList();

    final total = memorizationRecords.length;
    final correct = memorizationRecords
        .where((m) => m.status == 'mastered')
        .length;
    final review = memorizationRecords
        .where((m) => m.status == 'needs_review')
        .length;

    state = state.copyWith(
      totalPracticedAyahs: total,
      correctPracticedAyahs: correct,
      reviewNeededAyahs: review,
      memorizationRecords: memorizationRecords,
    );

    await _prefs?.setInt('jood_total_practiced', total);
    await _prefs?.setInt('jood_correct_practiced', correct);
    await _prefs?.setInt('jood_review_practiced', review);

    await _updateStreakOnLaunch();
  });

  /// Add or update a bookmark
  Future<void> toggleBookmark({
    required int surahNumber,
    required String surahName,
    required int ayahNumber,
    required int pageNumber,
    required String ayahText,
    String? label,
    String? colorHex,
  }) => _write(() async {
    final existingIndex = state.bookmarks.indexWhere(
      (b) => b.surahNumber == surahNumber && b.ayahNumber == ayahNumber,
    );

    List<BookmarkItem> updatedList;
    if (existingIndex >= 0) {
      updatedList = List.from(state.bookmarks)..removeAt(existingIndex);
      await DatabaseHelper.instance.deleteBookmark(
        surahNumber: surahNumber,
        ayahNumber: ayahNumber,
      );
    } else {
      final newBookmark = BookmarkItem(
        id: '$surahNumber:$ayahNumber',
        surahNumber: surahNumber,
        surahName: surahName,
        ayahNumber: ayahNumber,
        pageNumber: pageNumber,
        ayahText: ayahText,
        label: label ?? 'علامة حفظ',
        colorHex: colorHex ?? '#C5A059',
        createdAt: DateTime.now(),
      );
      updatedList = [newBookmark, ...state.bookmarks];
      await DatabaseHelper.instance.upsertBookmark(
        surahNumber: surahNumber,
        ayahNumber: ayahNumber,
        pageNumber: pageNumber,
        label: newBookmark.label,
        colorHex: newBookmark.colorHex,
        createdAt: newBookmark.createdAt.toIso8601String(),
      );
    }

    state = state.copyWith(bookmarks: updatedList);
  });

  bool isAyahBookmarked(int surahNumber, int ayahNumber) {
    return state.bookmarks.any(
      (b) => b.surahNumber == surahNumber && b.ayahNumber == ayahNumber,
    );
  }

  Future<void> removeBookmark(String id) => _write(() async {
    final removed = state.bookmarks.where((b) => b.id == id).toList();
    final updatedList = state.bookmarks.where((b) => b.id != id).toList();
    for (final b in removed) {
      await DatabaseHelper.instance.deleteBookmark(
        surahNumber: b.surahNumber,
        ayahNumber: b.ayahNumber,
      );
    }
    state = state.copyWith(bookmarks: updatedList);
  });

  Future<void> setDailyGoal(int pages) async {
    await updateKhatmaPlan(
      name: state.khatmaPlan.name,
      dailyGoal: pages,
      targetDate: state.khatmaPlan.targetDate,
    );
  }

  /// Reset all stored progress, bookmarks, and SQLite tables
  Future<void> clearAllData() => _write(() async {
    await DatabaseHelper.instance.clearBookmarks();
    await _localDb.clearAll();
    state = UserProgressState(
      khatmaPlan: KhatmaPlan(startDate: DateTime.now()),
    );
    await _prefs?.remove('jood_last_read_page');
    await _prefs?.remove('jood_read_pages');
    await _prefs?.remove('jood_streak_days');
    await _prefs?.remove('jood_last_active_date');
    await _prefs?.remove('jood_total_practiced');
    await _prefs?.remove('jood_correct_practiced');
    await _prefs?.remove('jood_review_practiced');
    await _prefs?.remove('jood_bookmarks');
    await _prefs?.remove('jood_daily_goal');
  });
}

final userProgressProvider =
    StateNotifierProvider<UserProgressNotifier, UserProgressState>((ref) {
      return UserProgressNotifier();
    });
