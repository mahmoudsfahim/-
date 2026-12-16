import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:jood_flutter/core/data/database_helper.dart';
import 'package:jood_flutter/core/data/local_database.dart';
import 'package:jood_flutter/core/services/user_progress_service.dart';
import 'package:jood_flutter/core/services/audio_download_service.dart';
import 'package:jood_flutter/core/services/daily_verse_service.dart';
import 'package:jood_flutter/features/audio/domain/models/reciter.dart';
import 'package:jood_flutter/features/practice/services/recitation_evaluator.dart';

class _Downloader extends Fake implements Dio {
  final calls = <String>[];
  bool broken = true;
  @override
  Future<Response> download(
    String urlPath,
    dynamic savePath, {
    ProgressCallback? onReceiveProgress,
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
    bool deleteOnError = true,
    FileAccessMode fileAccessMode = FileAccessMode.write,
    String lengthHeader = Headers.contentLengthHeader,
    Object? data,
    Options? options,
  }) async {
    calls.add(urlPath);
    final file = File(savePath as String);
    if (broken && urlPath.endsWith('002.mp3')) {
      await file.writeAsString('<html>' * 120);
    } else {
      await file.writeAsBytes([73, 68, 51, ...List.filled(900, 0)]);
    }
    return Response(
      requestOptions: RequestOptions(path: urlPath),
      statusCode: 200,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('jood_tests_');
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await databaseFactory.setDatabasesPath(temp.path);
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.ensureSeeded();
  });
  tearDownAll(() async {
    await DatabaseHelper.instance.close();
    await (await LocalDatabase.instance.database).close();
    await temp.delete(recursive: true);
  });
  Future<UserProgressNotifier> start() async {
    final n = UserProgressNotifier();
    addTearDown(n.dispose);
    await n.ready;
    return n;
  }

