import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jood_flutter/core/data/quran_data_provider.dart';
import 'package:jood_flutter/core/theme/app_colors.dart';
import 'package:jood_flutter/core/widgets/brand_logo.dart';
import 'package:jood_flutter/core/widgets/main_scaffold.dart';
import 'package:jood_flutter/core/widgets/responsive_container.dart';
import 'package:jood_flutter/core/widgets/vibrant_buttons.dart';
import 'package:jood_flutter/features/home/presentation/home_screen.dart';
import 'package:jood_flutter/features/home/presentation/widgets/daily_summary_card.dart';
import 'package:jood_flutter/features/jannah/presentation/jannah_screen.dart';
import 'package:jood_flutter/features/jannah/presentation/widgets/jannah_launch_card.dart';
import 'package:jood_flutter/features/mushaf/presentation/widgets/ayah_action_sheet.dart';
import 'package:jood_flutter/features/mushaf/domain/models/ayah.dart';
import 'package:jood_flutter/features/audio/domain/models/reciter.dart';
import 'package:jood_flutter/core/services/audio_player_service.dart';
import 'package:jood_flutter/features/mushaf/presentation/widgets/mushaf_audio_bar.dart';
import 'package:jood_flutter/features/mushaf/presentation/mushaf_screen.dart';
import 'package:jood_flutter/features/mushaf/presentation/widgets/mushaf_picker_sheets.dart';
import 'package:jood_flutter/features/practice/domain/models/evaluation_models.dart';
import 'package:jood_flutter/features/practice/presentation/widgets/recitation_level_selector.dart';
import 'package:jood_flutter/features/practice/presentation/widgets/recitation_breakdown.dart';
import 'package:jood_flutter/features/practice/services/recitation_evaluator.dart';
import 'package:jood_flutter/features/quran/domain/models/surah.dart';

