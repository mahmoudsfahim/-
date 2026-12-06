import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jood_flutter/core/data/quran_data_provider.dart';
import 'package:jood_flutter/features/mushaf/data/quran_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    // Intercept rootBundle to read test files from disk
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (ByteData? message) async {
      final key = utf8.decode(message!.buffer.asUint8List());
      final file = File(key);
      if (file.existsSync()) {
        final bytes = file.readAsBytesSync();
        return ByteData.view(bytes.buffer);
      }
      return null;
    });
  });

  test('QuranRepository loads pages 1, 2, and 604 offline from bundled JSON', () async {
    final repo = QuranRepository();

    // Page 1: Al-Fatihah
    final page1 = await repo.getPageData(1);
    expect(page1.pageNumber, 1);
    expect(page1.ayahs.isNotEmpty, isTrue);
    expect(page1.ayahs.first.surahNumber, 1);
    expect(page1.primarySurahName, contains('الفاتحة'));

    // Page 2: Al-Baqarah start
    final page2 = await repo.getPageData(2);
    expect(page2.pageNumber, 2);
    expect(page2.ayahs.isNotEmpty, isTrue);
    expect(page2.ayahs.first.surahNumber, 2);
    expect(page2.primarySurahName, contains('البقرة'));

    // Page 604: Al-Ikhlas, Al-Falaq, An-Nas
    final page604 = await repo.getPageData(604);
    expect(page604.pageNumber, 604);
    expect(page604.ayahs.isNotEmpty, isTrue);
    expect(page604.ayahs.last.surahNumber, 114);

    // Get specific ayahs
    final fatihah1 = await repo.getAyah(1, 1);
    expect(fatihah1, isNotNull);
    expect(fatihah1!.text, contains('بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ'));

    final baqarah255 = await repo.getAyah(2, 255);
    expect(baqarah255, isNotNull);
    expect(baqarah255!.numberInSurah, 255);
    expect(baqarah255.page, 42); // Ayat Al-Kursi is on page 42

    final nas6 = await repo.getAyah(114, 6);
    expect(nas6, isNotNull);
    expect(nas6!.page, 604);

    // Search Quran
    final results = await repo.searchQuran('الرحمن');
    expect(results.isNotEmpty, isTrue);
  });

  test('QuranDataNotifier loads 114 surahs and 30 juz and tajweed rules without error', () async {
    final notifier = QuranDataNotifier();
    await notifier.loadAll();

    expect(notifier.state.isLoaded, isTrue);
    expect(notifier.state.errorMessage, isNull);
    expect(notifier.state.surahs.length, 114);
    expect(notifier.state.juzList.length, 30);
    expect(notifier.state.tajweedRules.length, 25);

    // Test first and last surah
    final s1 = notifier.getSurahByNumber(1);
    expect(s1, isNotNull);
    expect(s1!.name, 'الفاتحة');

    final s114 = notifier.getSurahByNumber(114);
    expect(s114, isNotNull);
    expect(s114!.name, 'الناس');
  });
}
