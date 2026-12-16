import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/data/quran_data_provider.dart';
import '../../../core/services/audio_player_service.dart';
import '../../../core/services/user_progress_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/tajweed_parser.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/responsive_container.dart';
import '../../settings/presentation/settings_screen.dart';
import 'widgets/mushaf_picker_sheets.dart';
import 'widgets/mushaf_search_dialog.dart';
import 'widgets/mushaf_wahy_widgets.dart';
import 'widgets/mushaf_page_item.dart';

export 'widgets/mushaf_page_item.dart' show MaskingMode, MushafCompactSurahBanner;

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
  static const _spreadKey = 'mushaf.tabletLandscape.twoPages';
  bool _tabletLandscape = false;
  bool _preferSpread = false;
  bool _loadedPreference = false;
  bool _chosenLayout = false;

  bool get _spread => _tabletLandscape && _preferSpread;
  int _viewIndex(int page) => _spread ? (page - 1) ~/ 2 : page - 1;

  // Always keep reading progress and search targets in physical page numbers.
  // The PageView switches between 604 individual pages and 302 RTL pairs.
  void _syncPager(bool wasSpread) {
    if (wasSpread == _spread) return;
    final previous = _pageController;
    _pageController = PageController(
      initialPage: _viewIndex(_currentPage),
      keepPage: false,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
  }

  Future<void> _loadTabletLayout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || _chosenLayout) return;
      final saved = prefs.getBool(_spreadKey) ?? false;
      if (_preferSpread == saved) return;
      final wasSpread = _spread;
      setState(() => _preferSpread = saved);
      _syncPager(wasSpread);
    } catch (e) {
      debugPrint('Could not load tablet layout: $e');
    }
  }

  Future<void> _toggleTabletLayout() async {
    final wasSpread = _spread;
    _chosenLayout = true;
    setState(() => _preferSpread = !_preferSpread);
    _syncPager(wasSpread);
    _scheduleAutoHide();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_spreadKey, _preferSpread);
    } catch (e) {
      debugPrint('Could not save tablet layout: $e');
    }
  }

  void _focusPage(int page) {
    if (!_spread || page == _currentPage) return;
    setState(() => _currentPage = page);
    ref.read(mushafCurrentPageProvider.notifier).state = page;
    _rememberPosition(page);
  }

  MaskingMode _maskingMode = MaskingMode.normal;
  final Set<int> _revealedAyahs = {};
  String? _highlightedAyahKey;
  Timer? _autoHideTimer;
  bool _positionChosen = false;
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
      ref.read(mushafCurrentPageProvider.notifier).state = _currentPage;
      _applySystemUiMode(ref.read(mushafFullscreenProvider));
      if (widget.hasExplicitPage) {
        _rememberPosition(_currentPage);
      } else {
        _restorePosition();
      }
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
    final size = MediaQuery.sizeOf(context);
    final wasSpread = _spread;
    _tabletLandscape = size.shortestSide >= ResponsiveBreakpoints.tablet &&
        size.width > size.height;
    _syncPager(wasSpread);
    if (_tabletLandscape && !_loadedPreference) {
      _loadedPreference = true;
      unawaited(_loadTabletLayout());
    }
    final viewPad = MediaQuery.viewPaddingOf(context);
    if (MediaQuery.orientationOf(context) == Orientation.landscape) {
      _lockedTopPadding = viewPad.top;
      _lockedBottomPadding = viewPad.bottom;
      return;
    }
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
    if (ref.read(mushafSelectedAyahProvider) != null || _highlightedAyahKey != null) {
      ref.read(mushafSelectedAyahProvider.notifier).state = null;
      setState(() => _highlightedAyahKey = null);
      return;
    }
    _setBarsVisible(ref.read(mushafFullscreenProvider));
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
      useRootNavigator: true,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (ctx) => MushafSearchDialog(
        onSelectResult: (pageNum, sNum, aNum) {
          _goToPage(pageNum, surahNumber: sNum, ayahNumber: aNum);
        },
      ),
    );
  }

  Future<void> _restorePosition() async {
    try {
      await ref.read(userProgressProvider.notifier).ready;
      if (!mounted || _positionChosen || widget.hasExplicitPage) return;
      final saved = ref.read(userProgressProvider).lastReadPage;
      if (saved != _currentPage) _goToPage(saved);
    } catch (e) {
      debugPrint('Unable to restore last page: $e');
    }
  }

  Future<void> _rememberPosition(int page) async {
    _positionChosen = true;
    try {
      await ref.read(userProgressProvider.notifier).rememberPage(page);
    } catch (e) {
      debugPrint('Unable to remember position: $e');
    }
  }

  Future<void> _confirmReading() async {
    final page = _currentPage;
    _positionChosen = true;
    _cancelAutoHide();
    try {
      await ref.read(userProgressProvider.notifier).recordPageRead(page);
      if (!mounted) return;
      _setBarsVisible(false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم احتساب صفحة $page في ورد اليوم')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر حفظ القراءة، حاول مرة أخرى')),
      );
    }
  }

  void _goToPage(
    int pageNumber, {
    int? surahNumber,
    int? ayahNumber,
    bool animate = false,
  }) {
    final clamped = pageNumber.clamp(1, 604);
    final distance = (_viewIndex(clamped) - _viewIndex(_currentPage)).abs();
    final sameSpread = _spread && distance == 0;
    setState(() {
      _currentPage = clamped;
      _revealedAyahs.clear();
      if (surahNumber != null && ayahNumber != null) {
        _highlightedAyahKey = '$surahNumber:$ayahNumber';
      }
    });
    if (_pageController.hasClients) {
      if (animate && (!_spread || distance == 1)) {
        _pageController.animateToPage(
          _viewIndex(clamped),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      } else {
        _pageController.jumpToPage(_viewIndex(clamped));
      }
    }
    ref.read(mushafCurrentPageProvider.notifier).state = clamped;
    if (!_pageController.hasClients || sameSpread) _rememberPosition(clamped);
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
    ref.listen<MushafSelectedAyahState?>(mushafSelectedAyahProvider, (prev, next) {
      if (prev != null && next == null && mounted && _highlightedAyahKey != null) {
        setState(() => _highlightedAyahKey = null);
      }
    });
    final pageBg = palette.background;
    final topSafe = math.max(_lockedTopPadding, 6.0);
    final bottomSafe = math.max(_lockedBottomPadding, 4.0);

    Widget buildPage(BuildContext context, int pageNum) {
      return MushafPageItem(
        key: ValueKey('page_$pageNum'),
        pageNumber: pageNum,
        tabletLandscape: _tabletLandscape,
        twoPages: _spread,
        isDark: isDark,
        palette: palette,
        isFullscreen: false,
        fontSize: fontSize,
        tajweedColorsEnabled: tajweedColorsEnabled,
        audioState: audioState,
        maskingMode: _maskingMode,
        revealedAyahs: _revealedAyahs,
        highlightedAyahKey: _highlightedAyahKey,
        onShowMenus: () {
          _focusPage(pageNum);
          _toggleBars();
        },
        onSurahTap: (activeSurahNum) {
          _cancelAutoHide();
          showSurahPickerSheet(
            context: context,
            palette: palette,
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
            palette: palette,
            juzList: quranData.juzList,
            activeJuzNumber: activeJuzNum,
            isLoading: quranData.isLoading,
            onSelectJuz: (j) => _goToPage(j.startPage),
          );
        },
        onRevealAyah: (ayahNum) {
          _focusPage(pageNum);
          setState(() => _revealedAyahs.add(ayahNum));
        },
        onAyahTap: (ayah, ayahs) {
          _focusPage(pageNum);
          _cancelAutoHide();
          HapticFeedback.mediumImpact();
          setState(() {
            _highlightedAyahKey = '${ayah.surahNumber}:${ayah.numberInSurah}';
          });
          ref.read(mushafSelectedAyahProvider.notifier).state =
              MushafSelectedAyahState(ayah: ayah, pageAyahs: ayahs);
        },
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        backgroundColor: pageBg,
        body: Stack(
          children: [
            // 1. Base Layer: Full-Screen Mushaf PageView (Zero Layout Shift)
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.fromLTRB(MediaQuery.viewPaddingOf(context).left,
                    topSafe, MediaQuery.viewPaddingOf(context).right, bottomSafe),
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _toggleBars,
                  child: PageView.builder(
                    key: ValueKey(_spread),
                    controller: _pageController,
                    itemCount: _spread ? 302 : 604,
                    onPageChanged: (index) {
                      final newPage = !_spread
                          ? index + 1
                          : _viewIndex(_currentPage) == index
                              ? _currentPage
                              : index * 2 + 1;
                      setState(() {
                        _currentPage = newPage;
                        _revealedAyahs.clear();
                      });
                      ref.read(mushafCurrentPageProvider.notifier).state = newPage;
                      if (ref.read(mushafSelectedAyahProvider) != null) {
                        ref.read(mushafSelectedAyahProvider.notifier).state = null;
                      }
                      _rememberPosition(newPage);
                      if (!ref.read(mushafFullscreenProvider)) {
                        _setBarsVisible(false);
                      }
                    },
                    itemBuilder: (context, index) {
                      final pageNum = index + 1;
                      if (!_spread) return buildPage(context, pageNum);
                      final rightPage = index * 2 + 1;
                      Widget side(int number) => Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTap: () {
                            _focusPage(number);
                            _toggleBars();
                          },
                          child: buildPage(context, number),
                        ),
                      );
                      return Row(
                        textDirection: TextDirection.rtl,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          side(rightPage),
                          VerticalDivider(
                            width: 1,
                            thickness: 1,
                            color: palette.ornamentColor.withValues(alpha: 0.4),
                          ),
                          side(rightPage + 1),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),

            if (isBarsVisible)
              Positioned(
                top: topSafe + 66,
                left: 0,
                right: 0,
                child: Center(
                  child: FilledButton.icon(
                    onPressed: _confirmReading,
                    icon: const Icon(Icons.task_alt, size: 18),
                    label: Text('أتممت قراءة صفحة $_currentPage'),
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
    final barBg = isDark ? const Color(0xFF14241D) : AppColors.deepEmerald;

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
          if (_tabletLandscape)
            Flexible(
              child: TextButton.icon(
                key: const ValueKey('tablet_layout_toggle'),
                onPressed: _toggleTabletLayout,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.goldLight,
                  backgroundColor: Colors.white.withValues(alpha: 0.10),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                icon: Icon(_spread ? Icons.crop_portrait : Icons.menu_book, size: 20),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _spread ? 'صفحة واحدة' : 'صفحتان',
                    style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ),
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

  void _showTajweedOptionsSheet(BuildContext context, bool currentlyEnabled) {
    final palette = MushafPaperPalette.of(ref.read(mushafPaperThemeProvider));
    final isDark = palette.isDark;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      backgroundColor: palette.surfaceBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return MushafSheetThemeScope(
          palette: palette,
          child: SafeArea(
            top: false,
            child: DraggableScrollableSheet(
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
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: _MushafInkModeOption(
                              label: 'الأسود الكلاسيكي',
                              subtitle: 'مصحف المدينة',
                              selected: !enabled,
                              palette: palette,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref.read(settingsProvider.notifier).setTajweedColorsEnabled(false);
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _MushafInkModeOption(
                              label: 'تلوين التجويد',
                              subtitle: 'أحكام التلاوة',
                              selected: enabled,
                              palette: palette,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                ref.read(settingsProvider.notifier).setTajweedColorsEnabled(true);
                              },
                            ),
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
          ),
          ),
        );
      },
    );
  }

  void _showMaskingMenu() {
    final palette = MushafPaperPalette.of(ref.read(mushafPaperThemeProvider));
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      backgroundColor: palette.surfaceBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => MushafSheetThemeScope(
        palette: palette,
        child: SafeArea(
          top: false,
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
      ),
    );
  }

  void _showMushafIndexSheet(BuildContext context, QuranDataState quranData) {
    final pageCtrl = TextEditingController(text: '$_currentPage');
    final palette = MushafPaperPalette.of(ref.read(mushafPaperThemeProvider));

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      backgroundColor: palette.surfaceBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => MushafSheetThemeScope(
        palette: palette,
        child: SafeArea(
          top: false,
          child: DraggableScrollableSheet(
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
      ),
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

class _MushafInkModeOption extends StatelessWidget {
  final String label;
  final String subtitle;
  final bool selected;
  final MushafPaperPalette palette;
  final VoidCallback onTap;

  const _MushafInkModeOption({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? palette.ornamentColor.withValues(alpha: palette.isDark ? 0.18 : 0.14)
          : palette.background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.gold : palette.surfaceBorder,
              width: selected ? 1.6 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: selected ? palette.accentColor : palette.textColor,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 10.5,
                  color: palette.subtleText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
