import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/data/quran_data_provider.dart';
import '../../../core/services/audio_player_service.dart';
import '../../../core/services/user_progress_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/tajweed_parser.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/responsive_container.dart';
import '../../../core/widgets/state_views.dart';
import '../../settings/presentation/settings_screen.dart';
import '../data/mushaf_lines_repository.dart';
import '../data/quran_repository.dart';
import '../domain/models/ayah.dart';
import 'widgets/ayah_action_sheet.dart';
import 'widgets/mushaf_audio_bar.dart';
import 'widgets/mushaf_picker_sheets.dart';
import 'widgets/mushaf_search_dialog.dart';
import 'widgets/mushaf_wahy_widgets.dart';

enum MaskingMode { normal, firstWord, fullyMasked }

final mushafFullscreenProvider = StateProvider<bool>((ref) => false);

class MushafScreen extends ConsumerStatefulWidget {
  final int initialPage;
  final bool hasExplicitPage;
  final int? initialSurah;
  final int? initialAyah;
  final bool initialSearch;
  final String? routeKey;

  const MushafScreen({
    super.key,
    this.initialPage = 1,
    this.hasExplicitPage = false,
    this.initialSurah,
    this.initialAyah,
    this.initialSearch = false,
    this.routeKey,
  });

  @override
  ConsumerState<MushafScreen> createState() => _MushafScreenState();
}

class _MushafScreenState extends ConsumerState<MushafScreen> {
  late PageController _pageController;
  late int _currentPage;
  MaskingMode _maskingMode = MaskingMode.normal;
  final Set<int> _revealedAyahs = {};
  String? _highlightedAyahKey;
  Ayah? _selectedAyah;
  List<Ayah> _selectedPageAyahs = const [];
  Timer? _autoHideTimer;
  double _lockedTopPadding = 0;
  double _lockedBottomPadding = 0;

  @override
  void initState() {
    super.initState();
    final savedLastPage = ref.read(userProgressProvider).lastReadPage;
    _currentPage = widget.hasExplicitPage
        ? widget.initialPage.clamp(1, 604)
        : savedLastPage.clamp(1, 604);
    if (widget.initialSurah != null && widget.initialAyah != null) {
      _highlightedAyahKey = '${widget.initialSurah}:${widget.initialAyah}';
    }
    _pageController = PageController(initialPage: _currentPage - 1);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applySystemUiMode(ref.read(mushafFullscreenProvider));
      ref.read(userProgressProvider.notifier).recordPageRead(_currentPage);
      if (widget.initialSearch) {
        _openSearchDialog();
      } else {
        _scheduleAutoHide();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final viewPad = MediaQuery.viewPaddingOf(context);
    if (viewPad.top > _lockedTopPadding) _lockedTopPadding = viewPad.top;
    if (viewPad.bottom > _lockedBottomPadding) _lockedBottomPadding = viewPad.bottom;
  }

  void _cancelAutoHide() {
    _autoHideTimer?.cancel();
    _autoHideTimer = null;
  }

  void _scheduleAutoHide({Duration delay = const Duration(milliseconds: 2200)}) {
    _cancelAutoHide();
    _autoHideTimer = Timer(delay, () {
      if (!mounted) return;
      if (!ref.read(mushafFullscreenProvider)) _setBarsVisible(false);
    });
  }

  SystemUiOverlayStyle _computeOverlayStyle({
    required bool isDarkPaper,
    required bool isBarsVisible,
  }) {
    // When the emerald top bar is visible, status bar icons must be white.
    // In full-screen reading mode, match the paper theme (dark icons on light paper, light on dark paper).
    final useLightIcons = isBarsVisible || isDarkPaper;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: useLightIcons ? Brightness.light : Brightness.dark,
      statusBarBrightness: useLightIcons ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: isDarkPaper ? Brightness.light : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    );
  }

