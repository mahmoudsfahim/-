import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../../features/mushaf/domain/models/ayah.dart';

/// Clean, lightweight SQLite helper for `jood_quran.db` powering:
/// - Offline 6,236-ayah index (`ayahs`) with normalized `text_clean` search
/// - Persisted `bookmarks` (with automatic SharedPreferences/legacy migration)
/// - Personal verse reflections (`ayah_notes`)
/// - Offline `tafsir_cache` per source
class DatabaseHelper {
  static const String dbFileName = 'jood_quran.db';
  static const int _schemaVersion = 2;
  static const String _bookmarkMigrationPrefKey = 'jood_quran_bookmarks_migrated_v1';

  static final RegExp _leadingBasmalahRegex = RegExp(
    r'^\s*بِسْمِ\s+[ٱا]للَّهِ\s+[ٱا]لرَّحْمَ[ـٰ]*نِ\s+[ٱا]لرَّحِيمِ\s*',
  );
  static final RegExp _diacriticsRegex = RegExp(
    r'[\u064B-\u0652\u0670\u06D6-\u06ED\u0640\u06DF-\u06E8\ufeff]',
  );

  static DatabaseHelper? _instance;
  static DatabaseHelper get instance {
    _instance ??= DatabaseHelper._();
    return _instance!;
  }

  final Future<String> Function()? _dbPathResolver;
  final DatabaseFactory? _customFactory;

  Database? _db;
  Future<Database?>? _initFuture;
  Future<void>? _seedFuture;
  Map<int, String>? _surahNamesCache;

  DatabaseHelper._()
      : _dbPathResolver = null,
        _customFactory = null;

  @visibleForTesting
  DatabaseHelper.forTesting({
    Future<String> Function()? dbPathResolver,
    DatabaseFactory? factory,
  })  : _dbPathResolver = dbPathResolver,
        _customFactory = factory;

  /// Strips Arabic harakat/tashkeel and normalizes Alef, Teh Marbuta, Yeh, and Hamza seats.
  static String normalizeArabicClean(String input) {
    if (input.isEmpty) return '';
    var s = input.replaceAll(_diacriticsRegex, '');
    s = s.replaceAll(RegExp(r'[إأآٱ]'), 'ا');
    s = s.replaceAll('ة', 'ه');
    s = s.replaceAll(RegExp(r'[ىي]'), 'ي');
    s = s.replaceAll(RegExp(r'[ؤئ]'), 'ء');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Builds a clean indexed representation matching both standard Arabic spelling
  /// (e.g., "الكتاب", "ابراهيم", "صلاة") and bare Uthmani spelling ("الرحمن").
  static String buildSearchableTextClean(String uthmaniText) {
    final stripped = normalizeArabicClean(uthmaniText);
    final expanded = normalizeArabicClean(
      uthmaniText.replaceAll('و\u0670', 'ا').replaceAll('\u0670', 'ا'),
    );
    if (stripped == expanded) return expanded;
    return '$expanded | $stripped';
  }

  static String _sanitizeAyahText(String rawText, int surahNum, int ayahNum) {
    var text = rawText.replaceAll('\ufeff', '').trim();
    if (ayahNum == 1 && surahNum != 1 && surahNum != 9) {
      text = text.replaceFirst(_leadingBasmalahRegex, '').trim();
    }
    return text;
  }

  Future<Database?> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    _initFuture ??= _open();
    try {
      _db = await _initFuture!;
      return _db;
    } finally {
      _initFuture = null;
    }
  }

