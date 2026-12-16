import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:jood_flutter/core/data/quran_data_provider.dart';
import 'package:jood_flutter/core/services/audio_player_service.dart';
import 'package:jood_flutter/core/services/user_progress_service.dart';
import 'package:jood_flutter/core/theme/app_theme.dart';
import 'package:jood_flutter/features/mushaf/data/mushaf_lines_repository.dart';
import 'package:jood_flutter/features/mushaf/data/quran_repository.dart';
import 'package:jood_flutter/features/mushaf/domain/models/ayah.dart';
import 'package:jood_flutter/features/mushaf/presentation/mushaf_screen.dart';
import 'package:jood_flutter/features/mushaf/presentation/widgets/mushaf_wahy_widgets.dart';
import 'package:jood_flutter/features/settings/presentation/settings_screen.dart';

class _FakeAudioNotifier extends StateNotifier<QuranAudioState>
    implements QuranAudioNotifier {
  _FakeAudioNotifier() : super(const QuranAudioState());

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

class _StubQuranRepository extends QuranRepository {
  final MushafPageData page3Data;

  _StubQuranRepository(this.page3Data);

  @override
  Future<MushafPageData> getPageData(int pageNumber) async => page3Data;
}

class _StubMushafLinesRepository extends MushafLinesRepository {
  final Map<int, List<MushafLineToken>> pageLines;

  _StubMushafLinesRepository(this.pageLines);

  @override
  Future<Map<int, List<MushafLineToken>>> getPageLines(int pageNumber) async =>
      pageLines;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final loader = FontLoader('UthmanicHafs')
      ..addFont(rootBundle.load('assets/fonts/UthmanicHafs.ttf'))
      ..addFont(rootBundle.load('assets/fonts/UthmanicHafs-Bold.ttf'));
    await loader.load();

    final surahLoader = FontLoader('SurahNames')
      ..addFont(rootBundle.load('assets/fonts/SurahNames.ttf'));
    await surahLoader.load();
  });

  final samplePage3 = MushafPageData(
    pageNumber: 3,
    primarySurahName: 'البقرة',
    juzNumber: 1,
    ayahs: List.generate(
      11,
      (idx) => Ayah(
        number: 13 + idx,
        numberInSurah: 6 + idx,
        text: 'إِنَّ ٱلَّذِينَ كَفَرُوا۠ سَوَآءٌ عَلَيْهِمْ',
        tajweed: '[g[إِنَّ] ٱلَّذِينَ كَفَرُوا۠ [o[سَوَآءٌ] عَلَيْهِمْ',
        surahNumber: 2,
        surahName: 'البقرة',
        page: 3,
        juz: 1,
        hizbQuarter: 1,
      ),
    ),
  );

  // Authentic 15-line layout structure for Page 3
  final samplePage3Lines = <int, List<MushafLineToken>>{
    for (int ln = 1; ln <= 15; ln++)
      ln: [
        const MushafLineToken(ayahKey: '2:6', wordIndex: 0, text: 'إِنَّ'),
        const MushafLineToken(ayahKey: '2:6', wordIndex: 1, text: 'ٱلَّذِينَ'),
        const MushafLineToken(ayahKey: '2:6', wordIndex: 2, text: 'كَفَرُوا۠'),
        const MushafLineToken(ayahKey: '2:6', wordIndex: 3, text: 'سَوَآءٌ'),
        const MushafLineToken(ayahKey: '2:6', wordIndex: 4, text: 'عَلَيْهِمْ'),
        if (ln == 15)
          const MushafLineToken(ayahKey: '2:6', wordIndex: -1, text: '٦'),
      ],
  };

  test('toArabicIndicDigits converts ASCII digits cleanly', () {
    expect(toArabicIndicDigits(1), '١');
    expect(toArabicIndicDigits(77), '٧٧');
    expect(toArabicIndicDigits(286), '٢٨٦');
    expect(toArabicIndicDigits('١٤'), '١٤');
  });

  testWidgets('MadinahAyahMedallion renders 1-3 digit Arabic-Indic badges without overflow',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              MadinahAyahMedallion(
                numberText: '1',
                baseFontSize: 22,
                ornamentColor: Color(0xFFB58E43),
                textColor: Color(0xFF114232),
              ),
              MadinahAyahMedallion(
                numberText: '286',
                baseFontSize: 22,
                ornamentColor: Color(0xFFB58E43),
                textColor: Color(0xFF114232),
                isHighlighted: true,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('١'), findsOneWidget);
    expect(find.text('٢٨٦'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'MushafScreen renders classic 15-line Madinah layout with Juz right / Surah left, UthmanicHafs, and Ink Mode toggle on phone & tablet',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final seededData = QuranDataNotifier.seeded(
      const QuranDataState(isLoaded: true),
    );

    Future<void> pumpMushafAtSize(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quranDataProvider.overrideWith((_) => seededData),
            quranRepositoryProvider.overrideWithValue(_StubQuranRepository(samplePage3)),
            mushafLinesRepositoryProvider
                .overrideWithValue(_StubMushafLinesRepository(samplePage3Lines)),
            userProgressProvider.overrideWith((_) => _StubUserProgressNotifier()),
            quranAudioProvider.overrideWith((_) => _FakeAudioNotifier()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: MushafScreen(
                initialPage: 3,
                hasExplicitPage: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 300));
    }

    addTearDown(tester.view.reset);

    // 1. Standard Phone (390x844)
    await pumpMushafAtSize(const Size(390, 844));

    // Header: Juz/Hizb on RTL right, Surah name on RTL left
    final juzFinder = find.text('الجزء 1 • الحزب 1');
    final surahFinder = find.text('سورة البقرة');
    expect(juzFinder, findsOneWidget);
    expect(surahFinder, findsOneWidget);

    final juzRect = tester.getRect(juzFinder);
    final surahRect = tester.getRect(surahFinder);
    expect(juzRect.left, greaterThanOrEqualTo(surahRect.right));

    // Centered bottom page number in Arabic-Indic digits
    expect(find.text('٣'), findsOneWidget);

    // Non-scrolling 15-line Madinah layout
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(find.byType(MadinahAyahMedallion), findsWidgets);

    // Verify Quran words render with official bold UthmanicHafs, pure black ink & >= 1.62 height
    final richTexts = tester.widgetList<RichText>(find.byType(RichText)).toList();
    final quranRichText = richTexts.firstWhere(
      (rt) => rt.text.toPlainText().contains('كَفَرُوا'),
    );
    TextStyle? leafStyle;
    (quranRichText.text as TextSpan).visitChildren((child) {
      if (child is TextSpan &&
          (child.text?.contains('كَفَرُوا') ?? false) &&
          child.style != null) {
        leafStyle = child.style;
        return false;
      }
      return true;
    });
    expect(leafStyle?.fontFamily, 'UthmanicHafs');
    expect(leafStyle?.fontWeight, FontWeight.bold);
    expect(leafStyle?.color, Colors.black);
    expect(leafStyle?.height, inInclusiveRange(1.62, 1.72));
    expect(leafStyle?.fontSize, inInclusiveRange(20.0, 28.0));

    // Open Tajweed / Classic Black mode sheet via top bar palette button
    await tester.tap(find.byIcon(Icons.palette));
    await tester.pumpAndSettle();

    expect(find.text('الأسود الكلاسيكي'), findsOneWidget);
    expect(find.text('تلوين التجويد'), findsOneWidget);

    await tester.tap(find.text('الأسود الكلاسيكي'));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MushafScreen)),
    );
    expect(container.read(tajweedColorsEnabledProvider), isFalse);

    // Close sheet cleanly before resizing to tablet
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // 2. Tablet Portrait (820x1100)
    await pumpMushafAtSize(const Size(820, 1100));
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(find.byType(MadinahAyahMedallion), findsWidgets);
    expect(tester.takeException(), isNull);

    // 3. Phone Landscape (844x390) - responsive centered container, horizontal lines, no collapse
    await pumpMushafAtSize(const Size(844, 390));
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.byType(MadinahAyahMedallion), findsWidgets);
    expect(tester.takeException(), isNull);

    // Top header and bottom page number remain pinned outside SingleChildScrollView
    final scrollFinder = find.byType(SingleChildScrollView);
    expect(
      find.descendant(of: scrollFinder, matching: find.text('٣')),
      findsNothing,
    );
    expect(find.text('٣'), findsOneWidget);
    expect(
      find.descendant(of: scrollFinder, matching: find.text('سورة البقرة')),
      findsNothing,
    );
    expect(find.text('سورة البقرة'), findsOneWidget);

    final scrollRect = tester.getRect(scrollFinder);
    expect(scrollRect.width, lessThanOrEqualTo(844 * 0.85 + 1.0));

    // All 15 horizontal line rows stay strictly non-overlapping top-to-bottom
    final rowsInScroll = tester.widgetList<Row>(
      find.descendant(of: scrollFinder, matching: find.byType(Row)),
    ).toList();
    expect(rowsInScroll.length, 15);

    double? prevTop;
    for (final rowFinder in find.descendant(of: scrollFinder, matching: find.byType(Row)).evaluate()) {
      final box = rowFinder.renderObject as RenderBox;
      final topLeft = box.localToGlobal(Offset.zero);
      expect(box.size.height, greaterThanOrEqualTo(24.0));
      if (prevTop != null) {
        expect(topLeft.dy, greaterThan(prevTop));
      }
      prevTop = topLeft.dy;
    }

    // 4. Rotate back to Phone Portrait (390x844) -> restores non-scrolling 15-line fit
    await pumpMushafAtSize(const Size(390, 844));
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  const toggle = ValueKey('tablet_layout_toggle');
  Future<void> openTablet(WidgetTester tester, int page, {bool targetLast = false}) async {
    final seeded = QuranDataNotifier.seeded(const QuranDataState(isLoaded: true));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.reset);
    final lines = {
      ...samplePage3Lines,
      15: [
        const MushafLineToken(ayahKey: '2:7', wordIndex: 0, text: 'خَتَمَ'),
      ],
    };
    await tester.pumpWidget(ProviderScope(
      overrides: [
        quranDataProvider.overrideWith((_) => seeded),
        quranRepositoryProvider.overrideWithValue(_StubQuranRepository(samplePage3)),
        mushafLinesRepositoryProvider.overrideWithValue(_StubMushafLinesRepository(lines)),
        userProgressProvider.overrideWith((_) => _StubUserProgressNotifier()),
        quranAudioProvider.overrideWith((_) => _FakeAudioNotifier()),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MushafScreen(
            initialPage: page,
            hasExplicitPage: true,
            initialSurah: targetLast ? 2 : null,
            initialAyah: targetLast ? 7 : null,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('wide tablet keeps header and footer fixed and reveals a search hit below the fold', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await openTablet(tester, 331, targetLast: true);
    final view = find.byType(SingleChildScrollView);
    expect(tester.getSize(view).width, greaterThan(1200));
    expect(find.descendant(of: view, matching: find.text('سورة البقرة')), findsNothing);
    final scrollable = find.descendant(of: view, matching: find.byType(Scrollable));
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.maxScrollExtent, greaterThan(300));
    expect(position.pixels, greaterThan(0));
    await tester.drag(view, const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(position.pixels, lessThan(position.maxScrollExtent));
    expect(tester.takeException(), isNull);
  });

  testWidgets('tablet pairs are RTL, preserve the focused page and never replace the phone layout', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await openTablet(tester, 332);
    final container = ProviderScope.containerOf(tester.element(find.byType(MushafScreen)));
    Finder page(int number) => find.byKey(ValueKey('page_$number'));
    expect(find.text('صفحتان'), findsOneWidget);
    await tester.tap(find.byKey(toggle));
    await tester.pumpAndSettle();
    expect(find.text('صفحة واحدة'), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.getCenter(page(331)).dx, greaterThan(tester.getCenter(page(332)).dx));
    expect(container.read(mushafCurrentPageProvider), 332);
    expect((await SharedPreferences.getInstance()).getBool('mushaf.tabletLandscape.twoPages'), isTrue);

    tester.view.physicalSize = const Size(800, 1280);
    await tester.pumpAndSettle();
    expect(page(332), findsOneWidget);
    expect(page(331), findsNothing);
    expect(find.byKey(toggle), findsNothing);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(find.byKey(toggle), findsNothing);
    expect(tester.getSize(find.byType(SingleChildScrollView)).width, lessThanOrEqualTo(640));

    tester.view.physicalSize = const Size(1024, 600);
    await tester.pumpAndSettle();
    expect(page(331), findsOneWidget);
    expect(page(332), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(800, 0));
    await tester.pumpAndSettle();
    expect(page(333), findsOneWidget);
    expect(page(334), findsOneWidget);
    expect(container.read(mushafCurrentPageProvider), 333);
    await tester.tapAt(const Offset(3, 200));
    await tester.pumpAndSettle();
    expect(container.read(mushafCurrentPageProvider), 334);
    expect(find.text('أتممت قراءة صفحة 334'), findsOneWidget);
    await tester.tap(find.byKey(toggle));
    await tester.pumpAndSettle();
    expect(page(334), findsOneWidget);
    expect(page(333), findsNothing);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('restored spread opens the final pair and stops at page 604', (tester) async {
    SharedPreferences.setMockInitialValues({'mushaf.tabletLandscape.twoPages': true});
    await openTablet(tester, 604);
    expect(find.byKey(const ValueKey('page_603')), findsOneWidget);
    expect(find.byKey(const ValueKey('page_604')), findsOneWidget);
    final pager = tester.widget<PageView>(find.byType(PageView));
    expect(pager.childrenDelegate.estimatedChildCount, 302);
    await tester.tap(find.byKey(toggle));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('page_604')), findsOneWidget);
    expect(find.byKey(const ValueKey('page_603')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