  setUp(() async {
    await LocalDatabase.instance.clearAll();
    await DatabaseHelper.instance.clearBookmarks();
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'v1 bookmarks retain their labels and can accept colors after upgrade',
    () async {
      final path = '${temp.path}/previous.db';
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE bookmarks(id INTEGER PRIMARY KEY, surah_number INTEGER, ayah_number INTEGER, page_number INTEGER, label TEXT, created_at TEXT)',
            );
            await db.execute(
              "INSERT INTO bookmarks VALUES(1,1,2,1,'قديم','2025-05-01')",
            );
          },
        ),
      );
      await old.close();
      final upgraded = DatabaseHelper.forTesting(
        dbPathResolver: () async => path,
        factory: databaseFactoryFfi,
      );
      addTearDown(upgraded.close);
      final record = (await upgraded.getBookmarks()).single;
      expect(record['label'], 'قديم');
      expect(record.containsKey('color_hex'), isTrue);
    },
  );
  test('legacy bookmark does not return after last deletion', () async {
    final legacy = BookmarkItem(
      id: 'old',
      surahNumber: 1,
      ayahNumber: 1,
      surahName: 'الفاتحة',
      pageNumber: 1,
      ayahText: 'test',
      colorHex: '#AABBCC',
      createdAt: DateTime(2025),
    );
    await (await LocalDatabase.instance.database).insert(
      'bookmarks',
      legacy.toDb(),
    );
    final a = await start();
    expect(a.state.bookmarks.single.colorHex, '#AABBCC');
    await a.removeBookmark(a.state.bookmarks.single.id);
    expect((await start()).state.bookmarks, isEmpty);
  });
  test('new bookmark persists and can be toggled after reloading', () async {
    Future<void> toggle(UserProgressNotifier a) => a.toggleBookmark(
      surahNumber: 1,
      surahName: 'الفاتحة',
      ayahNumber: 1,
      pageNumber: 1,
      ayahText: 'test',
      label: 'قراءة',
      colorHex: '#AB1234',
    );
    await toggle(await start());
    final b = await start();
    expect(b.state.bookmarks.single.colorHex, '#AB1234');
    expect(b.state.bookmarks.single.ayahText, isNotEmpty);
    await toggle(b);
    expect((await start()).state.bookmarks, isEmpty);
  });
  test('parallel page writes during hydration preserve unique pages', () async {
    final a = UserProgressNotifier();
    addTearDown(a.dispose);
    await Future.wait([1, 2, 3, 2, 3].map(a.recordPageRead));
    final b = await start();
    expect(b.state.readPages, {1, 2, 3});
    expect(b.state.todayPagesCount, 3);
    expect(b.state.lastReadPage, 3);
    expect(b.state.khatmaPlan.completedPages, 3);
  });
  test('failure midway leaves no partial reading log', () async {
    final n = await start();
    final db = await LocalDatabase.instance.database;
    await db.execute(
      "CREATE TRIGGER fail_plan BEFORE UPDATE OF completed_pages ON khatma_plans BEGIN SELECT RAISE(ABORT, 'test'); END",
    );
    try {
      await expectLater(
        n.recordPageRead(50),
        throwsA(isA<DatabaseException>()),
      );
      expect(n.state.readPages, isEmpty);
      expect(await db.query('daily_reading_log'), isEmpty);
      expect((await start()).state.readPages, isEmpty);
    } finally {
      await db.execute('DROP TRIGGER fail_plan');
    }
    await n.recordPageRead(51);
    expect(n.state.readPages, {51});
  });

  test('navigation alone counts no pages', () async {
    final a = await start();
    await a.rememberPage(250);
    final b = await start();
    expect(b.state.lastReadPage, 250);
    expect(b.state.readPages, isEmpty);
    expect(b.state.todayPagesCount, 0);
  });
  test('reset restores the same plan before and after reload', () async {
    final a = await start();
    await a.updateKhatmaPlan(
      name: 'خطة',
      dailyGoal: 12,
      targetDate: DateTime(2030),
    );
    await a.clearAllData();
    final b = await start();
    expect(b.state.khatmaPlan.dailyGoal, 4);
    expect(b.state.khatmaPlan.name, a.state.khatmaPlan.name);
    expect(b.state.khatmaPlan.targetDate, isNull);
  });
  test(
    'partial download rejects html and retries only missing audio',
    () async {
      final client = _Downloader();
      final service = AudioDownloadService(
        dio: client,
        documents: () async => temp,
      );
      const reciter = Reciter(
        id: 'test',
        name: 'test',
        riwayah: '',
        style: '',
        audioIdentifier: '',
        sourceName: '',
        bio: '',
      );
      Future<DownloadProgress> run() => service
          .downloadSurah(reciter: reciter, surahNumber: 1, totalAyahs: 2)
          .last;
      final d = await run();
      expect(d.progress, 0.5);
      expect(d.complete, isFalse);
      expect(d.error, isNotNull);
      expect(await service.isSurahDownloaded('test', 1, 2), isFalse);
      expect(await service.getLocalAyahAudioFile('test', 1, 2), isNull);
      client.broken = false;
      client.calls.clear();
      expect((await run()).complete, isTrue);
      expect(client.calls.single, endsWith('002.mp3'));
      expect(await service.isSurahDownloaded('test', 1, 2), isTrue);
      expect(
        temp.listSync(recursive: true).where((e) => e.path.endsWith('.part')),
        isEmpty,
      );
    },
  );
  test('prefetch budget never blocks an explicit offline download', () async {
    final client = _Downloader()..broken = false;
    final service = AudioDownloadService(
      dio: client,
      documents: () async => temp,
      cacheLimitBytes: 950,
    );
    const reciter = Reciter(
      id: 'cache',
      name: 'test',
      riwayah: '',
      style: '',
      audioIdentifier: '',
      sourceName: '',
      bio: '',
    );
    expect(
      await service.cacheAyahAudioOnTheFly('cache', 1, 1, 'one'),
      isNotNull,
    );
    expect(await service.cacheAyahAudioOnTheFly('cache', 1, 2, 'two'), isNull);
    expect(await service.isSurahDownloaded('cache', 1, 1), isFalse);
    final result = await service
        .downloadSurah(reciter: reciter, surahNumber: 1, totalAyahs: 2)
        .last;
    expect(result.complete, isTrue);
    await service.deleteSurahAudio('cache', 1);
    expect(await service.getLocalAyahAudioFile('cache', 1, 1), isNull);
  });

  test('no reciter silently falls back to Husary', () async {
    final reciters =
        jsonDecode(await File('assets/data/reciters.json').readAsString())
            as List;
    for (final data in reciters) {
      final r = Reciter.fromJson(data);
      final candidates = r.getCandidateAudioUrls(1, 1, globalAyahNumber: 1);
      if (r.id != 'husary') {
        expect(candidates.any((c) => c.contains('/ar.husary/')), isFalse);
      }
      if (r.id == 'ghamadi' || r.id == 'shuraym') {
        expect(candidates.length, greaterThan(1));
      }
    }
  });
  test('local transcript never generates acoustic scores', () {
    for (final text in ['قل هو الله احد', 'قل هو احد', '']) {
      final r = RecitationEvaluator.evaluate(
        surahNumber: 112,
        ayahNumber: 1,
        canonicalAyahText: 'قُلْ هُوَ اللَّهُ أَحَدٌ',
        spokenTranscript: text,
      );
      expect(r.tajweedScore, isNull);
      expect(r.pronunciationScore, isNull);
      expect(r.totalScore, r.memorizationScore);
      expect(r.canSave, text.isNotEmpty);
    }
  });
  test('every daily verse points to its actual page', () async {
    for (final v in DailyVerseService.verses) {
      final a = await DatabaseHelper.instance.getAyah(
        v.surahNumber,
        v.ayahNumber,
      );
      expect(a!.page, v.pageNumber, reason: v.surahName);
    }
  });
}
