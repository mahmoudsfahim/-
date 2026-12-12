import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import '../../../core/data/database_helper.dart';
import '../../../core/data/local_database.dart';
import '../domain/models/ayah.dart';

class QuranRepositoryException implements Exception {
  final String message;
  const QuranRepositoryException(this.message);

  @override
  String toString() => message;
}

/// Unified Quran repository providing complete offline Quran data
/// (6236 ayahs, 604 pages, 114 surahs) backed by pre-bundled SQLite (`quran.db`,
/// which includes complete Uthmani text, Tafseer Al-Muyassar, and Tajweed markup)
/// + complete bundled JSON (`quran_uthmani.json`), with memory/disk caching and
/// graceful online fallback (`api.alquran.cloud`).
class QuranRepository {
  final Dio _dio;
  final Map<int, MushafPageData> _pageCache = {};
  final Map<String, String> _tafseerCache = {};
  Map<String, List<Map<String, String>>>? _vocabularyMap;
  Map<int, String>? _cleanSurahNames;
  Database? _db;
  bool _isDbInitializing = false;
  SharedPreferences? _prefs;

  // Bundled 100% offline JSON fallback structures (from quran_uthmani.json)
  Map<int, MushafPageData>? _bundledPages;
  Map<String, Ayah>? _bundledAyahsMap;
  List<Ayah>? _allAyahsList;
  bool _isBundledLoading = false;

  static final RegExp _leadingBasmalahRegex = RegExp(
    r'^\s*بِسْمِ\s+[ٱا]للَّهِ\s+[ٱا]لرَّحْمَ[ـٰ]*نِ\s+[ٱا]لرَّحِيمِ\s*',
  );

