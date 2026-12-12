import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:jood_flutter/core/data/database_helper.dart';
import 'package:jood_flutter/core/data/quran_data_provider.dart';
import 'package:jood_flutter/features/mushaf/data/quran_repository.dart';
import 'package:jood_flutter/features/mushaf/domain/models/ayah.dart';
import 'package:jood_flutter/features/mushaf/presentation/widgets/mushaf_search_dialog.dart';

class _StubSearchRepo extends QuranRepository {
  @override
  Future<List<Ayah>> searchQuran(String query) async => [
        const Ayah(
          number: 5105,
          numberInSurah: 1,
          text: 'قَدْ سَمِعَ ٱللَّهُ قَوْلَ ٱلَّتِى تُجَٰدِلُكَ فِى زَوْجِهَا',
          surahNumber: 58,
          surahName: 'المجادلة',
          juz: 28,
          page: 542,
          hizbQuarter: 217,
        ),
      ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory tempDir;
  late DatabaseHelper dbHelper;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('jood_quran_db_test_');
    dbHelper = DatabaseHelper.forTesting(
      dbPathResolver: () async => p.join(tempDir.path, DatabaseHelper.dbFileName),
      factory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    await dbHelper.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('DatabaseHelper creates all 4 tables and search index in jood_quran.db', () async {
    final db = await dbHelper.database;
    expect(db, isNotNull);

    final tables = (await db!.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    ))
        .map((r) => r['name'] as String)
        .toSet();
    expect(tables, containsAll(['ayahs', 'bookmarks', 'ayah_notes', 'tafsir_cache']));

    final indexes = (await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index'",
    ))
        .map((r) => r['name'] as String)
        .toSet();
    expect(indexes, contains('idx_ayahs_text_clean'));
  });

  test('DatabaseHelper batch-seeds all 6,236 ayahs once and searches normalized Arabic cleanly', () async {
    await dbHelper.ensureSeeded();
    final db = await dbHelper.database;
    final total = Sqflite.firstIntValue(
      await db!.rawQuery('SELECT COUNT(*) FROM ayahs'),
    );
    expect(total, 6236);

    // Calling ensureSeeded again is a no-op
    await dbHelper.ensureSeeded();
    final totalAfter = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM ayahs'),
    );
    expect(totalAfter, 6236);

    // Normalized searches across Uthmani spellings & diacritics
    final kitabMatches = await dbHelper.searchAyahs('الكتاب');
    expect(kitabMatches, isNotNull);
    expect(
      kitabMatches!.any((a) => a.surahNumber == 2 && a.numberInSurah == 2 && a.page == 2),
      isTrue,
    );

    final rahmanMatches = await dbHelper.searchAyahs('الرحمن');
    expect(
      rahmanMatches!.any((a) => a.surahNumber == 1 && a.numberInSurah == 1 && a.page == 1),
      isTrue,
    );

    final ibrahimMatches = await dbHelper.searchAyahs('إبراهيم');
    expect(ibrahimMatches, isNotEmpty);

    final qadSamiaMatches = await dbHelper.searchAyahs('قَدْ سَمِعَ');
    expect(
      qadSamiaMatches!.any(
        (a) => a.surahNumber == 58 && a.numberInSurah == 1 && a.page == 542 && a.surahName == 'المجادلة',
      ),
      isTrue,
    );
  });

  test('DatabaseHelper migrates SharedPreferences & legacy bookmarks cleanly', () async {
    SharedPreferences.setMockInitialValues({
      'jood_bookmarks': [
        jsonEncode({
          'id': 'bm_1',
          'surahNumber': 58,
          'surahName': 'المجادلة',
          'ayahNumber': 1,
          'pageNumber': 542,
          'ayahText': 'قد سمع الله',
          'label': 'مراجعة الجزء 28',
          'createdAt': '2026-12-01T10:00:00.000',
        }),
      ],
    });
    final prefs = await SharedPreferences.getInstance();

    await dbHelper.migrateLegacyBookmarks(
      prefs: prefs,
      legacyDbBookmarks: [
        {
          'surah_number': 2,
          'ayah_number': 255,
          'page_number': 42,
          'label': 'آية الكرسي',
          'created_at': '2026-11-28T09:00:00.000',
        },
      ],
    );

    final migrated = await dbHelper.getBookmarks();
    expect(migrated.length, 2);
    expect(migrated.any((b) => b['surah_number'] == 58 && b['page_number'] == 542), isTrue);
    expect(migrated.any((b) => b['surah_number'] == 2 && b['ayah_number'] == 255 && b['page_number'] == 42), isTrue);

    await dbHelper.upsertBookmark(
      surahNumber: 112,
      ayahNumber: 1,
      pageNumber: 604,
      label: 'الإخلاص',
    );
    expect((await dbHelper.getBookmarks()).length, 3);

    await dbHelper.deleteBookmark(surahNumber: 112, ayahNumber: 1);
    expect((await dbHelper.getBookmarks()).length, 2);
  });

  test('DatabaseHelper persists ayah_notes and tafsir_cache cleanly offline', () async {
    await dbHelper.saveAyahNote(
      surahNumber: 58,
      ayahNumber: 1,
      noteText: 'انتبه لمدّ تَحَاوُرَكُمَآ وتفخيم الراء',
    );
    final note = await dbHelper.getAyahNote(58, 1);
    expect(note?['note_text'], 'انتبه لمدّ تَحَاوُرَكُمَآ وتفخيم الراء');

    // Empty note deletes row cleanly
    await dbHelper.saveAyahNote(surahNumber: 58, ayahNumber: 1, noteText: '   ');
    expect(await dbHelper.getAyahNote(58, 1), isNull);

    await dbHelper.cacheTafsir(
      surahNumber: 1,
      ayahNumber: 1,
      sourceId: 'ar.muyassar',
      tafsirText: 'تفسير البسملة',
    );
    await dbHelper.cacheTafsir(
      surahNumber: 1,
      ayahNumber: 1,
      sourceId: 'ar.jalalayn',
      tafsirText: 'تفسير الجلالين للبسملة',
    );
    expect(await dbHelper.getCachedTafsir(1, 1, sourceId: 'ar.muyassar'), 'تفسير البسملة');
    expect(await dbHelper.getCachedTafsir(1, 1, sourceId: 'ar.jalalayn'), 'تفسير الجلالين للبسملة');
  });

  testWidgets('MushafSearchDialog jumps directly to exact Mushaf page on tap', (tester) async {
    int? selectedPage;
    int? selectedSurah;
    int? selectedAyah;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          quranRepositoryProvider.overrideWithValue(_StubSearchRepo()),
          quranDataProvider.overrideWith((ref) => QuranDataNotifier()),
        ],
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: MushafSearchDialog(
                onSelectResult: (page, surah, ayah) {
                  selectedPage = page;
                  selectedSurah = surah;
                  selectedAyah = ayah;
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'سمع');
    await tester.pumpAndSettle();

    expect(find.text('صـ 542'), findsOneWidget);
    await tester.tap(find.text('صـ 542'));
    await tester.pumpAndSettle();

    expect(selectedPage, 542);
    expect(selectedSurah, 58);
    expect(selectedAyah, 1);
  });
}
