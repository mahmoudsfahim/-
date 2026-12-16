import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class LocalDatabase {
  static LocalDatabase? _instance;
  static Database? _db;

  LocalDatabase._();

  static LocalDatabase get instance {
    _instance ??= LocalDatabase._();
    return _instance!;
  }

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    _db = await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dbFolder = await getDatabasesPath();
    final dbPath = p.join(dbFolder, 'jood_user_data.db');

    return await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        // 1. Reading Progress
        await db.execute('''
          CREATE TABLE reading_progress (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            last_read_page INTEGER NOT NULL DEFAULT 1,
            read_pages_json TEXT NOT NULL DEFAULT '[]',
            streak_days INTEGER NOT NULL DEFAULT 1,
            last_active_date TEXT,
            daily_goal_pages INTEGER NOT NULL DEFAULT 4,
            updated_at TEXT NOT NULL
          )
        ''');

        // Insert initial progress row
        await db.execute('''
          INSERT INTO reading_progress (id, last_read_page, read_pages_json, streak_days, last_active_date, daily_goal_pages, updated_at)
          VALUES (1, 1, '[]', 1, NULL, 4, datetime('now'))
        ''');

        // 2. Khatma Plans
        await db.execute('''
          CREATE TABLE khatma_plans (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            total_pages INTEGER NOT NULL DEFAULT 604,
            daily_goal INTEGER NOT NULL DEFAULT 4,
            start_date TEXT NOT NULL,
            target_date TEXT,
            current_page INTEGER NOT NULL DEFAULT 1,
            completed_pages INTEGER NOT NULL DEFAULT 0,
            is_active INTEGER NOT NULL DEFAULT 1
          )
        ''');

        // Insert default Khatma plan
        await db.execute('''
          INSERT INTO khatma_plans (name, total_pages, daily_goal, start_date, is_active)
          VALUES ('ختمة تلاوة وتدبّر', 604, 4, date('now'), 1)
        ''');

        // 3. Memorization & Recitation Records
        await db.execute('''
          CREATE TABLE memorization_records (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            surah_number INTEGER NOT NULL,
            ayah_number INTEGER NOT NULL,
            surah_name TEXT,
            status TEXT NOT NULL,
            last_score INTEGER NOT NULL,
            notes TEXT,
            last_reviewed_at TEXT NOT NULL
          )
        ''');

        // 4. Bookmarks
        await db.execute('''
          CREATE TABLE bookmarks (
            id TEXT PRIMARY KEY,
            surah_number INTEGER NOT NULL,
            surah_name TEXT NOT NULL,
            ayah_number INTEGER NOT NULL,
            page_number INTEGER NOT NULL,
            ayah_text TEXT NOT NULL,
            label TEXT NOT NULL,
            color_hex TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');

        // 5. Daily reading logs for precise streak & statistics
        await db.execute('''
          CREATE TABLE daily_reading_log (
            date TEXT PRIMARY KEY,
            pages_count INTEGER NOT NULL DEFAULT 0,
            pages_json TEXT NOT NULL DEFAULT '[]'
          )
        ''');
      },
    );
  }

  // --- Reading Progress ---

  Future<Map<String, dynamic>?> getReadingProgress() async {
    final db = await database;
    final List<Map<String, dynamic>> res = await db.query(
      'reading_progress',
      where: 'id = 1',
      limit: 1,
    );
    if (res.isNotEmpty) return res.first;
    return null;
  }

  Future<void> saveReadingProgress({
    required int lastReadPage,
    required Set<int> readPages,
    required int streakDays,
    String? lastActiveDate,
    int dailyGoal = 4,
  }) async {
    final db = await database;
    await db.update(
      'reading_progress',
      {
        'last_read_page': lastReadPage,
        'read_pages_json': jsonEncode(readPages.toList()),
        'streak_days': streakDays,
        'last_active_date': lastActiveDate,
        'daily_goal_pages': dailyGoal,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = 1',
    );
  }

  // --- Khatma Plans ---

  Future<Map<String, dynamic>?> getActiveKhatma() async {
    final db = await database;
    final List<Map<String, dynamic>> res = await db.query(
      'khatma_plans',
      where: 'is_active = 1',
      orderBy: 'id DESC',
      limit: 1,
    );
    if (res.isNotEmpty) return res.first;
    return null;
  }

  Future<void> updateKhatmaPlan({
    required String name,
    required int dailyGoal,
    DateTime? targetDate,
  }) async {
    final db = await database;
    final active = await getActiveKhatma();
    if (active != null) {
      await db.update(
        'khatma_plans',
        {
          'name': name,
          'daily_goal': dailyGoal,
          'target_date': targetDate?.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [active['id']],
      );
    } else {
      await db.insert('khatma_plans', {
        'name': name,
        'total_pages': 604,
        'daily_goal': dailyGoal,
        'start_date': DateTime.now().toIso8601String(),
        'target_date': targetDate?.toIso8601String(),
        'is_active': 1,
      });
    }
  }

  // --- Memorization Records ---

  Future<List<Map<String, dynamic>>> getMemorizationRecords() async {
    final db = await database;
    return await db.query(
      'memorization_records',
      orderBy: 'last_reviewed_at DESC',
    );
  }

  Future<void> saveMemorizationRecord({
    required int surahNumber,
    required int ayahNumber,
    required String surahName,
    required int score,
    String? notes,
  }) async {
    final db = await database;
    final status = score >= 90 ? 'mastered' : 'needs_review';
    final existing = await db.query(
      'memorization_records',
      where: 'surah_number = ? AND ayah_number = ?',
      whereArgs: [surahNumber, ayahNumber],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      await db.update(
        'memorization_records',
        {
          'surah_name': surahName,
          'status': status,
          'last_score': score,
          'notes': notes,
          'last_reviewed_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    } else {
      await db.insert('memorization_records', {
        'surah_number': surahNumber,
        'ayah_number': ayahNumber,
        'surah_name': surahName,
        'status': status,
        'last_score': score,
        'notes': notes,
        'last_reviewed_at': DateTime.now().toIso8601String(),
      });
    }
  }

  // --- Bookmarks ---

  Future<List<Map<String, dynamic>>> getBookmarks() async {
    final db = await database;
    return await db.query('bookmarks', orderBy: 'created_at DESC');
  }

  Future<void> saveLastPosition(int page) async {
    final db = await database;
    await db.update('reading_progress', {
      'last_read_page': page,
      'updated_at': DateTime.now().toIso8601String(),
    }, where: 'id = 1');
  }

  // --- Daily Reading Logs ---

  /// Commit all three views of the reader's progress together.
  Future<({Set<int> pages, int todayCount})> completePage(
    String date, int page,
  ) async {
    final db = await database;
    return db.transaction((txn) async {
      final progress = (await txn.query('reading_progress', where: 'id = 1')).single;
      final log = await txn.query('daily_reading_log',
          where: 'date = ?', whereArgs: [date]);
      final pages = (jsonDecode(progress['read_pages_json'] as String) as List)
          .cast<int>().toSet()..add(page);
      final today = log.isEmpty ? <int>{} :
          (jsonDecode(log.single['pages_json'] as String) as List).cast<int>().toSet();
      today.add(page);
      await txn.insert('daily_reading_log', {
        'date': date,
        'pages_count': today.length,
        'pages_json': jsonEncode(today.toList()),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.update('reading_progress', {
        'last_read_page': page,
        'read_pages_json': jsonEncode(pages.toList()),
        'updated_at': DateTime.now().toIso8601String(),
      }, where: 'id = 1');
      await txn.update('khatma_plans', {
        'completed_pages': pages.length,
        'current_page': page,
      }, where: 'is_active = 1');
      return (pages: pages, todayCount: today.length);
    });
  }

  Future<int> getPagesReadOnDate(String dateStr) async {
    final db = await database;
    final List<Map<String, dynamic>> res = await db.query(
      'daily_reading_log',
      columns: ['pages_count'],
      where: 'date = ?',
      whereArgs: [dateStr],
      limit: 1,
    );
    if (res.isNotEmpty) {
      return res.first['pages_count'] as int? ?? 0;
    }
    return 0;
  }

  // --- Clear All Data ---

  Future<void> clearAll() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('bookmarks');
      await txn.delete('memorization_records');
      await txn.delete('daily_reading_log');
      await txn.update(
        'reading_progress',
        {
          'last_read_page': 1,
          'read_pages_json': '[]',
          'streak_days': 1,
          'last_active_date': null,
          'daily_goal_pages': 4,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = 1',
      );
      await txn.update(
        'khatma_plans',
        {
          'name': 'ختمة تلاوة وتدبّر',
          'daily_goal': 4,
          'target_date': null,
          'completed_pages': 0,
          'current_page': 1,
          'start_date': DateTime.now().toIso8601String(),
        },
        where: 'is_active = 1',
      );
    });
  }

  // --- Offline Quran Page Cache (Fallback Storage) ---

  Future<void> cacheQuranPage(int pageNumber, String jsonData) async {
    try {
      final db = await database;
      await db.execute('''
        CREATE TABLE IF NOT EXISTS cached_quran_pages (
          page_number INTEGER PRIMARY KEY,
          json_data TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      await db.insert(
        'cached_quran_pages',
        {
          'page_number': pageNumber,
          'json_data': jsonData,
          'updated_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  Future<String?> getCachedQuranPage(int pageNumber) async {
    try {
      final db = await database;
      await db.execute('''
        CREATE TABLE IF NOT EXISTS cached_quran_pages (
          page_number INTEGER PRIMARY KEY,
          json_data TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      final res = await db.query(
        'cached_quran_pages',
        where: 'page_number = ?',
        whereArgs: [pageNumber],
        limit: 1,
      );
      if (res.isNotEmpty) {
        return res.first['json_data'] as String?;
      }
    } catch (_) {}
    return null;
  }
}