  QuranRepository({Dio? dio, SharedPreferences? prefs})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 5),
                receiveTimeout: const Duration(seconds: 8),
                sendTimeout: const Duration(seconds: 5),
                headers: {'Accept': 'application/json'},
              ),
            ),
        _prefs = prefs;

  Future<void> _ensurePrefs() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  /// Strips UTF-8 BOM (`\ufeff`) and duplicated opening Basmalah on Ayah 1
  /// of Surahs 2..114 (except Surah 1 Al-Fatihah where Basmalah is Ayah 1,
  /// and Surah 9 At-Tawbah which has no Basmalah).
  static String sanitizeAyahText(
    String rawText,
    int surahNumber,
    int numberInSurah,
  ) {
    var text = rawText.replaceAll('\ufeff', '').trim();
    if (numberInSurah == 1 && surahNumber != 1 && surahNumber != 9) {
      text = text.replaceFirst(_leadingBasmalahRegex, '').trim();
    }
    return text;
  }

  static String cleanSurahTitle(String rawTitle, {Map<int, String>? namesMap, int? surahNumber}) {
    if (surahNumber != null && namesMap != null && namesMap.containsKey(surahNumber)) {
      return namesMap[surahNumber]!;
    }
    return rawTitle
        .replaceAll('\ufeff', '')
        .replaceFirst(RegExp(r'^سُ?ورَةُ?\s+'), '')
        .trim();
  }

  Future<Map<int, String>> _ensureCleanSurahNames() async {
    if (_cleanSurahNames != null) return _cleanSurahNames!;
    final Map<int, String> names = {};
    try {
      final surahsStr = await rootBundle.loadString('assets/data/surahs.json');
      final List<dynamic> sList = jsonDecode(surahsStr);
      for (final item in sList) {
        if (item is Map && item['number'] != null && item['name'] != null) {
          names[item['number'] as int] = item['name'] as String;
        }
      }
    } catch (_) {}
    _cleanSurahNames = names;
    return names;
  }

  /// Ensure bundled complete Quran (604 pages, 114 surahs, 6236 ayahs)
  /// is loaded and indexed into memory from assets/data/quran_uthmani.json
  Future<void> _ensureBundledData() async {
    if (_bundledPages != null && _bundledPages!.isNotEmpty) return;
    if (_isBundledLoading) {
      for (int i = 0; i < 20; i++) {
        await Future.delayed(const Duration(milliseconds: 100));
        if (_bundledPages != null && _bundledPages!.isNotEmpty) return;
      }
    }

    _isBundledLoading = true;
    try {
      final cleanSurahNames = await _ensureCleanSurahNames();
      final jsonStr = await rootBundle.loadString('assets/data/quran_uthmani.json');
      final jsonMap = jsonDecode(jsonStr);
      final rawSurahs = (jsonMap['data']?['surahs'] ?? jsonMap['surahs']) as List<dynamic>? ?? [];

      final Map<int, List<Ayah>> pagesMap = {};
      final Map<String, Ayah> ayahsMap = {};
      final List<Ayah> allAyahs = [];

      for (final s in rawSurahs) {
        final sNum = s['number'] as int;
        final rawName = s['name'] as String? ?? '';
        final sName = cleanSurahTitle(rawName, namesMap: cleanSurahNames, surahNumber: sNum);
        final ayahsList = s['ayahs'] as List<dynamic>? ?? [];

        for (final a in ayahsList) {
          final pageNum = a['page'] as int? ?? 1;
          final aNumInSurah = a['numberInSurah'] as int? ?? 0;
          final cleanText = sanitizeAyahText(
            a['text'] as String? ?? '',
            sNum,
            aNumInSurah,
          );

          final ayah = Ayah(
            number: a['number'] as int? ?? 0,
            numberInSurah: aNumInSurah,
            text: cleanText,
            surahNumber: sNum,
            surahName: sName,
            page: pageNum,
            juz: a['juz'] as int? ?? 1,
            hizbQuarter: a['hizbQuarter'] as int? ?? 1,
            sajda: a['sajda'] is bool ? a['sajda'] as bool : (a['sajda'] != null && a['sajda'] != false),
          );

          pagesMap.putIfAbsent(pageNum, () => []).add(ayah);
          ayahsMap['$sNum:$aNumInSurah'] = ayah;
          allAyahs.add(ayah);
        }
      }

      final Map<int, MushafPageData> bundledPages = {};
      for (final entry in pagesMap.entries) {
        bundledPages[entry.key] = MushafPageData(
          pageNumber: entry.key,
          ayahs: entry.value,
          primarySurahName: entry.value.isNotEmpty ? entry.value.first.surahName : '',
          juzNumber: entry.value.isNotEmpty ? entry.value.first.juz : 1,
        );
      }

      _bundledPages = bundledPages;
      _bundledAyahsMap = ayahsMap;
      _allAyahsList = allAyahs;
    } catch (e, stack) {
      debugPrint('QuranRepository - Error loading bundled quran_uthmani.json: $e\n$stack');
    } finally {
      _isBundledLoading = false;
    }
  }

  /// Initialize and open the pre-bundled SQLite database (quran.db)
  Future<Database?> _ensureDatabase() async {
    if (_db != null && _db!.isOpen) return _db;
    if (_isDbInitializing) {
      for (int i = 0; i < 20; i++) {
        await Future.delayed(const Duration(milliseconds: 100));
        if (_db != null && _db!.isOpen) return _db;
      }
    }

    _isDbInitializing = true;
    try {
      final dbFolder = await getDatabasesPath();
      final dbPath = p.join(dbFolder, 'quran_v1.db');

      final exists = await File(dbPath).exists();
      if (!exists) {
        try {
          await Directory(dbFolder).create(recursive: true);
        } catch (_) {}

        final ByteData data = await rootBundle.load('assets/data/quran.db');
        final List<int> bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
        await File(dbPath).writeAsBytes(bytes, flush: true);
      }

      _db = await openDatabase(dbPath, readOnly: true);
      return _db;
    } catch (e, stack) {
      debugPrint('QuranRepository - _ensureDatabase error: $e\n$stack');
      return null;
    } finally {
      _isDbInitializing = false;
    }
  }

  Ayah _mapDbRowToAyah(Map<String, dynamic> r, Map<int, String> cleanSurahNames) {
    final sNum = r['surah_number'] as int;
    final aNumInSurah = r['number_in_surah'] as int;
    final cleanText = sanitizeAyahText(r['text'] as String? ?? '', sNum, aNumInSurah);
    final rawTajweed = (r['tajweed'] as String?)?.replaceAll('\ufeff', '').trim();
    final sName = cleanSurahTitle(
      r['surah_name'] as String? ?? '',
      namesMap: cleanSurahNames,
      surahNumber: sNum,
    );

    return Ayah(
      number: r['number'] as int,
      numberInSurah: aNumInSurah,
      text: cleanText,
      surahNumber: sNum,
      surahName: sName,
      page: r['page'] as int,
      juz: r['juz'] as int,
      hizbQuarter: r['hizb_quarter'] as int,
      sajda: (r['sajda'] as int? ?? 0) == 1,
      tafseer: r['tafseer'] as String?,
      tajweed: (rawTajweed != null && rawTajweed.isNotEmpty) ? rawTajweed : null,
    );
  }

  /// Normalize Arabic text for accurate offline search
  static String normalizeArabic(String input) {
    if (input.isEmpty) return '';
    var s = input.replaceAll(
      RegExp(r'[\u064B-\u0652\u0670\u06D6-\u06ED\u0640\u06DF-\u06E8\ufeff]'),
      '',
    );
    s = s.replaceAll(RegExp(r'[إأآٱ]'), 'ا');
    s = s.replaceAll('ة', 'ه');
    s = s.replaceAll(RegExp(r'[ىي]'), 'ي');
    s = s.replaceAll(RegExp(r'[ؤئ]'), 'ء');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Secondary Uthmani normalization expanding dagger Alif (\u0670) -> 'ا'
  /// so standard spellings like "إبراهيم", "الكتاب", "العالمين", "مالك" match Uthmani script.
  static String normalizeUthmaniExpanded(String input) {
    if (input.isEmpty) return '';
    // Replace Uthmani 'وٰ' (as in صلوٰة / زكوٰة) with 'ا', then standalone dagger Alif with 'ا'
    var s = input.replaceAll('و\u0670', 'ا').replaceAll('\u0670', 'ا');
    return normalizeArabic(s);
  }

  /// Ensure vocabulary dictionary is loaded into memory
  Future<void> _ensureVocabularyLoaded() async {
    if (_vocabularyMap != null) return;
    try {
      final str = await rootBundle.loadString('assets/data/vocabulary.json');
      final Map<String, dynamic> raw = jsonDecode(str);
      _vocabularyMap = {};
      raw.forEach((key, val) {
        if (val is List) {
          _vocabularyMap![key] = val.map((e) {
            final m = e as Map<String, dynamic>;
            return {
              'word': m['word']?.toString() ?? '',
              'meaning': m['meaning']?.toString() ?? '',
            };
          }).toList();
        }
      });
    } catch (e, stack) {
      debugPrint('QuranRepository - _ensureVocabularyLoaded error: $e\n$stack');
      _vocabularyMap = {};
    }
  }

  /// Get vocabulary items for a specific ayah, or null if not available
  Future<List<Map<String, String>>?> getAyahVocabulary(int surahNumber, int ayahNumberInSurah) async {
    await _ensureVocabularyLoaded();
    final key = '$surahNumber:$ayahNumberInSurah';
    final list = _vocabularyMap?[key];
    if (list != null && list.isNotEmpty) {
      return list;
    }
    return null;
  }

  /// Get specific Ayah by Surah number and Ayah number in Surah.
  /// Queries pre-bundled SQLite first (includes Tafseer + Tajweed tags),
  /// falling back gracefully to bundled JSON (for unit tests) and online API.
  Future<Ayah?> getAyah(int surahNumber, int ayahNumberInSurah) async {
    final cleanSurahNames = await _ensureCleanSurahNames();

    // 1. Try local SQLite database first (has complete text, tafseer & tajweed tags)
    try {
      final db = await _ensureDatabase();
      if (db != null && db.isOpen) {
        final rows = await db.query(
          'ayahs',
          where: 'surah_number = ? AND number_in_surah = ?',
          whereArgs: [surahNumber, ayahNumberInSurah],
          limit: 1,
        );
        if (rows.isNotEmpty) {
          return _mapDbRowToAyah(rows.first, cleanSurahNames);
        }
      }
    } catch (_) {}

    // 2. Fallback to bundled JSON data in memory
    await _ensureBundledData();
    final key = '$surahNumber:$ayahNumberInSurah';
    if (_bundledAyahsMap != null && _bundledAyahsMap!.containsKey(key)) {
      return _bundledAyahsMap![key];
    }

    // 3. Online fetch fallback
    try {
      final response = await _dio.get(
        'https://api.alquran.cloud/v1/ayah/$surahNumber:$ayahNumberInSurah/quran-uthmani',
      );
      if (response.statusCode == 200 && response.data != null) {
        final ayah = Ayah.fromJson(response.data['data'] as Map<String, dynamic>);
        return Ayah(
          number: ayah.number,
          numberInSurah: ayah.numberInSurah,
          text: sanitizeAyahText(ayah.text, ayah.surahNumber, ayah.numberInSurah),
          surahNumber: ayah.surahNumber,
          surahName: cleanSurahTitle(ayah.surahName, namesMap: cleanSurahNames, surahNumber: ayah.surahNumber),
          page: ayah.page,
          juz: ayah.juz,
          hizbQuarter: ayah.hizbQuarter,
          sajda: ayah.sajda,
        );
      }
    } catch (_) {}

    return null;
  }

  /// Get all ayahs of a given Surah (1..114) ordered by ayah number (offline SQLite -> JSON -> API)
  Future<List<Ayah>> getSurahAyahs(int surahNumber) async {
    final cleanSurahNames = await _ensureCleanSurahNames();

    try {
      final db = await _ensureDatabase();
      if (db != null && db.isOpen) {
        final rows = await db.query(
          'ayahs',
          where: 'surah_number = ?',
          whereArgs: [surahNumber],
          orderBy: 'number_in_surah ASC',
        );
        if (rows.isNotEmpty) {
          return rows.map((r) => _mapDbRowToAyah(r, cleanSurahNames)).toList();
        }
      }
    } catch (_) {}

    await _ensureBundledData();
    if (_allAyahsList != null && _allAyahsList!.isNotEmpty) {
      final surahAyahs = _allAyahsList!
          .where((a) => a.surahNumber == surahNumber)
          .toList()
        ..sort((a, b) => a.numberInSurah.compareTo(b.numberInSurah));
      if (surahAyahs.isNotEmpty) return surahAyahs;
    }

    try {
      final response = await _dio.get(
        'https://api.alquran.cloud/v1/surah/$surahNumber/quran-uthmani',
      );
      if (response.statusCode == 200 && response.data != null) {
        final rawAyahs =
            (response.data['data']?['ayahs'] as List<dynamic>?) ?? [];
        final surahName =
            cleanSurahTitle(response.data['data']?['name'] as String? ?? '',
                namesMap: cleanSurahNames, surahNumber: surahNumber);
        return rawAyahs.map((item) {
          final map = item as Map<String, dynamic>;
          final ayah = Ayah.fromJson(map, defaultSurahName: surahName);
          return Ayah(
            number: ayah.number,
            numberInSurah: ayah.numberInSurah,
            text: sanitizeAyahText(ayah.text, surahNumber, ayah.numberInSurah),
            surahNumber: surahNumber,
            surahName: surahName,
            page: ayah.page,
            juz: ayah.juz,
            hizbQuarter: ayah.hizbQuarter,
            sajda: ayah.sajda,
          );
        }).toList();
      }
    } catch (_) {}

    return [];
  }

  /// Get page data (1..604) with:
  /// 1. Memory cache
  /// 2. Pre-bundled SQLite database (quran_v1.db -> instant indexed lookup WITH Tajweed & Tafseer)
  /// 3. Complete bundled offline JSON (`quran_uthmani.json`)
  /// 4. Local sqflite cache (`LocalDatabase cached_quran_pages`)
  /// 5. Disk cache (`SharedPreferences`)
  /// 6. Online API (`api.alquran.cloud`)
  Future<MushafPageData> getPageData(int pageNumber) async {
    // 1. In-memory Cache Check
    if (_pageCache.containsKey(pageNumber)) {
      return _pageCache[pageNumber]!;
    }

    final cleanSurahNames = await _ensureCleanSurahNames();

    // 2. Local SQLite Database (quran_v1.db — contains all 604 pages + tajweed + tafseer)
    try {
      final db = await _ensureDatabase();
      if (db != null && db.isOpen) {
        final List<Map<String, dynamic>> rows = await db.query(
          'ayahs',
          where: 'page = ?',
          whereArgs: [pageNumber],
          orderBy: 'number ASC',
        );

        if (rows.isNotEmpty) {
          final ayahs = rows.map((r) => _mapDbRowToAyah(r, cleanSurahNames)).toList();

          final pageData = MushafPageData(
            pageNumber: pageNumber,
            ayahs: ayahs,
            primarySurahName: ayahs.first.surahName,
            juzNumber: ayahs.first.juz,
          );

          _pageCache[pageNumber] = pageData;
          return pageData;
        }
      }
    } catch (e, stack) {
      debugPrint('QuranRepository - SQLite getPageData error: $e\n$stack');
    }

    // 3. Bundled complete offline JSON dataset (also serves pure unit tests)
    await _ensureBundledData();
    if (_bundledPages != null && _bundledPages!.containsKey(pageNumber)) {
      final pageData = _bundledPages![pageNumber]!;
      _pageCache[pageNumber] = pageData;
      return pageData;
    }

    // 4. LocalDatabase sqflite cached page check
    try {
      final cachedJson = await LocalDatabase.instance.getCachedQuranPage(pageNumber);
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final Map<String, dynamic> jsonMap = jsonDecode(cachedJson);
        final pageData = MushafPageData.fromJson(jsonMap);
        if (pageData.ayahs.isNotEmpty) {
          _pageCache[pageNumber] = pageData;
          return pageData;
        }
      }
    } catch (_) {}

    // 5. SharedPreferences Cache Check
    try {
      await _ensurePrefs();
      final cachedStr = _prefs?.getString('quran_page_$pageNumber');
      if (cachedStr != null && cachedStr.isNotEmpty) {
        final Map<String, dynamic> jsonMap = jsonDecode(cachedStr);
        final cachedPage = MushafPageData.fromJson(jsonMap);
        if (cachedPage.ayahs.isNotEmpty) {
          _pageCache[pageNumber] = cachedPage;
          return cachedPage;
        }
      }
    } catch (_) {}

    // 6. Online Fetch fallback
    try {
      final response = await _dio.get(
        'https://api.alquran.cloud/v1/page/$pageNumber/quran-uthmani',
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = response.data['data'];
        final List<dynamic> ayahsRaw = data['ayahs'] ?? [];

        final ayahs = ayahsRaw.map((a) {
          final parsed = Ayah.fromJson(a as Map<String, dynamic>);
          return Ayah(
            number: parsed.number,
            numberInSurah: parsed.numberInSurah,
            text: sanitizeAyahText(parsed.text, parsed.surahNumber, parsed.numberInSurah),
            surahNumber: parsed.surahNumber,
            surahName: cleanSurahTitle(parsed.surahName, namesMap: cleanSurahNames, surahNumber: parsed.surahNumber),
            page: parsed.page,
            juz: parsed.juz,
            hizbQuarter: parsed.hizbQuarter,
            sajda: parsed.sajda,
          );
        }).toList();
        final primarySurah = ayahs.isNotEmpty ? ayahs.first.surahName : '';
        final juz = ayahs.isNotEmpty ? ayahs.first.juz : 1;

        final pageData = MushafPageData(
          pageNumber: pageNumber,
          ayahs: ayahs,
          primarySurahName: primarySurah,
          juzNumber: juz,
        );

        _pageCache[pageNumber] = pageData;

        final pageJson = jsonEncode(pageData.toJson());
        await LocalDatabase.instance.cacheQuranPage(pageNumber, pageJson);
        _prefs?.setString('quran_page_$pageNumber', pageJson);

        return pageData;
      } else {
        throw QuranRepositoryException('استجابة غير صالحة من خادم المصحف (رمز: ${response.statusCode})');
      }
    } on DioException catch (dioErr) {
      if (dioErr.type == DioExceptionType.connectionTimeout ||
          dioErr.type == DioExceptionType.receiveTimeout ||
          dioErr.type == DioExceptionType.sendTimeout) {
        throw const QuranRepositoryException(
          'انتهت مهلة الاتصال بالخادم. يرجى التحقق من سرعة الإنترنت وإعادة المحاولة.',
        );
      } else if (dioErr.type == DioExceptionType.connectionError) {
        throw const QuranRepositoryException(
          'تعذر الاتصال بالإنترنت لتحميل الصفحة. تحقق من اتصالك واضغط إعادة المحاولة.',
        );
      }
      throw QuranRepositoryException('تعذر تحميل الصفحة $pageNumber (${dioErr.message ?? 'خطأ في الشبكة'})');
    } catch (e) {
      if (e is QuranRepositoryException) rethrow;
      throw QuranRepositoryException('حدث خطأ غير متوقع أثناء تحميل الصفحة: $e');
    }
  }

  /// Fetch Tafseer Al-Muyassar for a specific Ayah (`tafsir_cache` -> pre-bundled SQLite -> cache -> network)
  Future<String> getAyahTafseer(
    int surahNumber,
    int ayahNumberInSurah, {
    String sourceId = 'ar.muyassar',
  }) async {
    final key = '$sourceId:$surahNumber:$ayahNumberInSurah';
    final legacyKey = '$surahNumber:$ayahNumberInSurah';
    if (_tafseerCache.containsKey(key)) {
      return _tafseerCache[key]!;
    }

    // 1. Try persistent jood_quran.db tafsir_cache first
    final sqlCached = await DatabaseHelper.instance.getCachedTafsir(
      surahNumber,
      ayahNumberInSurah,
      sourceId: sourceId,
    );
    if (sqlCached != null && sqlCached.trim().isNotEmpty) {
      _tafseerCache[key] = sqlCached;
      return sqlCached;
    }

    // 2. Try pre-bundled quran.db SQLite (ar.muyassar)
    if (sourceId == 'ar.muyassar') {
      try {
        final db = await _ensureDatabase();
        if (db != null && db.isOpen) {
          final List<Map<String, dynamic>> res = await db.query(
            'ayahs',
            columns: ['tafseer'],
            where: 'surah_number = ? AND number_in_surah = ?',
            whereArgs: [surahNumber, ayahNumberInSurah],
            limit: 1,
          );
          if (res.isNotEmpty) {
            final tafseer = res.first['tafseer'] as String?;
            if (tafseer != null && tafseer.trim().isNotEmpty) {
              _tafseerCache[key] = tafseer;
              return tafseer;
            }
          }
        }
      } catch (_) {}
    }

    // 3. Check SharedPreferences & migrate into tafsir_cache
    await _ensurePrefs();
    final diskCached = _prefs?.getString('tafseer_$legacyKey');
    if (diskCached != null && diskCached.isNotEmpty) {
      _tafseerCache[key] = diskCached;
      await DatabaseHelper.instance.cacheTafsir(
        surahNumber: surahNumber,
        ayahNumber: ayahNumberInSurah,
        sourceId: sourceId,
        tafsirText: diskCached,
      );
      return diskCached;
    }

    // 4. Online fetch & store in tafsir_cache for instant offline reading
    try {
      final response = await _dio.get(
        'https://api.alquran.cloud/v1/ayah/$surahNumber:$ayahNumberInSurah/$sourceId',
      );

      if (response.statusCode == 200 && response.data != null) {
        final text = response.data['data']['text'] as String? ?? 'لا يوجد تفسير متاح حالياً.';
        _tafseerCache[key] = text;
        _prefs?.setString('tafseer_$legacyKey', text);
        await DatabaseHelper.instance.cacheTafsir(
          surahNumber: surahNumber,
          ayahNumber: ayahNumberInSurah,
          sourceId: sourceId,
          tafsirText: text,
        );
        return text;
      }
    } catch (_) {}

    return 'التفسير الميسر: يتطلب الاتصال بالإنترنت لتحميله، وسيتم حفظه محلياً تلقائياً بعد التحميل.';
  }

  /// Fast offline search for ayahs matching query using indexed `jood_quran.db`
  /// (`ayahs.text_clean`) with seamless fallback to bundled JSON & network.
  Future<List<Ayah>> searchQuran(String query) async {
    final cleanQuery = normalizeArabic(query);
    final expandedQuery = normalizeUthmaniExpanded(query);
    if (cleanQuery.length < 2) return [];

    // 1. Indexed SQLite search in jood_quran.db
    try {
      final dbResults = await DatabaseHelper.instance.searchAyahs(query);
      if (dbResults != null) {
        return dbResults;
      }
    } catch (_) {}

    final cleanSurahNames = await _ensureCleanSurahNames();

    // 2. Fallback: _allAyahsList from quran.db or bundled quran_uthmani.json
    if (_allAyahsList == null || _allAyahsList!.isEmpty) {
      try {
        final db = await _ensureDatabase();
        if (db != null && db.isOpen) {
          final rows = await db.query(
            'ayahs',
            columns: [
              'number',
              'number_in_surah',
              'surah_number',
              'surah_name',
              'page',
              'juz',
              'hizb_quarter',
              'sajda',
              'text',
              'tajweed',
            ],
            orderBy: 'number ASC',
          );
          if (rows.isNotEmpty) {
            _allAyahsList = rows.map((r) => _mapDbRowToAyah(r, cleanSurahNames)).toList();
          }
        }
      } catch (_) {}

      if (_allAyahsList == null || _allAyahsList!.isEmpty) {
        await _ensureBundledData();
      }
    }

    // 3. Search across all 6,236 sanitized ayahs (handles dagger Alif e.g. إبراهيم / الرحمن)
    if (_allAyahsList != null && _allAyahsList!.isEmpty == false) {
      final results = <Ayah>[];
      for (final ayah in _allAyahsList!) {
        final normPlain = normalizeArabic(ayah.text);
        final normExp = normalizeUthmaniExpanded(ayah.text);
        if (normPlain.contains(cleanQuery) ||
            normExp.contains(cleanQuery) ||
            normPlain.contains(expandedQuery) ||
            normExp.contains(expandedQuery)) {
          results.add(ayah);
          if (results.length >= 60) break;
        }
      }
      if (results.isNotEmpty) return results;
    }

    // 4. Online search fallback
    try {
      final response = await _dio.get(
        'https://api.alquran.cloud/v1/search/${Uri.encodeComponent(query)}/all/ar',
      );

      if (response.statusCode == 200 && response.data != null) {
        final matches = response.data['data']['matches'] as List<dynamic>? ?? [];
        return matches.map((m) => Ayah.fromJson(m as Map<String, dynamic>)).take(50).toList();
      }
    } catch (_) {}

    return [];
  }
}

final quranRepositoryProvider = Provider<QuranRepository>((ref) {
  return QuranRepository();
});
