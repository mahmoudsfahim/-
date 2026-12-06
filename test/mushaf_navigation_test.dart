import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jood_flutter/core/data/quran_data_provider.dart';
import 'package:jood_flutter/features/mushaf/data/quran_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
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

  test('Mushaf offline navigation: Pages 1, 2, 604 load completely with real ayahs', () async {
    final container = ProviderContainer();
    final repo = container.read(quranRepositoryProvider);
    final quranNotifier = container.read(quranDataProvider.notifier);
    await quranNotifier.loadAll();

    // 1. Verify 114 surahs and 30 juz are available in provider
    final state = container.read(quranDataProvider);
    expect(state.isLoaded, isTrue);
    expect(state.surahs.length, 114);
    expect(state.juzList.length, 30);

    // 2. Test Page 1 (Al-Fatihah)
    final page1 = await repo.getPageData(1);
    expect(page1.ayahs.length, 7);
    expect(page1.primarySurahName, 'الفاتحة');
    expect(page1.ayahs.first.text, contains('بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ'));

    // 3. Test Page 2 (Al-Baqarah start)
    final page2 = await repo.getPageData(2);
    expect(page2.ayahs.length, 5);
    expect(page2.primarySurahName, 'البقرة');
    expect(page2.ayahs.first.text, contains('الٓمٓ'));

    // 4. Test Page 604 (An-Nas end of Quran)
    final page604 = await repo.getPageData(604);
    expect(page604.ayahs.isNotEmpty, isTrue);
    final lastAyah = page604.ayahs.last;
    expect(lastAyah.surahNumber, 114);
    expect(lastAyah.numberInSurah, 6);
    expect(lastAyah.text, contains('مِنَ ٱلْجِنَّةِ وَٱلنَّاسِ'));

    // 5. Test Practice Studio Ayah Retrieval for any Ayah across Quran
    // e.g. Ayah 1 of Al-Fatihah
    final fatihah1 = await repo.getAyah(1, 1);
    expect(fatihah1, isNotNull);
    expect(fatihah1!.surahNumber, 1);
    expect(fatihah1.numberInSurah, 1);

    // Ayah 255 of Al-Baqarah (Ayat Al-Kursi)
    final kursi = await repo.getAyah(2, 255);
    expect(kursi, isNotNull);
    expect(kursi!.surahNumber, 2);
    expect(kursi.numberInSurah, 255);
    expect(kursi.text, contains('ٱللَّهُ لَآ إِلَٰهَ إِلَّا هُوَ ٱلْحَىُّ ٱلْقَيُّومُ'));

    // Ayah 1 of An-Nas
    final nas1 = await repo.getAyah(114, 1);
    expect(nas1, isNotNull);
    expect(nas1!.surahNumber, 114);
    expect(nas1.numberInSurah, 1);
    expect(nas1.text, contains('قُلْ أَعُوذُ بِرَبِّ ٱلنَّاسِ'));
  });
}