void main() {
  testWidgets('local results explain the limits and hide acoustic scores at 320px', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final result = RecitationEvaluator.evaluate(
      surahNumber: 112, ayahNumber: 1,
      canonicalAyahText: 'قُلْ هُوَ اللَّهُ أَحَدٌ',
      spokenTranscript: 'قل هو الله احد',
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Directionality(
      textDirection: TextDirection.rtl,
      child: SingleChildScrollView(child: RecitationBreakdown(
        result: result, isPlayingReference: false, onReference: () {},
        onNext: () {}, onRetry: () {},
      )),
    ))));
    expect(find.text('مطابقة كلمات الآية'), findsOneWidget);
    expect(find.textContaining('التقييم المحلي'), findsOneWidget);
    expect(find.text('التشكيل والنطق'), findsNothing);
    expect(find.text('أحكام التجويد'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('RTL and Responsive Layout Tests', () {
    testWidgets('BrandLogo renders perfectly without overflow at 360px and 320px', (tester) async {
      // Test at 360px width
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              appBar: AppBar(
                toolbarHeight: 68,
                centerTitle: true,
                title: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: BrandLogo(
                    size: 32,
                    showTagline: true,
                    isCentered: true,
                  ),
                ),
                actions: [
                  IconButton(icon: const Icon(Icons.settings), onPressed: () {}),
                  IconButton(icon: const Icon(Icons.search), onPressed: () {}),
                ],
              ),
              body: const SizedBox(),
            ),
          ),
        ),
      );

      expect(find.text('جُود'), findsOneWidget);
      expect(find.text('منصة إتقان القرآن وأحكام التجويد'), findsOneWidget);
      final jeemAlign = tester.widget<Align>(
        find.ancestor(of: find.text('ج'), matching: find.byType(Align)).first,
      );
      expect(jeemAlign.alignment, equals(const Alignment(0.0, -0.35)));
      expect(tester.takeException(), isNull);

      // Ultra narrow 320px
      tester.view.physicalSize = const Size(320, 480);
      await tester.pumpAndSettle();
      expect(find.text('جُود'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('MushafAudioBar renders current controls at 360px without overflowing reciter name', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const testAyah = Ayah(
        number: 255,
        numberInSurah: 255,
        text: 'اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ',
        surahNumber: 2,
        surahName: 'البقرة',
        page: 42,
        juz: 3,
        hizbQuarter: 9,
      );

      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Set audio state with a long reciter name
      container.read(quranAudioProvider.notifier).state = const QuranAudioState(
        isPlaying: false,
        isLoading: false,
        currentAyah: testAyah,
        reciter: Reciter(
          id: 'mishari_alafasy',
          name: 'الشيخ مشاري بن راشد العفاسي',
          riwayah: 'حفص عن عاصم',
          style: 'مرتل',
          audioIdentifier: 'Alafasy_128kbps',
          sourceName: 'EveryAyah',
          bio: '',
        ),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Stack(
                  children: const [
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: MushafAudioBar(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Check that reciter name and surah/ayah appear without overflow
      expect(find.byTooltip('الشيخ مشاري بن راشد العفاسي'), findsOneWidget);
      expect(find.text('سورة البقرة • آية 255'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      expect(find.text('تتابع تلقائي'), findsOneWidget);
      final before = container.read(quranAudioProvider).autoAdvanceSurah;
      await tester.tap(find.text('تتابع تلقائي'));
      await tester.pumpAndSettle();
      expect(container.read(quranAudioProvider).autoAdvanceSurah, !before);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(container.read(quranAudioProvider).currentAyah, isNull);
    });

    testWidgets('Streak Card layout does not collide with gold icon on 360px', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.deepEmerald,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.gold,
                              ),
                              child: const Icon(Icons.local_fire_department),
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'سلسلة التعلّم والتلاوة',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '3 أيام متتالية 🔥',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: () {},
                              child: const Text('متابعة'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              child: const Text('اليوم: 2/4 صـ'),
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: LinearProgressIndicator(value: 0.5),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('سلسلة التعلّم والتلاوة'), findsOneWidget);
      expect(find.text('اليوم: 2/4 صـ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('Ayah text copy options and tashkeel stripping logic', () {
      const ayahWithTashkeel = 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ';
      final plainText = ayahWithTashkeel.replaceAll(
        RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED]'),
        '',
      );

      // Verify diacritics were stripped cleanly
      expect(plainText, equals('بسم الله الرحمن الرحيم'));

      // Verify card formatting includes brand and surah citation
      final cardText =
          '✨ ﴿ $ayahWithTashkeel ﴾ ✨\n\n'
          '📖 [سورة الفاتحة - الآية 1]\n'
          '۞ تطبيق جَوِّدْ لإتقان القرآن الكريم ۞';
      expect(cardText, contains('جَوِّدْ'));
      expect(cardText, contains('سورة الفاتحة'));
    });

    testWidgets(
      'JoodNavigationBar renders 5 RTL Material 3 destinations cleanly at 360px with SafeArea and tab switching',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        int activeIndex = 0;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              return MaterialApp(
                home: Directionality(
                  textDirection: TextDirection.rtl,
                  child: MediaQuery(
                    data: const MediaQueryData(
                      size: Size(360, 640),
                      padding: EdgeInsets.only(bottom: 24),
                    ),
                    child: Scaffold(
                      body: const SizedBox.expand(),
                      bottomNavigationBar: JoodNavigationBar(
                        currentIndex: activeIndex,
                        isDark: false,
                        onDestinationSelected: (index) {
                          setState(() => activeIndex = index);
                        },
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );

        await tester.pumpAndSettle();

        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.text('الرئيسية'), findsOneWidget);
        expect(find.text('المصحف'), findsOneWidget);
        expect(find.text('تسميع'), findsOneWidget);
        expect(find.text('التجويد'), findsOneWidget);
        expect(find.text('تقدّمي'), findsOneWidget);

        // Verify RTL horizontal ordering: first tab (الرئيسية) is further right than last tab (تقدّمي)
        final homeDx = tester.getCenter(find.text('الرئيسية')).dx;
        final progressDx = tester.getCenter(find.text('تقدّمي')).dx;
        expect(homeDx, greaterThan(progressDx));

        // Tap tabs and verify smooth switching
        await tester.tap(find.text('المصحف'));
        await tester.pumpAndSettle();
        expect(activeIndex, equals(1));

        await tester.tap(find.text('تسميع'));
        await tester.pumpAndSettle();
        expect(activeIndex, equals(2));

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'DailySummaryCard renders RTL recitation progress cleanly at 360px with quick-action trigger',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        bool continued = false;
        bool practiced = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: DailySummaryCard(
                    streakDays: 5,
                    todayPagesCount: 2,
                    dailyGoalPages: 4,
                    lastReadPage: 107,
                    onContinueReading: () => continued = true,
                    onQuickPractice: () => practiced = true,
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('سلسلة التعلّم والتلاوة'), findsOneWidget);
        expect(find.text('اليوم: 2/4 صـ'), findsOneWidget);
        expect(find.text('متابعة صـ 107'), findsOneWidget);

        await tester.tap(find.text('متابعة صـ 107'));
        await tester.tap(find.text('تسميع'));
        expect(continued, isTrue);
        expect(practiced, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AyahActionSheet copy options and image card preview render cleanly at 360px RTL',
      (tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        const sampleAyah = Ayah(
          number: 1,
          surahNumber: 1,
          surahName: 'الفاتحة',
          numberInSurah: 1,
          text: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
          juz: 1,
          page: 1,
          hizbQuarter: 1,
        );

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: Builder(
                    builder: (context) => Center(
                      child: ElevatedButton(
                        onPressed: () {
                          showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => const AyahActionSheet(
                              ayah: sampleAyah,
                              pageAyahs: [sampleAyah],
                            ),
                          );
                        },
                        child: const Text('open'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        expect(find.text('هذه الآية فقط'), findsOneWidget);
        expect(find.text('تسميع الآية'), findsOneWidget);
        expect(find.text('تشغيل السورة كاملة'), findsOneWidget);

        // Scroll down inside AyahActionSheet to reveal unified copy/share row
        await tester.scrollUntilVisible(
          find.text('نسخ ومشاركة الآية'),
          200.0,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();

        expect(find.text('نسخ ومشاركة الآية'), findsOneWidget);
        expect(find.text('نص بالتشكيل، بدون تشكيل، أو بطاقة صورة'), findsOneWidget);
        expect(find.text('خيارات نسخ ومشاركة الآية'), findsNothing);
        await tester.tap(find.text('نسخ ومشاركة الآية'));
        await tester.pumpAndSettle();

        expect(find.text('نسخ بالتشكيل'), findsOneWidget);
        expect(find.text('نسخ بدون تشكيل'), findsOneWidget);
        expect(find.text('نسخ نص منسّق (مع اسم السورة ورقم الآية)'), findsOneWidget);
        expect(find.text('معاينة ونسخ / مشاركة كصورة (PNG)'), findsOneWidget);

        await tester.tap(find.text('معاينة ونسخ / مشاركة كصورة (PNG)'));
        await tester.pumpAndSettle();

        expect(find.text('نسخ كصورة'), findsOneWidget);
        expect(find.text('مشاركة / حفظ'), findsOneWidget);
        expect(find.text('حفظ الصورة في المعرض'), findsOneWidget);
        expect(find.text('نسخ كنص منسّق'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'JoodBackScope navigates non-Home tabs to Home and requires double-back on Home, plus BrandEmblemButton taps home',
      (tester) async {
        int currentIndex = 2;
        bool exitedApp = false;
        bool badgeTappedHome = false;

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              return MaterialApp(
                home: JoodBackScope(
                  currentIndex: currentIndex,
                  onNavigateHome: () => setState(() => currentIndex = 0),
                  onExitApp: () => exitedApp = true,
                  child: Scaffold(
                    appBar: AppBar(
                      leading: Center(
                        child: BrandEmblemButton(
                          size: 32,
                          onTap: () {
                            badgeTappedHome = true;
                            setState(() => currentIndex = 0);
                          },
                        ),
                      ),
                      title: Text('Tab $currentIndex'),
                    ),
                    body: const SizedBox(),
                  ),
                ),
              );
            },
          ),
        );

        await tester.pumpAndSettle();
        expect(currentIndex, equals(2));

        // System Back from non-Home tab returns to Home (index 0) without exiting
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(currentIndex, equals(0));
        expect(exitedApp, isFalse);

        // First Back on Home shows confirmation SnackBar without exiting
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text('اضغط مرة أخرى للخروج'), findsOneWidget);
        expect(exitedApp, isFalse);

        // Second Back within 2 seconds exits the app
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(exitedApp, isTrue);

        // Clicking 'ج' BrandEmblemButton navigates back to Home
        await tester.tap(find.byType(BrandEmblemButton));
        await tester.pump();
        expect(badgeTappedHome, isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MushafHeaderBar interactive Surah & Juz selectors do not collide at 320px and jump on selection',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        const sampleSurahs = [
          Surah(
            number: 1,
            name: 'الفاتحة',
            transliteration: 'Al-Fatihah',
            englishName: 'The Opening',
            revelationType: 'مكية',
            numberOfAyahs: 7,
            juzNumber: 1,
            pageNumber: 1,
            bismillahPre: false,
          ),
          Surah(
            number: 9,
            name: 'التوبة',
            transliteration: 'At-Tawbah',
            englishName: 'The Repentance',
            revelationType: 'مدنية',
            numberOfAyahs: 129,
            juzNumber: 10,
            pageNumber: 187,
            bismillahPre: false,
          ),
        ];

        const sampleJuzs = [
          Juz(
            number: 1,
            name: 'الجزء الأول',
            startPage: 1,
            startAyahDesc: 'سورة الفاتحة (1:1)',
          ),
          Juz(
            number: 10,
            name: 'الجزء العاشر',
            startPage: 182,
            startAyahDesc: 'وَاعْلَمُوا أَنَّمَا (الأنفال 41)',
          ),
        ];

        int? jumpedPage;

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Builder(
                  builder: (context) => MushafHeaderBar(
                    surahTitle: 'سورة التوبة',
                    juzNumber: 10,
                    isDark: false,
                    isFullscreen: true,
                    onShowMenus: () {},
                    onSurahTap: () => showSurahPickerSheet(
                      context: context,
                      surahs: sampleSurahs,
                      activeSurahNumber: 9,
                      onSelectSurah: (s) => jumpedPage = s.pageNumber,
                    ),
                    onJuzTap: () => showJuzPickerSheet(
                      context: context,
                      juzList: sampleJuzs,
                      activeJuzNumber: 10,
                      onSelectJuz: (j) => jumpedPage = j.startPage,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.text('سورة التوبة'), findsOneWidget);
        expect(find.text('الجزء 10'), findsOneWidget);
        expect(find.text('إظهار القوائم'), findsOneWidget);
        expect(find.byIcon(Icons.arrow_drop_down_rounded), findsNWidgets(2));
        expect(tester.takeException(), isNull);

        // Open Surah selector sheet and select الفاتحة
        await tester.tap(find.text('سورة التوبة'));
        await tester.pumpAndSettle();
        expect(find.text('اختر السورة'), findsOneWidget);
        expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'الفاتحة');
        await tester.pumpAndSettle();
        expect(find.text('سورة الفاتحة'), findsOneWidget);

        await tester.tap(find.text('سورة الفاتحة'));
        await tester.pumpAndSettle();
        expect(jumpedPage, equals(1));

        // Open Juz selector sheet and select الجزء 1
        jumpedPage = null;
        await tester.tap(find.text('الجزء 10'));
        await tester.pumpAndSettle();
        expect(find.text('اختر الجزء'), findsOneWidget);
        expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

        await tester.tap(find.text('الجزء 1 — الجزء الأول'));
        await tester.pumpAndSettle();
        expect(jumpedPage, equals(1));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RecitationLevelSelectorCard renders all 3 levels cleanly at 320px RTL and switches levels',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        EvaluationStrictness activeLevel = EvaluationStrictness.beginner;

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: StatefulBuilder(
                builder: (context, setState) {
                  return Scaffold(
                    body: Padding(
                      padding: const EdgeInsets.all(12),
                      child: RecitationLevelSelectorCard(
                        selectedLevel: activeLevel,
                        isDark: false,
                        onSelectLevel: (lvl) => setState(() => activeLevel = lvl),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.text('مبتدئ'), findsOneWidget);
        expect(find.text('متوسط'), findsOneWidget);
        expect(find.text('متقن'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('متوسط'));
        await tester.pumpAndSettle();
        expect(activeLevel, equals(EvaluationStrictness.intermediate));

        await tester.tap(find.text('متقن'));
        await tester.pumpAndSettle();
        expect(activeLevel, equals(EvaluationStrictness.advanced));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MushafCompactSurahBanner renders Surah name visibly inside combined slot heights',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: SizedBox(
                  width: 320,
                  height: 36,
                  child: MushafCompactSurahBanner(
                    surahName: 'النساء',
                    isDark: true,
                    availableHeight: 36,
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        final textFinder = find.text('سُورَةُ النساء');
        expect(textFinder, findsOneWidget);
        final textSize = tester.getSize(textFinder);
        expect(textSize.height, greaterThan(12.0));
        expect(textSize.width, greaterThan(20.0));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'VibrantGradientButton variants and centered BrandEmblemButton render cleanly with tap callbacks at 320px',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        int taps = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                appBar: AppBar(
                  leading: Center(
                    child: BrandEmblemButton(size: 32, onTap: () => taps++),
                  ),
                ),
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      VibrantGradientButton.emerald(
                        label: 'استماع للآية',
                        icon: Icons.play_arrow_rounded,
                        onPressed: () => taps++,
                      ),
                      const SizedBox(height: 10),
                      VibrantGradientButton.gold(
                        label: 'تسميع الآية',
                        icon: Icons.mic_rounded,
                        onPressed: () => taps++,
                      ),
                      const SizedBox(height: 10),
                      VibrantGradientButton.goldOutline(
                        label: 'السورة كاملة',
                        icon: Icons.playlist_play_rounded,
                        onPressed: () => taps++,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        await tester.tap(find.byType(BrandEmblemButton));
        await tester.tap(find.text('استماع للآية'));
        await tester.tap(find.text('تسميع الآية'));
        await tester.tap(find.text('السورة كاملة'));
        await tester.pumpAndSettle();

        expect(taps, equals(4));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'JannahScreen renders 3x2 Ghars grid and interactive deeds at 320px RTL, increments counters and toggles filter',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: JannahScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text('ابني جنتك'), findsOneWidget);
        expect(find.text('غرسك'), findsOneWidget);
        expect(find.text('كنز'), findsOneWidget);
        expect(find.text('نخيل'), findsOneWidget);
        expect(find.text('شجر'), findsOneWidget);
        expect(find.text('بيت'), findsOneWidget);
        expect(find.text('قصر'), findsOneWidget);
        expect(find.text('حسنات'), findsOneWidget);
        expect(find.text('اليوم'), findsNWidgets(2));
        expect(find.text('الإجمالي'), findsOneWidget);
        expect(find.text('الكل'), findsOneWidget);

        await tester.scrollUntilVisible(find.text('أعمال الغرس'), 160,
          scrollable: find.byType(Scrollable).first);
        expect(find.text('أعمال الغرس'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('كنز من كنوز الجنة'), 160,
          scrollable: find.byType(Scrollable).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('كنز من كنوز الجنة'));
        await tester.pumpAndSettle();

        // Both summary today, summary total, category card, and deed counter updated to 1
        expect(find.text('1'), findsWidgets);

        // Tapping directly on the interactive counter pill increments again to 2
        final pillFinder = find.byKey(
          const ValueKey('deed_count_treasure_hawqala_1'),
        );
        await tester.ensureVisible(pillFinder);
        await tester.pumpAndSettle();
        await tester.tap(pillFinder);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('deed_count_treasure_hawqala_2')),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.text('الكل'),
          -200.0,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('الكل'));
        await tester.pumpAndSettle();
        expect(find.text('الإجمالي التراكمي'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(body: JannahLaunchCard()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('ابني جنتك'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Tablet & Landscape ResponsiveContainer, centered JoodNavigationBar, centered HomeScreen & 6-col JannahScreen work cleanly',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        expect(ResponsiveContainer.adaptiveHorizontalPadding(360), equals(16));
        expect(ResponsiveContainer.adaptiveHorizontalPadding(700), equals(24));
        expect(ResponsiveContainer.adaptiveHorizontalPadding(920), equals(32));

        // 1. Constrained JoodNavigationBar on 920px tablet
        tester.view.physicalSize = const Size(920, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: const SizedBox(),
                bottomNavigationBar: JoodNavigationBar(
                  currentIndex: 0,
                  isDark: false,
                  onDestinationSelected: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final navSize = tester.getSize(find.byType(NavigationBar));
        expect(navSize.width, lessThanOrEqualTo(600.0));
        expect(tester.takeException(), isNull);

        // 2. HomeScreen at 920px: centered hero above verse
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              quranDataProvider.overrideWith(
                (ref) => QuranDataNotifier.seeded(
                  const QuranDataState(
                    isLoaded: true,
                    isLoading: false,
                    surahs: [
                      Surah(
                        number: 1,
                        name: 'الفاتحة',
                        transliteration: 'Al-Fatihah',
                        englishName: 'The Opening',
                        revelationType: 'مكية',
                        numberOfAyahs: 7,
                        juzNumber: 1,
                        pageNumber: 1,
                        bismillahPre: false,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            child: const MaterialApp(
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: HomeScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final hero = tester.getRect(find.text('متابعة التلاوة'));
        final verse = tester.getRect(find.text('آية اليوم وسكينة القلب'));
        expect(verse.top, greaterThan(hero.bottom));
        final list = tester.getRect(find.byType(ListView).first);
        expect(list.width, lessThanOrEqualTo(680));
        expect(list.center.dx, closeTo(460, 1));
        expect(tester.takeException(), isNull);

        // 3. JannahScreen at 800px: single-row 6-col Ghars grid + 2-col Deeds grid
        tester.view.physicalSize = const Size(800, 900);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            child: const MaterialApp(
              home: JannahScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final kanzY = tester.getTopLeft(find.text('كنز')).dy;
        final hasanatY = tester.getTopLeft(find.text('حسنات')).dy;
        expect((kanzY - hasanatY).abs(), lessThan(5.0));

        final deed1CardY = tester.getTopLeft(
          find.ancestor(of: find.text('كنز من كنوز الجنة'), matching: find.byType(InkWell)).first,
        ).dy;
        final deed2CardY = tester.getTopLeft(
          find.ancestor(of: find.text('غرس نخلة في الجنة'), matching: find.byType(InkWell)).first,
        ).dy;
        expect((deed1CardY - deed2CardY).abs(), lessThan(5.0));

        // 8th balanced item aligns with 7th item in bottom row
        await tester.scrollUntilVisible(
          find.text('كلمتان ثقيلتان في الميزان'),
          200.0,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        expect(find.text('كلمتان ثقيلتان في الميزان'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
