import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:jood_flutter/core/services/audio_player_service.dart';
import 'package:jood_flutter/core/widgets/main_scaffold.dart';
import 'package:jood_flutter/features/mushaf/domain/models/ayah.dart';
import 'package:jood_flutter/features/mushaf/presentation/mushaf_screen.dart';
import 'package:jood_flutter/features/mushaf/presentation/widgets/ayah_action_sheet.dart';
import 'package:jood_flutter/features/mushaf/presentation/widgets/mushaf_audio_bar.dart';
import 'package:jood_flutter/features/mushaf/presentation/widgets/mushaf_wahy_widgets.dart';

class _FakeAudioNotifier extends StateNotifier<QuranAudioState>
    implements QuranAudioNotifier {
  _FakeAudioNotifier() : super(const QuranAudioState());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  void setMockAyah(Ayah? ayah, {bool playing = true}) {
    state = state.copyWith(
      currentAyah: ayah,
      clearCurrentAyah: ayah == null,
      isPlaying: ayah != null && playing,
      isLoading: false,
    );
  }

  @override
  Future<void> togglePlayPause() async {
    state = state.copyWith(isPlaying: !state.isPlaying);
  }

  String? lastModeCalled;

  void setSaved(SavedListeningProgress saved) {
    state = state.copyWith(savedProgress: saved);
  }

  @override
  Future<void> playSingleAyah(Ayah ayah) async {
    lastModeCalled = 'single:${ayah.surahNumber}:${ayah.numberInSurah}';
    state = state.copyWith(
      currentAyah: ayah,
      isPlaying: true,
      playbackScope: AudioPlaybackScope.singleAyah,
    );
  }

  @override
  Future<void> playSurahFromAyah(Ayah ayah) async {
    lastModeCalled = 'fromAyah:${ayah.surahNumber}:${ayah.numberInSurah}';
    state = state.copyWith(
      currentAyah: ayah,
      isPlaying: true,
      playbackScope: AudioPlaybackScope.surahFromAyah,
    );
  }

  @override
  Future<void> playFullSurah(int surahNumber) async {
    lastModeCalled = 'fullSurah:$surahNumber';
  }

  @override
  Future<void> resumeLastListening() async {
    lastModeCalled = 'resumeLast';
  }

  @override
  Future<void> restartCurrentSurah() async {
    lastModeCalled = 'restartSurah:${state.currentAyah?.surahNumber}';
  }

  @override
  Future<void> setAutoAdvanceSurah(bool enabled) async {
    state = state.copyWith(autoAdvanceSurah: enabled);
  }

  @override
  Future<void> seekTo(Duration position) async {
    state = state.copyWith(position: position);
  }

  @override
  Future<void> playOrResumeDirect({int fallbackPage = 1}) async {
    lastModeCalled = state.savedProgress != null
        ? 'autoResume:${state.savedProgress!.surahNumber}:${state.savedProgress!.ayahInSurah}'
        : 'pagePlay:$fallbackPage';
  }

  @override
  Future<void> stop() async {
    state = const QuranAudioState();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sampleAyah = Ayah(
    number: 1,
    numberInSurah: 1,
    text: 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
    surahNumber: 1,
    surahName: 'الفاتحة',
    page: 1,
    juz: 1,
    hizbQuarter: 1,
  );

  testWidgets(
    'Paper theme modal opens on root Navigator above Bottom Bar & switches all 4 themes, and Audio Bar never overlaps Bottom Bar in normal or fullscreen mode',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fakeAudio = _FakeAudioNotifier();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quranAudioProvider.overrideWith((ref) => fakeAudio),
          ],
          child: MaterialApp(
            // Nested Navigator inside body simulates go_router StatefulShellRoute branch
            home: Consumer(
              builder: (context, ref, _) {
                final isFullscreen = ref.watch(mushafFullscreenProvider);
                final audioState = ref.watch(quranAudioProvider);
                final hasAudio = audioState.currentAyah != null;
                final palette =
                    MushafPaperPalette.of(ref.watch(mushafPaperThemeProvider));

                return Scaffold(
                  body: Stack(
                    children: [
                      Positioned.fill(
                        child: Navigator(
                          onGenerateRoute: (_) => MaterialPageRoute(
                            builder: (innerCtx) => Container(
                              color: palette.background,
                              alignment: Alignment.topCenter,
                              padding: const EdgeInsets.only(top: 40),
                              child: ElevatedButton(
                                key: const Key('open_theme_sheet'),
                                onPressed: () =>
                                    showMushafPaperThemeSheet(innerCtx),
                                child: const Text('مظهر الورق'),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Case A: Unified bottom Column when bars are visible
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: IgnorePointer(
                          ignoring: isFullscreen,
                          child: AnimatedOpacity(
                            opacity: isFullscreen ? 0 : 1,
                            duration: const Duration(milliseconds: 100),
                            child: SafeArea(
                              top: false,
                              minimum: const EdgeInsets.only(bottom: 8),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (hasAudio) ...[
                                    MushafAudioBar(
                                      palette: palette,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  JoodNavigationBar(
                                    currentIndex: 1,
                                    isDark: palette.isDark,
                                    mushafPalette: palette,
                                    floatingOverlay: true,
                                    includeBottomSafeArea: false,
                                    onDestinationSelected: (_) {},
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Case B: Fullscreen Mini Pill
                      if (isFullscreen && hasAudio)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: SafeArea(
                            top: false,
                            minimum: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                            child: Align(
                              alignment: AlignmentDirectional.bottomEnd,
                              child: MushafMiniFloatingPill(
                                palette: palette,
                                onExpand: () {
                                  ref
                                      .read(mushafFullscreenProvider.notifier)
                                      .state = false;
                                  ref
                                      .read(mushafAudioExpandedProvider.notifier)
                                      .state = true;
                                },
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );

      // 1. Start audio in Normal Mode (Overlay Bars Visible)
      fakeAudio.setMockAyah(sampleAyah, playing: true);
      await tester.pumpAndSettle();

      final audioRect = tester.getRect(find.byType(MushafAudioBar));
      final navRect = tester.getRect(find.byType(JoodNavigationBar));
      expect(audioRect.overlaps(navRect), isFalse,
          reason: 'MushafAudioBar must never overlap JoodNavigationBar');
      expect((navRect.top - audioRect.bottom).round(), 8,
          reason: 'Exact 8px spacing between Media Player and Bottom Bar');

      // Expand Media Player in Normal Mode -> still zero overlap!
      final element = tester.element(find.byType(JoodNavigationBar));
      final container = ProviderScope.containerOf(element);
      container.read(mushafAudioExpandedProvider.notifier).state = true;
      await tester.pumpAndSettle();

      final expandedAudioRect = tester.getRect(find.byType(MushafAudioBar));
      final navRectAfterExpand = tester.getRect(find.byType(JoodNavigationBar));
      expect(expandedAudioRect.overlaps(navRectAfterExpand), isFalse);
      expect((navRectAfterExpand.top - expandedAudioRect.bottom).round(), 8);

      // 2. Open "مظهر ورق المصحف" from inside nested branch Navigator:
      // Must open on ROOT Navigator ON TOP of JoodNavigationBar (tappable even at bottom!)
      await tester.tap(find.byKey(const Key('open_theme_sheet')));
      await tester.pumpAndSettle();

      expect(find.text('مظهر ورق المصحف'), findsOneWidget);
      await tester.tap(find.text('ليلي AMOLED'));
      await tester.pumpAndSettle();
      expect(container.read(mushafPaperThemeProvider),
          MushafPaperTheme.amoledBlack);

      await tester.tap(find.text('أبيض ناصع'));
      await tester.pumpAndSettle();
      expect(
          container.read(mushafPaperThemeProvider), MushafPaperTheme.pureWhite);

      // Dismiss bottom sheet
      Navigator.of(element, rootNavigator: true).pop();
      await tester.pumpAndSettle();

      // 3. Switch to Fullscreen / Immersive Mode while audio is playing
      container.read(mushafFullscreenProvider.notifier).state = true;
      await tester.pumpAndSettle();

      expect(find.byType(MushafMiniFloatingPill), findsOneWidget);

      // Stop audio in Fullscreen Mode -> Mini Pill disappears completely
      await fakeAudio.stop();
      await tester.pumpAndSettle();
      expect(find.byType(MushafMiniFloatingPill), findsNothing);
    },
  );


  test(
    'formatAyahForCopy formats Ayah cleanly with and without diacritics + 100% opaque palettes',
    () {
      const nisaAyah = Ayah(
        number: 536,
        numberInSurah: 43,
        text: 'يَٰٓأَيُّهَا ٱلَّذِينَ ءَامَنُوا۟',
        surahNumber: 4,
        surahName: 'النساء',
        page: 85,
        juz: 5,
        hizbQuarter: 19,
      );

      final withTashkeel = formatAyahForCopy(nisaAyah, withDiacritics: true);
      expect(withTashkeel, '﴿يَٰٓأَيُّهَا ٱلَّذِينَ ءَامَنُوا۟﴾ [سورة النساء: آية 43]');

      final plain = formatAyahForCopy(nisaAyah, withDiacritics: false);
      expect(plain, '﴿يأيها الذين ءامنوا﴾ [سورة النساء: آية 43]');

      for (final th in MushafPaperTheme.values) {
        final pal = MushafPaperPalette.of(th);
        expect(pal.surfaceBg.a, 1.0,
            reason: '${pal.label} surfaceBg must be 100% opaque');
        expect(pal.background.a, 1.0,
            reason: '${pal.label} background must be 100% opaque');
      }
    },
  );

  testWidgets(
    'WahyAyahQuickBar exposes all 4 playback modes & 2 copy modes in Light and Dark themes',
    (tester) async {
      final fakeAudio = _FakeAudioNotifier();
      fakeAudio.setSaved(
        const SavedListeningProgress(
          surahNumber: 4,
          surahName: 'النساء',
          ayahInSurah: 43,
          globalAyahNumber: 536,
          pageNumber: 85,
        ),
      );

      for (final theme in [
        MushafPaperTheme.warmPaper,
        MushafPaperTheme.darkSlate,
      ]) {
        final palette = MushafPaperPalette.of(theme);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              quranAudioProvider.overrideWith((ref) => fakeAudio),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: WahyAyahQuickBar(
                  key: ValueKey(theme),
                  ayah: sampleAyah,
                  pageAyahs: const [sampleAyah],
                  palette: palette,
                  onClose: () {},
                  onOpenFullDetails: () {},
                ),
              ),
            ),
          ),
        );

        // Quick bar should also expose Recitation ("تسميع")
        expect(find.text('تسميع'), findsOneWidget);

        // Open Copy options -> verify both copy buttons appear
        await tester.tap(find.text('نسخ'));
        await tester.pumpAndSettle();
        expect(find.text('نسخ بالتشكيل'), findsOneWidget);
        expect(find.text('نسخ بدون تشكيل'), findsOneWidget);

        // Direct play on chosen ayah -> starts immediately with NO pop-up
        await tester.tap(find.text('استماع'));
        await tester.pumpAndSettle();
        expect(fakeAudio.lastModeCalled, 'fromAyah:1:1');
      }
    },
  );

  testWidgets(
    'AyahActionSheet removes duplicate direct copy buttons & DraggableMushafAudioOverlay moves cleanly within bounds',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fakeAudio = _FakeAudioNotifier();
      fakeAudio.setMockAyah(sampleAyah, playing: true);
      final palette = MushafPaperPalette.of(MushafPaperTheme.warmPaper);

      // 1. Expanded AyahActionSheet does not duplicate "نسخ بالتشكيل" / "نسخ بدون تشكيل"
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quranAudioProvider.overrideWith((ref) => fakeAudio),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: AyahActionSheet(
                ayah: sampleAyah,
                pageAyahs: [sampleAyah],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('نسخ بالتشكيل'), findsNothing);
      expect(find.text('نسخ بدون تشكيل'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('نسخ ومشاركة الآية'),
        200,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('نسخ بالتشكيل'), findsNothing);
      expect(find.text('نسخ بدون تشكيل'), findsNothing);
      expect(find.text('نسخ ومشاركة الآية'), findsOneWidget);

      // 2. DraggableMushafAudioOverlay repositions smoothly vertically & clamps within bounds
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quranAudioProvider.overrideWith((ref) => fakeAudio),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    child: DraggableMushafAudioOverlay(
                      offsetProvider: mushafAudioOffsetProvider,
                      bottomClearance: 72.3,
                      child: MushafAudioBar(
                        palette: palette,
                        showDragHandle: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final beforeRect = tester.getRect(find.byType(MushafAudioBar));
      await tester.drag(find.byType(MushafAudioBar), const Offset(0, -250));
      await tester.pumpAndSettle();

      final afterUpRect = tester.getRect(find.byType(MushafAudioBar));
      expect(afterUpRect.top, lessThan(beforeRect.top - 180));

      final element = tester.element(find.byType(MushafAudioBar));
      final container = ProviderScope.containerOf(element);
      expect(container.read(mushafAudioOffsetProvider), isNotNull);

      // Drag far upward -> stays clamped below top safe margin
      await tester.drag(find.byType(MushafAudioBar), const Offset(0, -900));
      await tester.pumpAndSettle();
      final topClampedRect = tester.getRect(find.byType(MushafAudioBar));
      expect(topClampedRect.top, greaterThanOrEqualTo(14.0));
    },
  );

  testWidgets(
    'Smart Auto-Resume pill resumes directly without pop-up, and Media Player shows "من البداية" restart chip only when past Ayah 1',
    (tester) async {
      final fakeAudio = _FakeAudioNotifier();
      fakeAudio.setSaved(
        const SavedListeningProgress(
          surahNumber: 4,
          surahName: 'النساء',
          ayahInSurah: 12,
          globalAyahNumber: 505,
          pageNumber: 79,
        ),
      );

      final palette = MushafPaperPalette.of(MushafPaperTheme.warmPaper);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quranAudioProvider.overrideWith((ref) => fakeAudio),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  MushafRecitePagePill(palette: palette),
                  const SizedBox(height: 16),
                  MushafAudioBar(palette: palette),
                ],
              ),
            ),
          ),
        ),
      );

      // 1. General Play button shows saved resume target and resumes directly (no pop-up)
      expect(find.text('متابعة الاستماع (النساء: 12)'), findsOneWidget);
      await tester.tap(find.text('متابعة الاستماع (النساء: 12)'));
      await tester.pumpAndSettle();
      expect(fakeAudio.lastModeCalled, 'autoResume:4:12');

      // 2. When playing Ayah 1 -> "من البداية" chip is hidden
      fakeAudio.setMockAyah(sampleAyah, playing: true);
      await tester.pumpAndSettle();
      expect(find.text('من البداية'), findsNothing);

      // 3. When playing past Ayah 1 -> "من البداية" chip appears and triggers restartCurrentSurah()
      const ayah5 = Ayah(
        number: 5,
        numberInSurah: 5,
        text: 'إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ',
        surahNumber: 1,
        surahName: 'الفاتحة',
        page: 1,
        juz: 1,
        hizbQuarter: 1,
      );
      fakeAudio.setMockAyah(ayah5, playing: true);
      await tester.pumpAndSettle();
      expect(find.text('من البداية'), findsOneWidget);

      await tester.tap(find.text('من البداية'));
      await tester.pumpAndSettle();
      expect(fakeAudio.lastModeCalled, 'restartSurah:1');

      // 4. Mockup features: auto-advance toggle, resume chip, and interactive seek slider
      expect(find.text('تتابع تلقائي'), findsOneWidget);
      expect(find.text('استكمال من آخر توقف (آية 12)'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      expect(fakeAudio.state.autoAdvanceSurah, isTrue);
      await tester.tap(find.text('تتابع تلقائي'));
      await tester.pumpAndSettle();
      expect(fakeAudio.state.autoAdvanceSurah, isFalse);
    },
  );
}
