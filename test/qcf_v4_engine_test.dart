import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:jood_flutter/core/services/audio_player_service.dart';
import 'package:jood_flutter/core/services/user_progress_service.dart';
import 'package:jood_flutter/features/mushaf/data/mushaf_lines_repository.dart';
import 'package:jood_flutter/features/mushaf/data/qcf_font_service.dart';
import 'package:jood_flutter/features/mushaf/data/qcf_lines_repository.dart';
import 'package:jood_flutter/features/mushaf/data/quran_repository.dart';
import 'package:jood_flutter/features/mushaf/domain/models/ayah.dart';
import 'package:jood_flutter/features/mushaf/presentation/mushaf_screen.dart';
import 'package:jood_flutter/features/mushaf/presentation/widgets/mushaf_wahy_widgets.dart';

class _StubQuranRepo extends QuranRepository {
  final MushafPageData _page;
  _StubQuranRepo(this._page);

  @override
  Future<MushafPageData> getPageData(int pageNumber) async => _page;
}

class _StubAudioNotifier extends StateNotifier<QuranAudioState>
    implements QuranAudioNotifier {
  _StubAudioNotifier() : super(const QuranAudioState());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubUserProgressNotifier extends StateNotifier<UserProgressState>
    implements UserProgressNotifier {
  _StubUserProgressNotifier()
      : super(UserProgressState(khatmaPlan: KhatmaPlan(startDate: DateTime(2026))));

  @override
  Future<void> recordPageRead(int page) async {}

  @override
  Future<void> rememberPage(int page) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLoadedQcfFontService extends QcfFontService {
  final Map<int, String> loadedFamilies;
  _FakeLoadedQcfFontService(this.loadedFamilies);

  @override
  String? getLoadedFamilySync(int pageNumber, QcfInkVariant variant) =>
      loadedFamilies[pageNumber] == null
          ? null
          : '${loadedFamilies[pageNumber]}_${variant.code}';

  @override
  Future<String?> ensurePageFont(
    int pageNumber,
    QcfInkVariant variant, {
    bool downloadIfMissing = true,
  }) async =>
      getLoadedFamilySync(pageNumber, variant);

  @override
  void prefetchNeighbors(int pageNumber, QcfInkVariant variant) {}
}

class _StubQcfLinesRepo extends QcfLinesRepository {
  final Map<int, List<QcfLineToken>> lines;
  _StubQcfLinesRepo(this.lines);

  @override
  Future<Map<int, List<QcfLineToken>>> getPageLines(
    int pageNumber, {
    bool allowRemoteFallback = false,
  }) async =>
      lines;
}

class _StubFallbackLinesRepo extends MushafLinesRepository {
  @override
  Future<Map<int, List<MushafLineToken>>> getPageLines(int pageNumber) async => {
        3: const [
          MushafLineToken(ayahKey: '58:1', wordIndex: 0, text: 'قَدْ'),
          MushafLineToken(ayahKey: '58:1', wordIndex: 1, text: 'سَمِعَ'),
          MushafLineToken(ayahKey: '58:1', wordIndex: -1, text: '1'),
        ],
      };
}

/// Builds a synthetic SFNT font byte buffer containing a valid CPAL table with 2 palettes
/// (`[0x00,0x00,0x00,0xFF]` for palette 0, `[0xFF,0xFF,0xFF,0xFF]` for palette 1).
Uint8List _buildSyntheticCpalFont() {
  final bytes = Uint8List(256);
  final bd = ByteData.sublistView(bytes);
  // numTables = 1 at offset 4
  bd.setUint32(0, 0x00010000, Endian.big);
  bd.setUint16(4, 1, Endian.big);
  // Table record at 12: 'CPAL' offset=64, length=48
  bd.setUint32(12, 0x4350414C, Endian.big);
  bd.setUint32(20, 64, Endian.big);
  bd.setUint32(24, 48, Endian.big);
  // CPAL header at 64: version=0, numEntries=2, numPalettes=2, numColorRecords=4, colorOffset=16
  bd.setUint16(64, 0, Endian.big);
  bd.setUint16(66, 2, Endian.big);
  bd.setUint16(68, 2, Endian.big);
  bd.setUint16(70, 4, Endian.big);
  bd.setUint32(72, 16, Endian.big);
  // palette start indices at 76: [0, 2]
  bd.setUint16(76, 0, Endian.big);
  bd.setUint16(78, 2, Endian.big);
  // Color records start at 64 + 16 = 80
  // Palette 0 (80..87): black BGRA
  for (int i = 0; i < 8; i++) {
    bytes[80 + i] = (i % 4 == 3) ? 0xFF : 0x00;
  }
  // Palette 1 (88..95): white BGRA
  for (int i = 0; i < 8; i++) {
    bytes[88 + i] = 0xFF;
  }
  return bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final surahLoader = FontLoader('SurahNames')
      ..addFont(rootBundle.load('assets/fonts/SurahNames.ttf'));
    await surahLoader.load();

    final hafsLoader = FontLoader('UthmanicHafs')
      ..addFont(rootBundle.load('assets/fonts/UthmanicHafs.ttf'))
      ..addFont(rootBundle.load('assets/fonts/UthmanicHafs-Bold.ttf'));
    await hafsLoader.load();
  });

  test('QcfLinesRepository loads bundled qcf_v4_lines.json.gz across key Madinah pages', () async {
    final repo = QcfLinesRepository();
    for (final pageNum in [1, 2, 3, 542, 604]) {
      final lines = await repo.getPageLines(pageNum);
      expect(lines, isNotEmpty, reason: 'Page $pageNum QCF lines must not be empty');
      final allTokens = lines.values.expand((e) => e).toList();
      expect(allTokens.any((t) => t.isEndMarker), isTrue);
      expect(allTokens.every((t) => t.codeV2.isNotEmpty), isTrue);
    }

    final p542 = await repo.getPageLines(542);
    expect(p542[3]?.first.ayahKey, '58:1');
    expect(p542[3]?.first.codeV2, '\uFC41');
  });

  test('qcfSurahNameGlyph maps Surah 1..114 to SurahNames BCD codepoints', () {
    expect(qcfSurahNameGlyph(1), '\uE000\uE001');
    expect(qcfSurahNameGlyph(58), '\uE000\uE058');
    expect(qcfSurahNameGlyph(114), '\uE000\uE114');
  });

  test('QcfFontService.patchCpalPalette swaps target palette cleanly into Palette 0', () {
    final orig = _buildSyntheticCpalFont();
    final patched = QcfFontService.patchCpalPalette(orig, 1);

    // Original buffer remains unmodified
    expect(orig[80], 0x00);
    // Patched buffer copies Palette 1 white BGRA into Palette 0 without corrupting header
    for (int i = 0; i < 8; i++) {
      expect(patched[80 + i], 0xFF);
    }
  });

  test('QcfFontService manages local disk cache counts and safe offline missing behavior', () async {
    final tmpDir = await Directory.systemTemp.createTemp('qcf_cache_test_');
    addTearDown(() async {
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });

    final service = QcfFontService(cacheDirResolver: () async => tmpDir);
    expect(await service.isPageCached(542), isFalse);
    expect(await service.countCachedPages(), 0);

    // Write valid-sized (>8KB) fake cached font
    final dummyFont = File(p.join(tmpDir.path, 'p542.ttf'));
    await dummyFont.writeAsBytes(Uint8List(10240));

    expect(await service.isPageCached(542), isTrue);
    expect(await service.countCachedPages(), 1);
    expect(
      await service.ensurePageFont(100, QcfInkVariant.lightTajweed, downloadIfMissing: false),
      isNull,
    );

    await service.clearCache();
    expect(await service.countCachedPages(), 0);
  });

  testWidgets('MushafScreen renders QCF V4 glyphs & SurahNames banner when QCF font is loaded', (tester) async {
    SharedPreferences.setMockInitialValues({
      'setting_tajweed_colors': true,
      'mushaf_paper_theme_v1': MushafPaperTheme.warmPaper.name,
    });

    final sampleP542 = MushafPageData(
      pageNumber: 542,
      primarySurahName: 'المجادلة',
      juzNumber: 28,
      ayahs: [
        const Ayah(
          number: 5105,
          numberInSurah: 1,
          text: 'قَدْ سَمِعَ ٱللَّهُ',
          surahNumber: 58,
          surahName: 'المجادلة',
          juz: 28,
          page: 542,
          hizbQuarter: 217,
        ),
      ],
    );

    final qcfTokens = <int, List<QcfLineToken>>{
      3: const [
        QcfLineToken(ayahKey: '58:1', wordIndex: 0, codeV2: '\uFC41'),
        QcfLineToken(ayahKey: '58:1', wordIndex: 1, codeV2: '\uFC42'),
        QcfLineToken(ayahKey: '58:1', wordIndex: -1, codeV2: '\uFC43'),
      ],
      4: const [
        QcfLineToken(ayahKey: '58:1', wordIndex: 2, codeV2: '\uFC44'),
        QcfLineToken(ayahKey: '58:1', wordIndex: 3, codeV2: '\uFC45'),
        QcfLineToken(ayahKey: '58:1', wordIndex: 4, codeV2: '\uFC46'),
        QcfLineToken(ayahKey: '58:1', wordIndex: 5, codeV2: '\uFC47'),
        QcfLineToken(ayahKey: '58:1', wordIndex: 6, codeV2: '\uFC48'),
        QcfLineToken(ayahKey: '58:1', wordIndex: 7, codeV2: '\uFC49'),
        QcfLineToken(ayahKey: '58:1', wordIndex: 8, codeV2: '\uFC4A'),
      ],
    };

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          quranRepositoryProvider.overrideWithValue(_StubQuranRepo(sampleP542)),
          mushafLinesRepositoryProvider.overrideWithValue(_StubFallbackLinesRepo()),
          qcfLinesRepositoryProvider.overrideWithValue(_StubQcfLinesRepo(qcfTokens)),
          qcfFontServiceProvider.overrideWithValue(
            _FakeLoadedQcfFontService({542: 'QcfTest542', 1: 'QcfTest1'}),
          ),
          quranAudioProvider.overrideWith((ref) => _StubAudioNotifier()),
          userProgressProvider.overrideWith((ref) => _StubUserProgressNotifier()),
        ],
        child: const MaterialApp(
          home: MushafScreen(initialPage: 542, hasExplicitPage: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify SurahNames calligraphy order: "سورة" on RTL right, "المجادلة" on RTL left
    final prefixFinder = find.text(qcfSurahWordPrefixGlyph);
    final surahTitleFinder = find.text(qcfSurahTitleOnlyGlyph(58));
    expect(prefixFinder, findsOneWidget);
    expect(surahTitleFinder, findsOneWidget);
    final prefixRect = tester.getRect(prefixFinder);
    final titleRect = tester.getRect(surahTitleFinder);
    expect(prefixRect.left, greaterThanOrEqualTo(titleRect.right));

    // Verify QCF V4 Basmalah & full-width edge-to-edge line stretch (>= 370px on 390px phone)
    expect(find.text('\uFC41 \uFC42 \uFC43 \uFC44'), findsOneWidget);
    final rightMostWordRect = tester.getRect(find.text('\uFC44'));
    final leftMostWordRect = tester.getRect(find.text('\uFC4A'));
    expect(rightMostWordRect.right - leftMostWordRect.left, greaterThanOrEqualTo(370.0));

    final qcfTokenText = tester.widget<Text>(find.text('\uFC41'));
    expect(qcfTokenText.style?.fontFamily, 'QcfTest542_lt');

    // No vertical scroll inside the 15-line Madinah viewport
    expect(find.byType(SingleChildScrollView), findsNothing);

    // Verify clean separation of Single Tap (immersive toggle, NO ayah selection) vs Long Press (selects ayah)
    final element = tester.element(find.byType(MushafScreen));
    final container = ProviderScope.containerOf(element);
    expect(container.read(mushafSelectedAyahProvider), isNull);
    final initialFullscreen = container.read(mushafFullscreenProvider);

    await tester.tap(find.text('\uFC41'));
    await tester.pumpAndSettle();
    expect(container.read(mushafSelectedAyahProvider), isNull,
        reason: 'Single tap must only toggle bars without selecting an ayah');
    expect(container.read(mushafFullscreenProvider), !initialFullscreen);

    // Long press on ayah selects it cleanly
    await tester.longPress(find.text('\uFC41'));
    await tester.pumpAndSettle();
    expect(container.read(mushafSelectedAyahProvider)?.ayah.surahNumber, 58);
    expect(container.read(mushafSelectedAyahProvider)?.ayah.numberInSurah, 1);

    // Tapping page again clears the ayah selection
    await tester.tap(find.text('\uFC44'));
    await tester.pumpAndSettle();
    expect(container.read(mushafSelectedAyahProvider), isNull);

    expect(tester.takeException(), isNull);
  });
}