  void _applySystemUiMode(bool immersive) {
    final palette = MushafPaperPalette.of(ref.read(mushafPaperThemeProvider));
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      _computeOverlayStyle(isDarkPaper: palette.isDark, isBarsVisible: !immersive),
    );
  }

  void _setBarsVisible(bool visible) {
    _cancelAutoHide();
    final immersive = !visible;
    if (ref.read(mushafFullscreenProvider) != immersive) {
      ref.read(mushafFullscreenProvider.notifier).state = immersive;
    }
    _applySystemUiMode(immersive);
  }

  void _toggleBars() {
    if (_selectedAyah != null) {
      setState(() {
        _selectedAyah = null;
        _highlightedAyahKey = null;
      });
      return;
    }
    _setBarsVisible(ref.read(mushafFullscreenProvider));
  }

  Future<void> _playCurrentPage() async {
    _cancelAutoHide();
    try {
      final pageData = await ref.read(quranRepositoryProvider).getPageData(_currentPage);
      if (!mounted || pageData.ayahs.isEmpty) return;
      ref.read(quranAudioProvider.notifier).playAyah(pageData.ayahs.first, playlist: pageData.ayahs);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant MushafScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final routeChanged = widget.routeKey != oldWidget.routeKey;
    final explicitJump = widget.hasExplicitPage &&
        (widget.initialPage != oldWidget.initialPage || routeChanged);

    if (explicitJump) {
      final target = widget.initialPage.clamp(1, 604);
      _highlightedAyahKey = (widget.initialSurah != null && widget.initialAyah != null)
          ? '${widget.initialSurah}:${widget.initialAyah}'
          : null;
      if (_currentPage != target) {
        _goToPage(target, surahNumber: widget.initialSurah, ayahNumber: widget.initialAyah);
      } else {
        setState(() {});
      }
    } else if (widget.initialSurah != oldWidget.initialSurah ||
        widget.initialAyah != oldWidget.initialAyah) {
      setState(() {
        _highlightedAyahKey = (widget.initialSurah != null && widget.initialAyah != null)
            ? '${widget.initialSurah}:${widget.initialAyah}'
            : null;
      });
    }

    if (widget.initialSearch && (routeChanged || !oldWidget.initialSearch)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openSearchDialog();
      });
    }
  }

  void _openSearchDialog() {
    showDialog(
      context: context,
      builder: (ctx) => MushafSearchDialog(
        onSelectResult: (pageNum, sNum, aNum) {
          _goToPage(pageNum, surahNumber: sNum, ayahNumber: aNum);
        },
      ),
    );
  }

  void _goToPage(
    int pageNumber, {
    int? surahNumber,
    int? ayahNumber,
    bool animate = false,
  }) {
    final clamped = pageNumber.clamp(1, 604);
    setState(() {
      _currentPage = clamped;
      _revealedAyahs.clear();
      if (surahNumber != null && ayahNumber != null) {
        _highlightedAyahKey = '$surahNumber:$ayahNumber';
      }
    });
    if (_pageController.hasClients) {
      if (animate) {
        _pageController.animateToPage(
          clamped - 1,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      } else {
        _pageController.jumpToPage(clamped - 1);
      }
    }
    ref.read(userProgressProvider.notifier).recordPageRead(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final quranData = ref.watch(quranDataProvider);
    final audioState = ref.watch(quranAudioProvider);
    final fontSize = ref.watch(quranFontSizeProvider);
    final tajweedColorsEnabled = ref.watch(tajweedColorsEnabledProvider);
    final isFullscreen = ref.watch(mushafFullscreenProvider);
    final paperTheme = ref.watch(mushafPaperThemeProvider);
    final palette = MushafPaperPalette.of(paperTheme);
    final isDark = palette.isDark;

    // Auto-flip Mushaf page smoothly if audio recitation moves to another page
    ref.listen<QuranAudioState>(quranAudioProvider, (prev, next) {
      final newAyah = next.currentAyah;
      if (next.isPlaying && newAyah != null && newAyah.page != _currentPage) {
        if (prev?.currentAyah?.number != newAyah.number) {
          _goToPage(
            newAyah.page,
            surahNumber: newAyah.surahNumber,
            ayahNumber: newAyah.numberInSurah,
            animate: true,
          );
        }
      }
    });

    final isBarsVisible = !isFullscreen;
    final overlayStyle = _computeOverlayStyle(
      isDarkPaper: isDark,
      isBarsVisible: isBarsVisible,
    );

    ref.listen<bool>(mushafFullscreenProvider, (prev, next) {
      _applySystemUiMode(next);
    });
    ref.listen<MushafPaperTheme>(mushafPaperThemeProvider, (prev, next) {
      _applySystemUiMode(ref.read(mushafFullscreenProvider));
    });
    final showMiniAudioPill = !isBarsVisible && audioState.currentAyah != null;
    final pageBg = palette.background;
    final topSafe = math.max(_lockedTopPadding, 6.0);
    final bottomSafe = math.max(_lockedBottomPadding, 4.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: pageBg,
        body: Stack(
          children: [
            // 1. Base Layer: Full-Screen Mushaf PageView (Zero Layout Shift)
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.only(top: topSafe, bottom: bottomSafe),
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _toggleBars,
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: 604,
                    onPageChanged: (index) {
                      final newPage = index + 1;
                      setState(() {
                        _currentPage = newPage;
                        _revealedAyahs.clear();
                        _selectedAyah = null;
                      });
                      ref.read(userProgressProvider.notifier).recordPageRead(newPage);
                      if (!ref.read(mushafFullscreenProvider)) {
                        _setBarsVisible(false);
                      }
                    },
                    itemBuilder: (context, index) {
                      final pageNum = index + 1;
                      return _MushafPageItem(
                        key: ValueKey('page_$pageNum'),
                        pageNumber: pageNum,
                        isDark: isDark,
                        palette: palette,
                        isFullscreen: false,
                        fontSize: fontSize,
                        tajweedColorsEnabled: tajweedColorsEnabled,
                        audioState: audioState,
                        maskingMode: _maskingMode,
                        revealedAyahs: _revealedAyahs,
                        highlightedAyahKey: _highlightedAyahKey,
                        onShowMenus: null,
                        onSurahTap: (activeSurahNum) {
                          _cancelAutoHide();
                          showSurahPickerSheet(
                            context: context,
                            surahs: quranData.surahs,
                            activeSurahNumber: activeSurahNum,
                            isLoading: quranData.isLoading,
                            onSelectSurah: (s) => _goToPage(
                              s.pageNumber,
                              surahNumber: s.number,
                              ayahNumber: 1,
                            ),
                          );
                        },
                        onJuzTap: (activeJuzNum) {
                          _cancelAutoHide();
                          showJuzPickerSheet(
                            context: context,
                            juzList: quranData.juzList,
                            activeJuzNumber: activeJuzNum,
                            isLoading: quranData.isLoading,
                            onSelectJuz: (j) => _goToPage(j.startPage),
                          );
                        },
                        onRevealAyah: (ayahNum) {
                          setState(() => _revealedAyahs.add(ayahNum));
                        },
                        onAyahTap: (ayah, ayahs) {
                          _cancelAutoHide();
                          HapticFeedback.selectionClick();
                          setState(() {
                            _highlightedAyahKey = '${ayah.surahNumber}:${ayah.numberInSurah}';
                            _selectedAyah = ayah;
                            _selectedPageAyahs = ayahs;
                          });
                        },
                      );
                    },
                  ),
                ),
              ),
            ),

            // 2. Top Floating Overlay Header Bar
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !isBarsVisible,
                child: AnimatedSlide(
                  offset: isBarsVisible ? Offset.zero : const Offset(0, -1.15),
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: isBarsVisible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    child: _buildFloatingTopBar(
                      context: context,
                      quranData: quranData,
                      tajweedColorsEnabled: tajweedColorsEnabled,
                      isDark: isDark,
                      topSafePadding: topSafe,
                    ),
                  ),
                ),
              ),
            ),

            // 3. Bottom Floating Overlay Controls (Audio Bar + Recite Page Pill)
            Positioned(
              left: 0,
              right: 0,
              bottom: bottomSafe + 76,
              child: IgnorePointer(
                ignoring: !isBarsVisible,
                child: AnimatedSlide(
                  offset: isBarsVisible ? Offset.zero : const Offset(0, 1.35),
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: isBarsVisible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const MushafAudioBar(),
                        if (_selectedAyah == null)
                          _buildFloatingRecitePagePill(audioState, isDark),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // 3b. Compact Wahy Ayah Quick Action Bar (when an Ayah is selected)
            Positioned(
              left: 0,
              right: 0,
              bottom: isBarsVisible ? bottomSafe + 76 : bottomSafe + 6,
              child: IgnorePointer(
                ignoring: _selectedAyah == null,
                child: AnimatedSlide(
                  offset: _selectedAyah != null ? Offset.zero : const Offset(0, 1.25),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: _selectedAyah != null ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: _selectedAyah == null
                        ? const SizedBox.shrink()
                        : WahyAyahQuickBar(
                            ayah: _selectedAyah!,
                            pageAyahs: _selectedPageAyahs,
                            palette: palette,
                            onClose: () => setState(() {
                              _selectedAyah = null;
                              _highlightedAyahKey = null;
                            }),
                            onOpenFullDetails: () {
                              final ayah = _selectedAyah!;
                              final ayahs = _selectedPageAyahs;
                              setState(() => _selectedAyah = null);
                              _showAyahActionSheet(ayah, ayahs);
                            },
                          ),
                  ),
                ),
              ),
            ),

            // 4. Mini Floating Play/Pause Pill when audio is active & bars are hidden
            Positioned(
              left: 14,
              bottom: bottomSafe + 14,
              child: IgnorePointer(
                ignoring: !showMiniAudioPill,
                child: AnimatedScale(
                  scale: showMiniAudioPill ? 1.0 : 0.8,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: showMiniAudioPill ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    child: audioState.currentAyah == null
                        ? const SizedBox.shrink()
                        : _buildMiniAudioPill(audioState, isDark),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingTopBar({
    required BuildContext context,
    required QuranDataState quranData,
    required bool tajweedColorsEnabled,
    required bool isDark,
    required double topSafePadding,
  }) {
    final barBg = isDark
        ? const Color(0xFF14241D).withValues(alpha: 0.96)
        : AppColors.deepEmerald.withValues(alpha: 0.97);

    return Container(
      padding: EdgeInsets.fromLTRB(12, topSafePadding + 4, 12, 8),
      decoration: BoxDecoration(
        color: barBg,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
        border: Border(
          bottom: BorderSide(color: AppColors.gold.withValues(alpha: 0.35), width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.20),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const BrandEmblemButton(size: 30),
          IconButton(
            tooltip: 'مظهر ورق المصحف (4 ثيمات)',
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            padding: EdgeInsets.zero,
            color: AppColors.goldLight,
            icon: const Icon(Icons.auto_stories_outlined, size: 22),
            onPressed: () {
              _cancelAutoHide();
              showMushafPaperThemeSheet(context);
            },
          ),
          IconButton(
            tooltip: tajweedColorsEnabled
                ? 'ألوان التجويد مفعلة (اضغط للإعداد/الدليل)'
                : 'تفعيل ألوان التجويد',
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            padding: EdgeInsets.zero,
            color: tajweedColorsEnabled ? AppColors.goldLight : Colors.white,
            icon: Icon(
              tajweedColorsEnabled ? Icons.palette : Icons.palette_outlined,
              size: 21,
            ),
            onPressed: () {
              _cancelAutoHide();
              _showTajweedOptionsSheet(context, tajweedColorsEnabled);
            },
          ),
          IconButton(
            tooltip: 'وضع إخفاء الحفظ',
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            padding: EdgeInsets.zero,
            color: _maskingMode != MaskingMode.normal ? AppColors.goldLight : Colors.white,
            icon: Icon(
              _maskingMode == MaskingMode.normal
                  ? Icons.visibility_outlined
                  : (_maskingMode == MaskingMode.firstWord
                      ? Icons.format_quote
                      : Icons.visibility_off_outlined),
              size: 21,
            ),
            onPressed: () {
              _cancelAutoHide();
              _showMaskingMenu();
            },
          ),
          IconButton(
            tooltip: 'البحث في المصحف',
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            padding: EdgeInsets.zero,
            color: Colors.white,
            icon: const Icon(Icons.search_rounded, size: 22),
            onPressed: () {
              _cancelAutoHide();
              _openSearchDialog();
            },
          ),
          IconButton(
            tooltip: 'فهرس السور والأجزاء والصفحات',
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            padding: EdgeInsets.zero,
            color: Colors.white,
            icon: const Icon(Icons.format_list_bulleted_rounded, size: 22),
            onPressed: () {
              _cancelAutoHide();
              _showMushafIndexSheet(context, quranData);
            },
          ),
          IconButton(
            tooltip: 'إخفاء الأشرطة (قراءة كاملة)',
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            padding: EdgeInsets.zero,
            color: Colors.white,
            icon: const Icon(Icons.fullscreen_rounded, size: 23),
            onPressed: () => _setBarsVisible(false),
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingRecitePagePill(QuranAudioState audioState, bool isDark) {
    final isPlayingThisPage =
        audioState.isPlaying && audioState.currentAyah?.page == _currentPage;
    final pillBg = isDark ? const Color(0xFF1A2D24) : AppColors.deepEmerald;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Center(
        child: Material(
          color: pillBg,
          elevation: 6,
          shadowColor: Colors.black.withValues(alpha: isDark ? 0.5 : 0.25),
          borderRadius: BorderRadius.circular(24),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () {
              if (isPlayingThisPage) {
                ref.read(quranAudioProvider.notifier).togglePlayPause();
              } else {
                _playCurrentPage();
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: AppColors.gold.withValues(alpha: 0.65),
                  width: 1.1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isPlayingThisPage
                        ? Icons.pause_circle_filled_rounded
                        : Icons.play_circle_filled_rounded,
                    size: 20,
                    color: AppColors.goldLight,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isPlayingThisPage ? 'إيقاف تلاوة الصفحة' : 'تلاوة الصفحة كاملة',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMiniAudioPill(QuranAudioState audioState, bool isDark) {
    final ayah = audioState.currentAyah!;
    final audioNotifier = ref.read(quranAudioProvider.notifier);

    return Material(
      color: (isDark ? const Color(0xFF1A2D24) : AppColors.deepEmerald).withValues(alpha: 0.94),
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.gold.withValues(alpha: 0.65), width: 1.1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            audioState.isLoading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: Padding(
                      padding: EdgeInsets.all(4),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.goldLight,
                      ),
                    ),
                  )
                : InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => audioNotifier.togglePlayPause(),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        audioState.isPlaying
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_filled_rounded,
                        size: 24,
                        color: AppColors.goldLight,
                      ),
                    ),
                  ),
            const SizedBox(width: 6),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _setBarsVisible(true),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  'آية ${ayah.numberInSurah}',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAyahActionSheet(Ayah ayah, List<Ayah> pageAyahs) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AyahActionSheet(ayah: ayah, pageAyahs: pageAyahs),
    );
  }

  void _showTajweedOptionsSheet(BuildContext context, bool currentlyEnabled) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.72,
          maxChildSize: 0.92,
          minChildSize: 0.45,
          expand: false,
          builder: (_, scrollCtrl) {
            return Consumer(
              builder: (context, ref, _) {
                final enabled = ref.watch(tajweedColorsEnabledProvider);
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Row(
                        children: [
                          const Icon(Icons.palette, color: AppColors.gold),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'مصحف التجويد الملون ودليل الألوان',
                              style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('تفعيل تلوين أحكام التجويد', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                      subtitle: const Text('عرض مواضع المدود والقلقلة والغنن والإخفاء والإدغام بالألوان', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                      value: enabled,
                      onChanged: (val) => ref.read(settingsProvider.notifier).setTajweedColorsEnabled(val),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.all(16),
                        children: [
                          for (final cat in TajweedParser.legendCategories) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 8, bottom: 8),
                              child: Text(
                                cat.key,
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: AppColors.adaptiveHeading(isDark),
                                ),
                              ),
                            ),
                            ...cat.value.map((rule) {
                              final col = rule.colorForTheme(isDark);
                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1E2D26) : AppColors.creamPaper,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: col.withValues(alpha: 0.35)),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 14,
                                      height: 14,
                                      decoration: BoxDecoration(
                                        color: col,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            rule.title,
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12.5,
                                              color: AppColors.adaptivePrimaryText(isDark),
                                            ),
                                          ),
                                          Text(
                                            rule.explanation,
                                            style: TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 11,
                                              color: AppColors.adaptiveSecondaryText(isDark),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: isDark ? Colors.black26 : Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: col.withValues(alpha: 0.3)),
                                      ),
                                      child: Text(
                                        rule.sampleWord,
                                        style: TextStyle(
                                          fontFamily: 'AmiriQuran',
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: col,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  void _showMaskingMenu() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'أوضاع إخفاء النص للتسميع الذاتي',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              ListTile(
                title: const Text('عادي (إظهار كافة الكلمات)', style: TextStyle(fontFamily: 'Cairo')),
                leading: Icon(_maskingMode == MaskingMode.normal ? Icons.radio_button_checked : Icons.radio_button_off, color: AppColors.gold),
                onTap: () {
                  setState(() => _maskingMode = MaskingMode.normal);
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                title: const Text('إظهار الكلمة الأولى من كل آية', style: TextStyle(fontFamily: 'Cairo')),
                subtitle: const Text('اضغط على أي آية مخفية لكشفها أو للتسميع', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                leading: Icon(_maskingMode == MaskingMode.firstWord ? Icons.radio_button_checked : Icons.radio_button_off, color: AppColors.gold),
                onTap: () {
                  setState(() {
                    _maskingMode = MaskingMode.firstWord;
                    _revealedAyahs.clear();
                  });
                  Navigator.pop(ctx);
                },
              ),
              ListTile(
                title: const Text('إخفاء كامل مع النقر للإظهار (Tap-to-reveal)', style: TextStyle(fontFamily: 'Cairo')),
                subtitle: const Text('اختبر حفظك واضغط على الآية للتأكد من صحتها', style: TextStyle(fontFamily: 'Cairo', fontSize: 11)),
                leading: Icon(_maskingMode == MaskingMode.fullyMasked ? Icons.radio_button_checked : Icons.radio_button_off, color: AppColors.gold),
                onTap: () {
                  setState(() {
                    _maskingMode = MaskingMode.fullyMasked;
                    _revealedAyahs.clear();
                  });
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMushafIndexSheet(BuildContext context, QuranDataState quranData) {
    final pageCtrl = TextEditingController(text: '$_currentPage');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.78,
        maxChildSize: 0.95,
        minChildSize: 0.45,
        expand: false,
        builder: (_, scrollController) {
          return DefaultTabController(
            length: 3,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Row(
                    children: [
                      const Text(
                        'فهرس المصحف الشريف',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                      const Spacer(),
                      Text(
                        'صـ $_currentPage / 604',
                        style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, color: AppColors.gold),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const TabBar(
                  labelColor: AppColors.gold,
                  indicatorColor: AppColors.gold,
                  labelStyle: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 13),
                  tabs: [
                    Tab(text: 'السور (114)'),
                    Tab(text: 'الأجزاء (30)'),
                    Tab(text: 'انتقال لصفحة'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      SurahPickerList(
                        surahs: quranData.surahs,
                        isLoading: quranData.isLoading,
                        scrollController: scrollController,
                        onSelectSurah: (s) {
                          Navigator.pop(ctx);
                          _goToPage(s.pageNumber, surahNumber: s.number, ayahNumber: 1);
                        },
                      ),
                      JuzPickerList(
                        juzList: quranData.juzList,
                        isLoading: quranData.isLoading,
                        onSelectJuz: (j) {
                          Navigator.pop(ctx);
                          _goToPage(j.startPage);
                        },
                      ),
                      // Tab 3: Direct Page Jump (1..604)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'أدخل رقم الصفحة (من 1 إلى 604):',
                              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: pageCtrl,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontFamily: 'Cairo', fontSize: 22, fontWeight: FontWeight.bold),
                              decoration: InputDecoration(
                                hintText: '1 - 604',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.deepEmerald,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              icon: const Icon(Icons.menu_book),
                              label: const Text('انتقال للصفحة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 15)),
                              onPressed: () {
                                final target = int.tryParse(pageCtrl.text.trim());
                                if (target != null && target >= 1 && target <= 604) {
                                  Navigator.pop(ctx);
                                  _goToPage(target);
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('يرجى إدخال رقم صفحة صحيح بين 1 و 604')),
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _cancelAutoHide();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _pageController.dispose();
    super.dispose();
  }
}

class _MushafPageItem extends ConsumerStatefulWidget {
  final int pageNumber;
  final bool isDark;
  final MushafPaperPalette palette;
  final bool isFullscreen;
  final double fontSize;
  final bool tajweedColorsEnabled;
  final QuranAudioState audioState;
  final MaskingMode maskingMode;
  final Set<int> revealedAyahs;
  final String? highlightedAyahKey;
  final VoidCallback? onShowMenus;
  final ValueChanged<int>? onSurahTap;
  final ValueChanged<int>? onJuzTap;
  final Function(int) onRevealAyah;
  final Function(Ayah, List<Ayah>) onAyahTap;

  const _MushafPageItem({
    super.key,
    required this.pageNumber,
    required this.isDark,
    required this.palette,
    this.isFullscreen = false,
    required this.fontSize,
    required this.tajweedColorsEnabled,
    required this.audioState,
    required this.maskingMode,
    required this.revealedAyahs,
    this.highlightedAyahKey,
    this.onShowMenus,
    this.onSurahTap,
    this.onJuzTap,
    required this.onRevealAyah,
    required this.onAyahTap,
  });

  @override
  ConsumerState<_MushafPageItem> createState() => _MushafPageItemState();
}

class _MushafPageBundle {
  final MushafPageData pageData;
  final Map<int, List<MushafLineToken>> pageLines;

  const _MushafPageBundle({
    required this.pageData,
    required this.pageLines,
  });
}

class _MushafPageItemState extends ConsumerState<_MushafPageItem> {
  late Future<_MushafPageBundle> _pageFuture;
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void initState() {
    super.initState();
    _loadPage();
  }

  void _loadPage() {
    _pageFuture = Future.wait([
      ref.read(quranRepositoryProvider).getPageData(widget.pageNumber),
      ref.read(mushafLinesRepositoryProvider).getPageLines(widget.pageNumber),
    ]).then(
      (results) => _MushafPageBundle(
        pageData: results[0] as MushafPageData,
        pageLines: results[1] as Map<int, List<MushafLineToken>>,
      ),
    );
  }

  void _retry() {
    setState(() {
      _loadPage();
    });
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_MushafPageBundle>(
      future: _pageFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return AppLoadingView(message: 'جاري تحميل الصفحة ${widget.pageNumber}...');
        }

        if (snapshot.hasError) {
          final err = snapshot.error;
          final errorMsg = err is QuranRepositoryException
              ? err.message
              : 'تعذر تحميل الصفحة ${widget.pageNumber}. يرجى المحاولة مجدداً.';

          return AppErrorView(
            title: 'تعذر تحميل الصفحة ${widget.pageNumber}',
            message: errorMsg,
            onRetry: _retry,
          );
        }

        final bundle = snapshot.data;
        final pageData = bundle?.pageData;
        final pageLines = bundle?.pageLines ?? const <int, List<MushafLineToken>>{};
        if (pageData == null || pageData.ayahs.isEmpty) {
          return AppEmptyView(
            title: 'الصفحة ${widget.pageNumber} فارغة',
            message: 'لم يتم العثور على أي آيات في هذه الصفحة.',
            actionLabel: 'إعادة المحاولة',
            onAction: _retry,
          );
        }

        // Authentic 15-line Madinah Mushaf layout ("Wahy" style) fits all 15 lines cleanly
        // inside the viewport without clipping or vertical scrolling; falls back to scroll
        // only when user selects extra-large accessibility font (> 27pt) or lines data unavailable.
        final useScrollFallback = pageLines.isEmpty || widget.fontSize >= 28.0;

        return Container(
          color: widget.palette.background,
          child: ResponsiveContainer(
            maxWidth: 640,
            applyAdaptiveHorizontalPadding: false,
            child: Column(
              children: [
              // Quiet Wahy-style Top Margin (Surah on right, Juz & Hizb on left)
              _buildPageHeader(pageData, widget.isDark),

              // Edge-to-Edge Clean Paper Surface (no heavy cards or double borders)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 2),
                  child: useScrollFallback
                          ? LayoutBuilder(
                              builder: (context, constraints) => SingleChildScrollView(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: _buildSurahHeadersAndText(
                                      pageData,
                                      widget.isDark,
                                      widget.fontSize,
                                      widget.audioState,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) => _buildMadinah15LinePage(
                                pageData: pageData,
                                pageLines: pageLines,
                                maxWidth: constraints.maxWidth,
                                maxHeight: constraints.maxHeight,
                                isDark: widget.isDark,
                                audioState: widget.audioState,
                              ),
                            ),
                ),
              ),

              // Quiet paper-like Bottom Page Number (constant height -> Zero Layout Shift)
              _buildPageFooter(pageData, widget.isDark),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMadinah15LinePage({
    required MushafPageData pageData,
    required Map<int, List<MushafLineToken>> pageLines,
    required double maxWidth,
    required double maxHeight,
    required bool isDark,
    required QuranAudioState audioState,
  }) {
    final Map<String, Ayah> ayahByKey = {
      for (final a in pageData.ayahs) '${a.surahNumber}:${a.numberInSurah}': a,
    };

    final Map<String, List<List<TajweedSegment>>> tajweedSegmentsByKey = {};
    if (widget.tajweedColorsEnabled) {
      for (final a in pageData.ayahs) {
        tajweedSegmentsByKey['${a.surahNumber}:${a.numberInSurah}'] =
            TajweedWordMapper.extractWordSegments(a);
      }
    }

    // Identify Surah Header & Basmalah blank slots (lines 1..15)
    final Map<int, String> surahBannerAt = {};
    final Set<int> basmalahAt = {};
    final Map<int, String> combinedSurahBasmalahAt = {};

    for (int ln = 1; ln <= 15; ln++) {
      final tokens = pageLines[ln];
      if (tokens == null || tokens.isEmpty) continue;
      for (final t in tokens) {
        if (t.ayahKey.endsWith(':1') && t.wordIndex == 0) {
          final surahNum = int.tryParse(t.ayahKey.split(':')[0]) ?? 0;
          final surahName = ayahByKey[t.ayahKey]?.surahName ?? pageData.primarySurahName;
          final prev1Empty = ln - 1 >= 1 &&
              (pageLines[ln - 1]?.isEmpty ?? true) &&
              !surahBannerAt.containsKey(ln - 1) &&
              !basmalahAt.contains(ln - 1);
          final prev2Empty = ln - 2 >= 1 &&
              (pageLines[ln - 2]?.isEmpty ?? true) &&
              !surahBannerAt.containsKey(ln - 2) &&
              !basmalahAt.contains(ln - 2);

          if (surahNum != 1 && surahNum != 9 && prev1Empty && prev2Empty) {
            surahBannerAt[ln - 2] = surahName;
            basmalahAt.add(ln - 1);
          } else if (prev1Empty) {
            if (surahNum != 1 && surahNum != 9) {
              combinedSurahBasmalahAt[ln - 1] = surahName;
            } else {
              surahBannerAt[ln - 1] = surahName;
            }
          }
          break;
        }
      }
    }

    final isIntroPage = pageData.pageNumber <= 2;
    final List<int> activeLines = [];
    for (int ln = 1; ln <= 15; ln++) {
      final hasTokens = (pageLines[ln]?.isNotEmpty ?? false);
      if (!isIntroPage ||
          hasTokens ||
          surahBannerAt.containsKey(ln) ||
          basmalahAt.contains(ln) ||
          combinedSurahBasmalahAt.containsKey(ln)) {
        activeLines.add(ln);
      }
    }

    int flexForLine(int ln) {
      if (combinedSurahBasmalahAt.containsKey(ln)) return 19;
      if (surahBannerAt.containsKey(ln)) return 12;
      return 10;
    }

    final int totalFlex = isIntroPage
        ? ((activeLines.isEmpty ? 15 : activeLines.length) + 2) * 10
        : [for (int ln = 1; ln <= 15; ln++) flexForLine(ln)].fold(0, (a, b) => a + b);

    final slotHeight = (maxHeight * 10 / (totalFlex > 0 ? totalFlex : 150)).clamp(18.0, 72.0);
    // Slight subtle scaling allowance from Settings font size while staying inside 15-line frame
    final sizeFactor = (widget.fontSize / 20.5).clamp(0.88, 1.08);
    final rawBaseFontSize = (slotHeight * 0.56 * sizeFactor).clamp(13.0, 26.0);

    // Measure every text line at rawBaseFontSize and apply a single uniform scale
    // across all 15 lines of the page so no single line shrinks inconsistently.
    final textScaler = MediaQuery.textScalerOf(context);
    double measureWidth(String text, TextStyle style) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.rtl,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      final w = tp.width;
      tp.dispose();
      return w;
    }

    final wordMeasureStyle = TextStyle(
      fontFamily: 'UthmanicHafs',
      fontSize: rawBaseFontSize,
      height: 1.05,
    );
    final markerMeasureStyle = TextStyle(
      fontFamily: 'Amiri',
      fontSize: (rawBaseFontSize * 0.58).clamp(10.0, 15.0),
      fontWeight: FontWeight.bold,
      height: 1.1,
    );
    final markerExtra = 2 * (rawBaseFontSize * 0.26).clamp(4.0, 7.0) + 2;
    double widestLine = 0;
    for (final ln in activeLines) {
      if (surahBannerAt.containsKey(ln) ||
          basmalahAt.contains(ln) ||
          combinedSurahBasmalahAt.containsKey(ln)) {
        continue;
      }
      final lineTokens = pageLines[ln];
      if (lineTokens == null || lineTokens.isEmpty) continue;
      double w = (lineTokens.length - 1) * rawBaseFontSize * 0.26;
      for (final t in lineTokens) {
        w += t.isEndMarker
            ? measureWidth(t.text, markerMeasureStyle) + markerExtra
            : measureWidth(t.text, wordMeasureStyle);
      }
      if (w > widestLine) widestLine = w;
    }
    final pageScale = widestLine > maxWidth ? (maxWidth * 0.985 / widestLine) : 1.0;
    final baseFontSize = rawBaseFontSize * pageScale;
    final defaultColor = widget.palette.textColor;

    Widget buildSlot(int ln) {
      if (combinedSurahBasmalahAt.containsKey(ln)) {
        final combinedSlotHeight = (maxHeight * flexForLine(ln) / totalFlex).clamp(36.0, 108.0);
        final bannerHeight = combinedSlotHeight * 0.56;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 56,
              child: _buildCompactSurahBanner(
                combinedSurahBasmalahAt[ln]!,
                isDark,
                bannerHeight,
              ),
            ),
            Expanded(
              flex: 44,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: 'UthmanicHafs',
                      fontSize: (baseFontSize * 0.86).clamp(13.0, 21.0),
                      fontWeight: FontWeight.bold,
                      color: AppColors.adaptiveHeading(isDark),
                      height: 1.05,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      }

      if (surahBannerAt.containsKey(ln)) {
        final bannerHeight = isIntroPage
            ? slotHeight
            : (maxHeight * flexForLine(ln) / totalFlex).clamp(24.0, 84.0);
        return _buildCompactSurahBanner(surahBannerAt[ln]!, isDark, bannerHeight);
      }

      if (basmalahAt.contains(ln)) {
        return Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontFamily: 'UthmanicHafs',
                fontSize: (baseFontSize * 0.92).clamp(13.0, 22.0),
                color: AppColors.adaptiveHeading(isDark),
                height: 1.05,
              ),
            ),
          ),
        );
      }

      final tokens = pageLines[ln];
      if (tokens == null || tokens.isEmpty) {
        return const SizedBox.shrink();
      }

      final nextEmptyOrBanner = ln < 15 &&
          ((pageLines[ln + 1]?.isEmpty ?? true) ||
              surahBannerAt.containsKey(ln + 1) ||
              combinedSurahBasmalahAt.containsKey(ln + 1));
      final shouldCenter = isIntroPage ||
          tokens.length <= 3 ||
          (nextEmptyOrBanner && tokens.length <= 6);

      final List<Widget> tokenWidgets = [];
      for (int i = 0; i < tokens.length; i++) {
        final token = tokens[i];
        final ayah = ayahByKey[token.ayahKey];
        final isPlaying = ayah != null && audioState.currentAyah?.number == ayah.number;
        final isHighlighted = widget.highlightedAyahKey == token.ayahKey;
        final isRevealed = ayah != null && widget.revealedAyahs.contains(ayah.number);

        void handleTap() {
          if (ayah == null) return;
          if (widget.maskingMode != MaskingMode.normal && !isRevealed) {
            widget.onRevealAyah(ayah.number);
          } else {
            widget.onAyahTap(ayah, pageData.ayahs);
          }
        }

        final highlightBg = isPlaying
            ? widget.palette.playingHighlight
            : (isHighlighted ? widget.palette.selectionHighlight : null);

        Widget child;
        if (token.isEndMarker) {
          child = Container(
            padding: EdgeInsets.symmetric(
              horizontal: (baseFontSize * 0.26).clamp(4.0, 7.0),
              vertical: 1,
            ),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (isPlaying || isHighlighted)
                  ? AppColors.gold.withValues(alpha: 0.22)
                  : AppColors.gold.withValues(alpha: 0.08),
              border: Border.all(color: AppColors.gold, width: 1.0),
            ),
            child: Text(
              token.text,
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: (baseFontSize * 0.58).clamp(10.0, 15.0),
                fontWeight: FontWeight.bold,
                color: AppColors.gold,
                height: 1.1,
              ),
            ),
          );
        } else if (widget.maskingMode == MaskingMode.fullyMasked && !isRevealed) {
          child = Text(
            '••••',
            style: TextStyle(
              fontFamily: 'UthmanicHafs',
              fontSize: baseFontSize,
              color: AppColors.gold.withValues(alpha: 0.45),
              height: 1.05,
            ),
          );
        } else if (widget.maskingMode == MaskingMode.firstWord &&
            !isRevealed &&
            token.wordIndex > 0) {
          child = Text(
            '••••',
            style: TextStyle(
              fontFamily: 'UthmanicHafs',
              fontSize: baseFontSize,
              color: AppColors.gold.withValues(alpha: 0.45),
              height: 1.05,
            ),
          );
        } else {
          final baseStyle = TextStyle(
            fontFamily: 'UthmanicHafs',
            fontSize: baseFontSize,
            color: defaultColor,
            backgroundColor: highlightBg,
            height: 1.05,
          );

          final ayahSegs = tajweedSegmentsByKey[token.ayahKey];
          final wordSegs = (widget.tajweedColorsEnabled && ayahSegs != null)
              ? TajweedWordMapper.resolveTokenSegments(
                  tokenText: token.text,
                  preferredWordIndex: token.wordIndex,
                  ayahWordSegments: ayahSegs,
                )
              : [TajweedSegment(text: token.text)];

          child = Text.rich(
            TextSpan(
              children: wordSegs
                  .map(
                    (seg) => TextSpan(
                      text: seg.text,
                      style: seg.rule == null
                          ? baseStyle
                          : baseStyle.copyWith(color: seg.rule!.colorForTheme(isDark)),
                    ),
                  )
                  .toList(),
            ),
            textDirection: TextDirection.rtl,
            maxLines: 1,
            softWrap: false,
          );
        }

        tokenWidgets.add(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: handleTap,
            onLongPress: handleTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: child,
            ),
          ),
        );

        if (shouldCenter && i < tokens.length - 1) {
          tokenWidgets.add(SizedBox(width: baseFontSize * 0.28));
        }
      }

      return Align(
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: maxWidth),
            child: Row(
              mainAxisSize: MainAxisSize.max,
              mainAxisAlignment:
                  shouldCenter ? MainAxisAlignment.center : MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              textDirection: TextDirection.rtl,
              children: tokenWidgets,
            ),
          ),
        ),
      );
    }

    if (isIntroPage) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: activeLines
            .map(
              (ln) => SizedBox(
                height: slotHeight,
                child: buildSlot(ln),
              ),
            )
            .toList(),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int ln = 1; ln <= 15; ln++)
          Expanded(
            flex: flexForLine(ln),
            child: buildSlot(ln),
          ),
      ],
    );
  }

  Widget _buildCompactSurahBanner(String surahName, bool isDark, double availableHeight) {
    return WahySurahHeaderOrnament(
      surahName: surahName,
      palette: widget.palette,
      availableHeight: availableHeight,
    );
  }

  Widget _buildPageHeader(MushafPageData page, bool isDark) {
    final p = widget.palette;
    String surahTitle = 'سورة ${page.primarySurahName}';
    final int activeSurahNumber = page.ayahs.isNotEmpty ? page.ayahs.first.surahNumber : 1;
    final int hizbQuarter = page.ayahs.isNotEmpty ? page.ayahs.first.hizbQuarter : 1;
    final int hizbNumber = (((hizbQuarter - 1).clamp(0, 239)) ~/ 4) + 1;
    if (page.ayahs.isNotEmpty) {
      final firstSurah = page.ayahs.first.surahName;
      final lastSurah = page.ayahs.last.surahName;
      if (firstSurah != lastSurah) {
        surahTitle = 'سورة $firstSurah - $lastSurah';
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Right (RTL start): Quiet Surah name
              Flexible(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: widget.onSurahTap != null
                      ? () => widget.onSurahTap!(activeSurahNumber)
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Text(
                      surahTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Amiri',
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: p.subtleText,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Left (RTL end): Quiet Juz & Hizb
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: widget.onJuzTap != null
                    ? () => widget.onJuzTap!(page.juzNumber)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    'الجزء ${page.juzNumber} • الحزب $hizbNumber',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: p.subtleText,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Divider(
            height: 1,
            thickness: 0.6,
            color: p.ornamentColor.withValues(alpha: 0.22),
          ),
        ],
      ),
    );
  }

  Widget _buildPageFooter(MushafPageData page, bool isDark) {
    final p = widget.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 24,
            height: 0.7,
            color: p.ornamentColor.withValues(alpha: 0.35),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              '${page.pageNumber}',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: p.subtleText,
              ),
            ),
          ),
          Container(
            width: 24,
            height: 0.7,
            color: p.ornamentColor.withValues(alpha: 0.35),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSurahHeadersAndText(
    MushafPageData page,
    bool isDark,
    double fontSize,
    QuranAudioState audioState,
  ) {
    _disposeRecognizers();
    final List<Widget> widgets = [];
    final ayahs = page.ayahs;
    if (ayahs.isEmpty) return widgets;

    // Group consecutive ayahs by surah so banners sit precisely at surah boundaries
    final List<List<Ayah>> surahGroups = [];
    List<Ayah> currentGroup = [];

    for (final ayah in ayahs) {
      if (currentGroup.isEmpty || currentGroup.first.surahNumber == ayah.surahNumber) {
        currentGroup.add(ayah);
      } else {
        surahGroups.add(currentGroup);
        currentGroup = [ayah];
      }
    }
    if (currentGroup.isNotEmpty) {
      surahGroups.add(currentGroup);
    }

    for (final group in surahGroups) {
      final firstAyah = group.first;
      if (firstAyah.numberInSurah == 1) {
        widgets.add(_buildSurahBanner(firstAyah.surahName, isDark));

        // Basmalah rendered once cleanly above Ayah 1 (for Surahs other than Fatihah & Tawbah)
        if (firstAyah.surahNumber != 9 && firstAyah.surahNumber != 1) {
          widgets.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Center(
                child: Text(
                  'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
                  style: TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: (fontSize * 0.86).clamp(16.0, 24.0),
                    fontWeight: FontWeight.bold,
                    color: AppColors.adaptiveHeading(isDark),
                  ),
                ),
              ),
            ),
          );
        }
      }

      // Render continuous justified Mushaf lines per Surah group (authentic flow & zero line clipping)
      final List<InlineSpan> groupSpans = [];

      for (final ayah in group) {
        final ayahKey = '${ayah.surahNumber}:${ayah.numberInSurah}';
        final isPlaying = audioState.currentAyah?.number == ayah.number;
        final isHighlighted = widget.highlightedAyahKey == ayahKey;
        final isRevealed = widget.revealedAyahs.contains(ayah.number);

        final recognizer = TapGestureRecognizer()
          ..onTap = () {
            if (widget.maskingMode != MaskingMode.normal && !isRevealed) {
              widget.onRevealAyah(ayah.number);
            } else {
              widget.onAyahTap(ayah, ayahs);
            }
          };
        _recognizers.add(recognizer);

        final Paint? highlightPaint = (isPlaying || isHighlighted)
            ? (Paint()
              ..color = AppColors.gold.withValues(alpha: isPlaying ? 0.28 : 0.16))
            : null;

        final baseTextStyle = TextStyle(
          fontFamily: 'UthmanicHafs',
          fontSize: fontSize,
          height: 1.75,
          background: highlightPaint,
          color: isDark ? AppColors.textLight : const Color(0xFF1E1A14),
        );

        if (widget.maskingMode == MaskingMode.firstWord && !isRevealed) {
          final words = ayah.text.trim().split(RegExp(r'\s+'));
          final firstWord = words.isNotEmpty ? words.first : '';
          groupSpans.add(
            TextSpan(
              text: '$firstWord ░░░░ ',
              style: baseTextStyle.copyWith(color: AppColors.gold),
              recognizer: recognizer,
            ),
          );
        } else if (widget.maskingMode == MaskingMode.fullyMasked && !isRevealed) {
          groupSpans.add(
            TextSpan(
              text: ' ██████████ ',
              style: baseTextStyle.copyWith(
                color: AppColors.gold.withValues(alpha: 0.45),
              ),
              recognizer: recognizer,
            ),
          );
        } else if (widget.tajweedColorsEnabled && ayah.tajweed != null && ayah.tajweed!.isNotEmpty) {
          final parsed = TajweedParser.parse(ayah.tajweed!);
          for (final seg in parsed) {
            groupSpans.add(
              TextSpan(
                text: seg.text,
                style: seg.rule == null
                    ? baseTextStyle
                    : baseTextStyle.copyWith(
                        color: seg.rule!.colorForTheme(isDark),
                      ),
                recognizer: recognizer,
              ),
            );
          }
        } else {
          groupSpans.add(
            TextSpan(
              text: ayah.text,
              style: baseTextStyle,
              recognizer: recognizer,
            ),
          );
        }

        // Golden Ayah end marker badge (tap-accessible)
        groupSpans.add(const TextSpan(text: ' '));
        groupSpans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: GestureDetector(
              onTap: () => widget.onAyahTap(ayah, ayahs),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (isPlaying || isHighlighted)
                      ? AppColors.gold.withValues(alpha: 0.2)
                      : Colors.transparent,
                  border: Border.all(color: AppColors.gold, width: 1.2),
                ),
                child: Text(
                  '${ayah.numberInSurah}',
                  style: TextStyle(
                    fontFamily: 'Amiri',
                    fontSize: (fontSize * 0.52).clamp(11.0, 17.0),
                    fontWeight: FontWeight.bold,
                    color: AppColors.gold,
                    height: 1.2,
                  ),
                ),
              ),
            ),
          ),
        );
        groupSpans.add(const TextSpan(text: '  '));
      }

      widgets.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text.rich(
            TextSpan(children: groupSpans),
            textAlign: (page.pageNumber <= 2 || group.length <= 3)
                ? TextAlign.center
                : TextAlign.justify,
            textDirection: TextDirection.rtl,
          ),
        ),
      );
    }

    // Bottom breathing clearance so last line diacritics/descenders are never clipped
    widgets.add(const SizedBox(height: 6));

    return widgets;
  }

  Widget _buildSurahBanner(String surahName, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SizedBox(
        height: 44,
        child: WahySurahHeaderOrnament(
          surahName: surahName,
          palette: widget.palette,
          availableHeight: 44,
        ),
      ),
    );
  }
}

/// Compact Surah title banner used inside 15-line Madinah Mushaf slots so the
/// Surah name remains clearly visible even when paired with Basmalah at line 1.
class MushafCompactSurahBanner extends StatelessWidget {
  final String surahName;
  final bool isDark;
  final double availableHeight;

  const MushafCompactSurahBanner({
    super.key,
    required this.surahName,
    required this.isDark,
    required this.availableHeight,
  });

  @override
  Widget build(BuildContext context) {
    final verticalMargin = availableHeight < 28 ? 0.5 : 1.5;
    final verticalPad = (availableHeight * 0.08).clamp(1.5, 4.5);

    return Container(
      margin: EdgeInsets.symmetric(vertical: verticalMargin),
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: verticalPad),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.gold, width: 1.2),
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'سُورَةُ $surahName',
            maxLines: 1,
            textDirection: TextDirection.rtl,
            textHeightBehavior: const TextHeightBehavior(
              applyHeightToFirstAscent: true,
              applyHeightToLastDescent: true,
            ),
            style: TextStyle(
              fontFamily: 'Amiri',
              fontSize: (availableHeight * 0.54).clamp(13.0, 20.0),
              fontWeight: FontWeight.bold,
              color: AppColors.adaptiveHeading(isDark),
              height: 1.35,
            ),
          ),
        ),
      ),
    );
  }
}