  Future<Database?> _open() async {
    try {
      final path = _dbPathResolver != null
          ? await _dbPathResolver()
          : p.join(await getDatabasesPath(), dbFileName);

      if (_customFactory != null) {
        return await _customFactory.openDatabase(
          path,
          options: OpenDatabaseOptions(
            version: _schemaVersion,
            onCreate: _onCreate,
            onUpgrade: _onUpgrade,
          ),
        );
      }

      return await openDatabase(
        path,
        version: _schemaVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      );
    } catch (e) {
      debugPrint('DatabaseHelper._open skipped/error: $e');
      return null;
    }
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE bookmarks ADD COLUMN color_hex TEXT');
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ayahs (
        id INTEGER PRIMARY KEY,
        surah_number INTEGER NOT NULL,
        ayah_number INTEGER NOT NULL,
        page_number INTEGER NOT NULL,
        juz_number INTEGER NOT NULL,
        text_uthmani TEXT NOT NULL,
        text_clean TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ayahs_surah_ayah ON ayahs (surah_number, ayah_number)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ayahs_page ON ayahs (page_number)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ayahs_text_clean ON ayahs (text_clean)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS bookmarks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        surah_number INTEGER NOT NULL,
        ayah_number INTEGER NOT NULL,
        page_number INTEGER NOT NULL,
        label TEXT NOT NULL DEFAULT '',
        color_hex TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_bookmarks_surah_ayah ON bookmarks (surah_number, ayah_number)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS ayah_notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        surah_number INTEGER NOT NULL,
        ayah_number INTEGER NOT NULL,
        note_text TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_ayah_notes_surah_ayah ON ayah_notes (surah_number, ayah_number)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS tafsir_cache (
        surah_number INTEGER NOT NULL,
        ayah_number INTEGER NOT NULL,
        source_id TEXT NOT NULL DEFAULT 'ar.muyassar',
        tafsir_text TEXT NOT NULL,
        PRIMARY KEY (surah_number, ayah_number, source_id)
      )
    ''');
  }

  Future<Map<int, String>> _loadSurahNames() async {
    if (_surahNamesCache != null) return _surahNamesCache!;
    final Map<int, String> names = {};
    try {
      final raw = await rootBundle.loadString('assets/data/surahs.json');
      final list = jsonDecode(raw) as List<dynamic>;
      for (final item in list) {
        if (item is Map && item['number'] != null && item['name'] != null) {
          names[(item['number'] as num).toInt()] = item['name'].toString();
        }
      }
    } catch (_) {}
    _surahNamesCache = names;
    return names;
  }

  /// Populates `ayahs` once on first launch from bundled `quran_uthmani.json`
  /// inside a single SQLite batch transaction so startup remains fast and non-blocking.
  Future<void> ensureSeeded({String? overrideQuranJson}) async {
    _seedFuture ??= _runSeedIfNeeded(overrideQuranJson: overrideQuranJson);
    try {
      await _seedFuture;
    } finally {
      _seedFuture = null;
    }
  }

  Future<void> _runSeedIfNeeded({String? overrideQuranJson}) async {
    final db = await database;
    if (db == null || !db.isOpen) return;

    final existingCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM ayahs'),
        ) ??
        0;
    if (existingCount >= 6236) return;

    try {
      final rawJson =
          overrideQuranJson ?? await rootBundle.loadString('assets/data/quran_uthmani.json');
      final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
      final surahs = (decoded['data']?['surahs'] ?? decoded['surahs']) as List<dynamic>? ?? [];
      if (surahs.isEmpty) return;

      await db.transaction((txn) async {
        final batch = txn.batch();
        int fallbackId = 1;
        for (final s in surahs) {
          if (s is! Map) continue;
          final surahNum = (s['number'] as num?)?.toInt() ?? 0;
          final ayahsList = s['ayahs'] as List<dynamic>? ?? const [];
          for (final a in ayahsList) {
            if (a is! Map) continue;
            final ayahNum = (a['numberInSurah'] as num?)?.toInt() ?? 0;
            final globalId = (a['number'] as num?)?.toInt() ?? fallbackId;
            fallbackId++;
            final pageNum = (a['page'] as num?)?.toInt() ?? 1;
            final juzNum = (a['juz'] as num?)?.toInt() ?? 1;
            final textUthmani = _sanitizeAyahText(
              a['text']?.toString() ?? '',
              surahNum,
              ayahNum,
            );
            final textClean = buildSearchableTextClean(textUthmani);
            batch.insert(
              'ayahs',
              {
                'id': globalId,
                'surah_number': surahNum,
                'ayah_number': ayahNum,
                'page_number': pageNum,
                'juz_number': juzNum,
                'text_uthmani': textUthmani,
                'text_clean': textClean,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
        await batch.commit(noResult: true);
      });
    } catch (e) {
      debugPrint('DatabaseHelper._runSeedIfNeeded error: $e');
    }
  }

  /// Fast indexed offline search over `ayahs.text_clean` returning [Ayah] results
  /// complete with Surah name and Mushaf page number.
  Future<List<Ayah>?> searchAyahs(String query, {int limit = 60}) async {
    final normQ = normalizeArabicClean(query);
    final expQ = normalizeArabicClean(
      query.replaceAll('و\u0670', 'ا').replaceAll('\u0670', 'ا'),
    );
    if (normQ.length < 2) return [];

    final db = await database;
    if (db == null || !db.isOpen) return null;

    await ensureSeeded();
    final seededCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM ayahs'),
        ) ??
        0;
    if (seededCount == 0) return null;

    final surahNames = await _loadSurahNames();
    final rows = normQ == expQ
        ? await db.query(
            'ayahs',
            where: 'text_clean LIKE ?',
            whereArgs: ['%$normQ%'],
            orderBy: 'id ASC',
            limit: limit,
          )
        : await db.query(
            'ayahs',
            where: 'text_clean LIKE ? OR text_clean LIKE ?',
            whereArgs: ['%$normQ%', '%$expQ%'],
            orderBy: 'id ASC',
            limit: limit,
          );

    return rows.map((r) {
      final sNum = r['surah_number'] as int;
      final aNum = r['ayah_number'] as int;
      return Ayah(
        number: r['id'] as int,
        numberInSurah: aNum,
        text: r['text_uthmani'] as String,
        surahNumber: sNum,
        surahName: surahNames[sNum] ?? 'سورة $sNum',
        page: r['page_number'] as int,
        juz: r['juz_number'] as int,
        hizbQuarter: 1,
      );
    }).toList();
  }

  // --- Bookmarks & Migration ---

  /// Smoothly migrates existing SharedPreferences bookmarks and legacy `LocalDatabase`
  /// bookmarks into `jood_quran.db` once, without losing existing user data.
  Future<void> migrateLegacyBookmarks({
    SharedPreferences? prefs,
    List<Map<String, dynamic>>? legacyDbBookmarks,
  }) async {
    final db = await database;
    if (db == null || !db.isOpen) return;

    final sp = prefs ?? await SharedPreferences.getInstance();
    if (sp.getBool(_bookmarkMigrationPrefKey) == true) return;

    final List<Map<String, dynamic>> toInsert = [];

    if (legacyDbBookmarks != null) {
      for (final row in legacyDbBookmarks) {
        final sNum = (row['surah_number'] as num?)?.toInt();
        final aNum = (row['ayah_number'] as num?)?.toInt();
        final pNum = (row['page_number'] as num?)?.toInt() ?? 1;
        if (sNum != null && aNum != null) {
          toInsert.add({
            'surah_number': sNum,
            'ayah_number': aNum,
            'page_number': pNum,
            'label': (row['label'] ?? 'علامة حفظ').toString(),
            'created_at': (row['created_at'] ?? DateTime.now().toIso8601String()).toString(),
          });
        }
      }
    }

    final rawList = sp.getStringList('jood_bookmarks') ?? const [];
    for (final raw in rawList) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final sNum = (map['surah_number'] ?? map['surahNumber']) as num?;
        final aNum = (map['ayah_number'] ?? map['ayahNumber']) as num?;
        final pNum = (map['page_number'] ?? map['pageNumber']) as num?;
        if (sNum != null && aNum != null) {
          toInsert.add({
            'surah_number': sNum.toInt(),
            'ayah_number': aNum.toInt(),
            'page_number': pNum?.toInt() ?? 1,
            'label': (map['label'] ?? 'علامة حفظ').toString(),
            'created_at': (map['created_at'] ?? map['createdAt'] ?? DateTime.now().toIso8601String())
                .toString(),
          });
        }
      } catch (_) {}
    }

    if (toInsert.isNotEmpty) {
      await db.transaction((txn) async {
        final batch = txn.batch();
        for (final row in toInsert) {
          batch.insert(
            'bookmarks',
            row,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        await batch.commit(noResult: true);
      });
    }

    await sp.setBool(_bookmarkMigrationPrefKey, true);
  }

  Future<List<Map<String, dynamic>>> getBookmarks() async {
    final db = await database;
    if (db == null || !db.isOpen) throw StateError('Bookmarks unavailable');
    return await db.query('bookmarks', orderBy: 'created_at DESC');
  }

  Future<List<Map<String, dynamic>>> getBookmarksWithVerses() async {
    final db = await database;
    if (db == null || !db.isOpen) throw StateError('Bookmarks unavailable');
    if (Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM bookmarks')) == 0) {
      return const [];
    }
    await ensureSeeded();
    final names = await _loadSurahNames();
    final rows = await db.rawQuery('''
      SELECT b.*, a.text_uthmani AS ayah_text
      FROM bookmarks b LEFT JOIN ayahs a
        ON a.surah_number = b.surah_number AND a.ayah_number = b.ayah_number
      ORDER BY b.created_at DESC
    ''');
    return [
      for (final r in rows)
        {
          ...r,
          'id': '${r['surah_number']}:${r['ayah_number']}',
          'surah_name': names[r['surah_number']] ?? "سورة ${r['surah_number']}",
        },
    ];
  }

  Future<void> upsertBookmark({
    required int surahNumber,
    required int ayahNumber,
    required int pageNumber,
    String label = 'علامة حفظ',
    String? colorHex,
    String? createdAt,
  }) async {
    final db = await database;
    if (db == null || !db.isOpen) throw StateError('Bookmarks unavailable');
    await db.insert(
      'bookmarks',
      {
        'surah_number': surahNumber,
        'ayah_number': ayahNumber,
        'page_number': pageNumber,
        'label': label,
        'color_hex': colorHex,
        'created_at': createdAt ?? DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteBookmark({
    required int surahNumber,
    required int ayahNumber,
  }) async {
    final db = await database;
    if (db == null || !db.isOpen) throw StateError('Bookmarks unavailable');
    await db.delete(
      'bookmarks',
      where: 'surah_number = ? AND ayah_number = ?',
      whereArgs: [surahNumber, ayahNumber],
    );
  }

  Future<void> clearBookmarks() async {
    final db = await database;
    if (db == null || !db.isOpen) throw StateError('Bookmarks unavailable');
    await db.delete('bookmarks');
  }

  // --- Ayah Notes ---

  Future<Map<String, dynamic>?> getAyahNote(int surahNumber, int ayahNumber) async {
    final db = await database;
    if (db == null || !db.isOpen) return null;
    final rows = await db.query(
      'ayah_notes',
      where: 'surah_number = ? AND ayah_number = ?',
      whereArgs: [surahNumber, ayahNumber],
      limit: 1,
    );
    return rows.isNotEmpty ? rows.first : null;
  }

  Future<void> saveAyahNote({
    required int surahNumber,
    required int ayahNumber,
    required String noteText,
  }) async {
    final db = await database;
    if (db == null || !db.isOpen) return;
    final trimmed = noteText.trim();
    if (trimmed.isEmpty) {
      await deleteAyahNote(surahNumber, ayahNumber);
      return;
    }
    await db.insert(
      'ayah_notes',
      {
        'surah_number': surahNumber,
        'ayah_number': ayahNumber,
        'note_text': trimmed,
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteAyahNote(int surahNumber, int ayahNumber) async {
    final db = await database;
    if (db == null || !db.isOpen) return;
    await db.delete(
      'ayah_notes',
      where: 'surah_number = ? AND ayah_number = ?',
      whereArgs: [surahNumber, ayahNumber],
    );
  }

  Future<List<Map<String, dynamic>>> getAllAyahNotes() async {
    final db = await database;
    if (db == null || !db.isOpen) return const [];
    return await db.query('ayah_notes', orderBy: 'updated_at DESC');
  }

  // --- Tafsir Cache ---

  Future<String?> getCachedTafsir(
    int surahNumber,
    int ayahNumber, {
    String sourceId = 'ar.muyassar',
  }) async {
    final db = await database;
    if (db == null || !db.isOpen) return null;
    final rows = await db.query(
      'tafsir_cache',
      columns: ['tafsir_text'],
      where: 'surah_number = ? AND ayah_number = ? AND source_id = ?',
      whereArgs: [surahNumber, ayahNumber, sourceId],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      return rows.first['tafsir_text'] as String?;
    }
    return null;
  }

  Future<void> cacheTafsir({
    required int surahNumber,
    required int ayahNumber,
    String sourceId = 'ar.muyassar',
    required String tafsirText,
  }) async {
    final db = await database;
    if (db == null || !db.isOpen) return;
    final trimmed = tafsirText.trim();
    if (trimmed.isEmpty) return;
    await db.insert(
      'tafsir_cache',
      {
        'surah_number': surahNumber,
        'ayah_number': ayahNumber,
        'source_id': sourceId,
        'tafsir_text': trimmed,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Hydrates a single [Ayah] row from `jood_quran.db` if already seeded.
  Future<Ayah?> getAyah(int surahNumber, int ayahNumber) async {
    final db = await database;
    if (db == null || !db.isOpen) return null;
    final rows = await db.query(
      'ayahs',
      where: 'surah_number = ? AND ayah_number = ?',
      whereArgs: [surahNumber, ayahNumber],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    final surahNames = await _loadSurahNames();
    return Ayah(
      number: r['id'] as int,
      numberInSurah: r['ayah_number'] as int,
      text: r['text_uthmani'] as String,
      surahNumber: surahNumber,
      surahName: surahNames[surahNumber] ?? 'سورة $surahNumber',
      page: r['page_number'] as int,
      juz: r['juz_number'] as int,
      hizbQuarter: 1,
    );
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
    }
    _db = null;
  }
}
