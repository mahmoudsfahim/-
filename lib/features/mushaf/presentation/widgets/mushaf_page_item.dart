import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/audio_player_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/tajweed_parser.dart';
import '../../../../core/widgets/responsive_container.dart';
import '../../../../core/widgets/state_views.dart';
import '../../data/mushaf_lines_repository.dart';
import '../../data/qcf_font_service.dart';
import '../../data/qcf_lines_repository.dart';
import '../../data/quran_repository.dart';
import '../../domain/models/ayah.dart';
import 'mushaf_wahy_widgets.dart';

enum MaskingMode { normal, firstWord, fullyMasked }

class MushafPageItem extends ConsumerStatefulWidget {
  final int pageNumber;
  final bool isDark;
  final MushafPaperPalette palette;
  final bool isFullscreen;
  final bool tabletLandscape;
  final bool twoPages;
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

  const MushafPageItem({
    super.key,
    required this.pageNumber,
    required this.isDark,
    required this.palette,
    this.isFullscreen = false,
    this.tabletLandscape = false,
    this.twoPages = false,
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
  ConsumerState<MushafPageItem> createState() => _MushafPageItemState();
}

class _MushafPageBundle {
  final MushafPageData pageData;
  final Map<int, List<MushafLineToken>> pageLines;
  final Map<int, List<QcfLineToken>> qcfLines;

  const _MushafPageBundle({
    required this.pageData,
    required this.pageLines,
    required this.qcfLines,
  });
}

class _MushafPageItemState extends ConsumerState<MushafPageItem> {
  late Future<_MushafPageBundle> _pageFuture;
  final List<GestureRecognizer> _recognizers = [];
  String? _qcfPageFamily;
  String? _qcfBasmalahFamily;
  QcfInkVariant? _requestedVariant;
  String? _lastWideTarget;

  // Keep search results and recitation visible in the tall, zoomed page.
  // Do not move the horizontal pager or interrupt manual scrolling on rebuild.
  void _followWideTarget(BuildContext target, String key) {
    if (_lastWideTarget == key) return;
    _lastWideTarget = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !target.mounted || _lastWideTarget != key) return;
      final vertical = Scrollable.maybeOf(target, axis: Axis.vertical);
      final box = target.findRenderObject();
      if (vertical == null || box is! RenderBox || !box.attached) return;
      final viewport = vertical.context.findRenderObject();
      if (viewport is! RenderBox || !viewport.attached) return;
      final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      final bottom = box.localToGlobal(Offset(0, box.size.height), ancestor: viewport).dy;
      if (top >= 0 && bottom <= viewport.size.height) return;
      vertical.position.ensureVisible(
        box,
        alignment: 0.28,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    _loadPage();
    _syncAndLoadQcfFonts();
  }

  @override
  void didUpdateWidget(covariant MushafPageItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.tabletLandscape || widget.twoPages ||
        widget.pageNumber != oldWidget.pageNumber) {
      _lastWideTarget = null;
    }
    if (oldWidget.pageNumber != widget.pageNumber) {
      _loadPage();
      _syncAndLoadQcfFonts();
    } else if (oldWidget.isDark != widget.isDark ||
        oldWidget.tajweedColorsEnabled != widget.tajweedColorsEnabled) {
      _syncAndLoadQcfFonts();
    }
  }

  void _syncAndLoadQcfFonts() {
    final qcfService = ref.read(qcfFontServiceProvider);
    final variant = QcfInkVariant.resolve(
      isDark: widget.isDark,
      tajweedEnabled: widget.tajweedColorsEnabled,
    );
    _requestedVariant = variant;

    final syncPage = qcfService.getLoadedFamilySync(widget.pageNumber, variant);
    final syncBasmalah = qcfService.getLoadedFamilySync(1, variant);
    _qcfPageFamily = syncPage;
    _qcfBasmalahFamily = syncBasmalah;

    if (syncPage == null || syncBasmalah == null) {
      unawaited(() async {
        final loadedPage = syncPage ??
            await qcfService.ensurePageFont(widget.pageNumber, variant);
        final loadedBasmalah = syncBasmalah ??
            await qcfService.ensurePageFont(1, variant);
        if (!mounted || _requestedVariant != variant) return;
        if (loadedPage != _qcfPageFamily || loadedBasmalah != _qcfBasmalahFamily) {
          setState(() {
            _qcfPageFamily = loadedPage;
            _qcfBasmalahFamily = loadedBasmalah;
          });
        }
        qcfService.prefetchNeighbors(widget.pageNumber, variant);
      }());
    } else {
      qcfService.prefetchNeighbors(widget.pageNumber, variant);
    }
  }

  void _loadPage() {
    _pageFuture = Future.wait([
      ref.read(quranRepositoryProvider).getPageData(widget.pageNumber),
      ref.read(mushafLinesRepositoryProvider).getPageLines(widget.pageNumber),
      ref.read(qcfLinesRepositoryProvider).getPageLines(widget.pageNumber),
    ]).then(
      (results) => _MushafPageBundle(
        pageData: results[0] as MushafPageData,
        pageLines: results[1] as Map<int, List<MushafLineToken>>,
        qcfLines: results[2] as Map<int, List<QcfLineToken>>,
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
        final qcfLines = bundle?.qcfLines ?? const <int, List<QcfLineToken>>{};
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
        final useQcfActive = _qcfPageFamily != null && qcfLines.isNotEmpty;
        final hasLineData = useQcfActive ? qcfLines.isNotEmpty : pageLines.isNotEmpty;
        final useScrollFallback = !hasLineData ||
            (!widget.tabletLandscape && widget.fontSize >= 28.0);

        return Container(
          color: widget.palette.background,
          child: ResponsiveContainer(
            maxWidth: widget.tabletLandscape ? double.infinity : 640,
            applyAdaptiveHorizontalPadding: false,
            child: Column(
              children: [
                // Classic Madinah Top Margin (Juz/Hizb on RTL right, Surah name on RTL left)
                _buildPageHeader(pageData, widget.isDark),

                // Classic 15-Line Madinah Paper Surface: uniform bold edge-to-edge layout on all 604 pages
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final innerHPad = (constraints.maxWidth * 0.018).clamp(6.0, 8.0);
                      if (widget.tabletLandscape && !widget.twoPages && hasLineData) {
                        // Scale one complete Madinah page uniformly. Keep the original
                        // glyph proportions, line breaks and tap regions together.
                        final inset = constraints.maxWidth * 0.023;
                        final width = constraints.maxWidth - inset * 2;
                        const paperWidth = 620.0;
                        const paperHeight = 810.0;
                        return SingleChildScrollView(
                          key: PageStorageKey('tablet_page_${widget.pageNumber}'),
                          padding: EdgeInsets.symmetric(horizontal: inset),
                          child: SizedBox(
                            width: width,
                            height: width * paperHeight / paperWidth,
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: SizedBox(
                                width: paperWidth,
                                height: paperHeight,
                                child: _buildMadinah15LinePage(
                                  pageData: pageData,
                                  pageLines: pageLines,
                                  qcfLines: qcfLines,
                                  qcfPageFamily: _qcfPageFamily,
                                  qcfBasmalahFamily: _qcfBasmalahFamily,
                                  maxWidth: paperWidth,
                                  maxHeight: paperHeight,
                                  isDark: widget.isDark,
                                  audioState: widget.audioState,
                                ),
                              ),
                            ),
                          ),
                        );
                      }
                      // Keep the header and footer fixed while short screens scroll.
                      if (!useScrollFallback && constraints.maxHeight < 15 * 32) {
                        final width = constraints.maxWidth - 2 * innerHPad;
                        final height = 15 * (width / 12).clamp(32.0, 56.0);
                        return SingleChildScrollView(
                          padding: EdgeInsets.symmetric(horizontal: innerHPad),
                          child: SizedBox(
                            height: height,
                            child: _buildMadinah15LinePage(
                              pageData: pageData, pageLines: pageLines,
                              qcfLines: qcfLines, qcfPageFamily: _qcfPageFamily,
                              qcfBasmalahFamily: _qcfBasmalahFamily,
                              maxWidth: width, maxHeight: height,
                              isDark: widget.isDark, audioState: widget.audioState,
                            ),
                          ),
                        );
                      }
                      return Padding(
                        padding: EdgeInsets.fromLTRB(innerHPad, 2, innerHPad, 2),
                        child: useScrollFallback
                            ? LayoutBuilder(
                                builder: (context, innerConstraints) => SingleChildScrollView(
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight: innerConstraints.maxHeight,
                                    ),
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
                                builder: (context, innerConstraints) => _buildMadinah15LinePage(
                                  pageData: pageData,
                                  pageLines: pageLines,
                                  qcfLines: qcfLines,
                                  qcfPageFamily: _qcfPageFamily,
                                  qcfBasmalahFamily: _qcfBasmalahFamily,
                                  maxWidth: innerConstraints.maxWidth,
                                  maxHeight: innerConstraints.maxHeight,
                                  isDark: widget.isDark,
                                  audioState: widget.audioState,
                                ),
                              ),
                      );
                    },
                  ),
                ),

                // Classic centered Bottom Page Number (constant height -> Zero Layout Shift)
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
    required Map<int, List<QcfLineToken>> qcfLines,
    required String? qcfPageFamily,
    required String? qcfBasmalahFamily,
    required double maxWidth,
    required double maxHeight,
    required bool isDark,
    required QuranAudioState audioState,
  }) {
    final bool useQcf = qcfPageFamily != null && qcfLines.isNotEmpty;

    final Map<String, Ayah> ayahByKey = {
      for (final a in pageData.ayahs) '${a.surahNumber}:${a.numberInSurah}': a,
    };

    final Map<String, List<List<TajweedSegment>>> tajweedSegmentsByKey = {};
    if (!useQcf && widget.tajweedColorsEnabled) {
      for (final a in pageData.ayahs) {
        tajweedSegmentsByKey['${a.surahNumber}:${a.numberInSurah}'] =
            TajweedWordMapper.extractWordSegments(a);
      }
    }

    bool lineHasTokens(int ln) => useQcf
        ? (qcfLines[ln]?.isNotEmpty ?? false)
        : (pageLines[ln]?.isNotEmpty ?? false);

    // Identify Surah Header & Basmalah blank slots (lines 1..15)
    final Map<int, ({int surahNumber, String surahName})> surahBannerAt = {};
    final Set<int> basmalahAt = {};
    final Map<int, ({int surahNumber, String surahName})> combinedSurahBasmalahAt = {};

    for (int ln = 1; ln <= 15; ln++) {
      final int count = useQcf
          ? (qcfLines[ln]?.length ?? 0)
          : (pageLines[ln]?.length ?? 0);
      if (count == 0) continue;

      for (int idx = 0; idx < count; idx++) {
        final String ayahKey = useQcf
            ? qcfLines[ln]![idx].ayahKey
            : pageLines[ln]![idx].ayahKey;
        final int wordIndex = useQcf
            ? qcfLines[ln]![idx].wordIndex
            : pageLines[ln]![idx].wordIndex;

        if (ayahKey.endsWith(':1') && wordIndex == 0) {
          final surahNum = int.tryParse(ayahKey.split(':')[0]) ?? 1;
          final surahName = ayahByKey[ayahKey]?.surahName ?? pageData.primarySurahName;
          final surahInfo = (surahNumber: surahNum, surahName: surahName);
          final prev1Empty = ln - 1 >= 1 &&
              !lineHasTokens(ln - 1) &&
              !surahBannerAt.containsKey(ln - 1) &&
              !basmalahAt.contains(ln - 1);
          final prev2Empty = ln - 2 >= 1 &&
              !lineHasTokens(ln - 2) &&
              !surahBannerAt.containsKey(ln - 2) &&
              !basmalahAt.contains(ln - 2);

          if (surahNum != 1 && surahNum != 9 && prev1Empty && prev2Empty) {
            surahBannerAt[ln - 2] = surahInfo;
            basmalahAt.add(ln - 1);
          } else if (prev1Empty) {
            if (surahNum != 1 && surahNum != 9) {
              combinedSurahBasmalahAt[ln - 1] = surahInfo;
            } else {
              surahBannerAt[ln - 1] = surahInfo;
            }
          }
          break;
        }
      }
    }

    final isIntroPage = pageData.pageNumber <= 2;
    final List<int> activeLines = [];
    for (int ln = 1; ln <= 15; ln++) {
      if (!isIntroPage ||
          lineHasTokens(ln) ||
          surahBannerAt.containsKey(ln) ||
          basmalahAt.contains(ln) ||
          combinedSurahBasmalahAt.containsKey(ln)) {
        activeLines.add(ln);
      }
    }

    int flexForLine(int ln) {
      if (combinedSurahBasmalahAt.containsKey(ln)) return 20;
      if (surahBannerAt.containsKey(ln)) return 12;
      return 10;
    }

    final int totalFlex = isIntroPage
        ? ((activeLines.isEmpty ? 15 : activeLines.length) + 2) * 10
        : [for (int ln = 1; ln <= 15; ln++) flexForLine(ln)].fold(0, (a, b) => a + b);

    final slotHeight = (maxHeight * 10 / (totalFlex > 0 ? totalFlex : 150)).clamp(20.0, 84.0);
    // Bold, large QCF V4 (and UthmanicHafs Bold fallback) sizing across all 604 pages:
    // keep text layout box strictly within slotHeight so FittedBox never compresses line width inward.
    final isTablet = maxWidth >= 500;
    final sizeFactor = (widget.fontSize / 20.5).clamp(0.92, 1.15);
    final widthIdealSize = useQcf
        ? (maxWidth / 12.2).clamp(24.0, isTablet ? 38.0 : 34.0)
        : (maxWidth / 13.8).clamp(22.0, isTablet ? 35.0 : 27.5);
    final qcfLineHeight = 1.38;
    final maxFontBySlotHeight = useQcf
        ? (slotHeight / 1.42).clamp(16.0, 36.0)
        : ((slotHeight - 1.0) / 1.64).clamp(15.0, 35.0);
    final rawBaseFontSize = math
        .min(widthIdealSize * sizeFactor, maxFontBySlotHeight)
        .clamp(15.0, isTablet ? 36.0 : 34.0);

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

    const quranFontFallback = ['AmiriQuran', 'Amiri'];
    final wordMeasureStyle = useQcf
        ? TextStyle(
            fontFamily: qcfPageFamily,
            fontSize: rawBaseFontSize,
            height: qcfLineHeight,
          )
        : TextStyle(
            fontFamily: 'UthmanicHafs',
            fontFamilyFallback: quranFontFallback,
            fontSize: rawBaseFontSize,
            fontWeight: FontWeight.bold,
            height: 1.64,
          );
    final medallionMeasureSize = (rawBaseFontSize * 0.96).clamp(18.0, 29.0) + 3.0;
    double widestLine = 0;
    for (final ln in activeLines) {
      if (surahBannerAt.containsKey(ln) ||
          basmalahAt.contains(ln) ||
          combinedSurahBasmalahAt.containsKey(ln)) {
        continue;
      }
      if (useQcf) {
        final qTokens = qcfLines[ln];
        if (qTokens == null || qTokens.isEmpty) continue;
        double w = (qTokens.length - 1) * rawBaseFontSize * 0.08;
        for (final t in qTokens) {
          w += measureWidth(t.codeV2, wordMeasureStyle);
        }
        if (w > widestLine) widestLine = w;
      } else {
        final lineTokens = pageLines[ln];
        if (lineTokens == null || lineTokens.isEmpty) continue;
        double w = (lineTokens.length - 1) * rawBaseFontSize * 0.16;
        for (final t in lineTokens) {
          w += t.isEndMarker
              ? medallionMeasureSize
              : measureWidth(t.text, wordMeasureStyle);
        }
        if (w > widestLine) widestLine = w;
      }
    }
    final pageScale = widestLine > maxWidth ? (maxWidth * 0.995 / widestLine) : 1.0;
    final baseFontSize = rawBaseFontSize * pageScale;
    final defaultColor = widget.palette.textColor;

    Widget buildBasmalahWidget(double targetFontSize) {
      if (qcfBasmalahFamily != null) {
        return Text(
          '\uFC41 \uFC42 \uFC43 \uFC44',
          textDirection: TextDirection.rtl,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            fontFamily: qcfBasmalahFamily,
            fontSize: targetFontSize,
            color: defaultColor,
            height: 1.45,
          ),
        );
      }
      return Text(
        'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
        textDirection: TextDirection.rtl,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontFamily: 'UthmanicHafs',
          fontFamilyFallback: quranFontFallback,
          fontSize: targetFontSize,
          fontWeight: FontWeight.bold,
          color: defaultColor,
          height: 1.45,
        ),
      );
    }

    final playing = audioState.isPlaying ? audioState.currentAyah : null;
    final target = widget.tabletLandscape && !widget.twoPages
        ? (playing != null && playing.page == widget.pageNumber
            ? '${playing.surahNumber}:${playing.numberInSurah}'
            : widget.highlightedAyahKey)
        : null;
    if (target == null) _lastWideTarget = null;
    bool foundTarget = false;

    Widget buildSlot(int ln) {
      if (combinedSurahBasmalahAt.containsKey(ln)) {
        final info = combinedSurahBasmalahAt[ln]!;
        final combinedSlotHeight = (maxHeight * flexForLine(ln) / totalFlex).clamp(36.0, 108.0);
        final bannerHeight = combinedSlotHeight * 0.52;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 52,
              child: _buildCompactSurahBanner(
                info.surahName,
                info.surahNumber,
                isDark,
                bannerHeight,
              ),
            ),
            Expanded(
              flex: 48,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: buildBasmalahWidget(
                    (baseFontSize * 0.96).clamp(15.0, 26.0),
                  ),
                ),
              ),
            ),
          ],
        );
      }

      if (surahBannerAt.containsKey(ln)) {
        final info = surahBannerAt[ln]!;
        final bannerHeight = isIntroPage
            ? slotHeight
            : (maxHeight * flexForLine(ln) / totalFlex).clamp(24.0, 84.0);
        return _buildCompactSurahBanner(
          info.surahName,
          info.surahNumber,
          isDark,
          bannerHeight,
        );
      }

      if (basmalahAt.contains(ln)) {
        return Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: buildBasmalahWidget(
              (baseFontSize * 1.0).clamp(15.0, 27.0),
            ),
          ),
        );
      }

      final qTokens = useQcf ? qcfLines[ln] : null;
      final fallbackTokens = useQcf ? null : pageLines[ln];
      final int lineCount = qTokens?.length ?? fallbackTokens?.length ?? 0;
      if (lineCount == 0) {
        return const SizedBox.shrink();
      }

      final nextEmptyOrBanner = ln < 15 &&
          (!lineHasTokens(ln + 1) ||
              surahBannerAt.containsKey(ln + 1) ||
              combinedSurahBasmalahAt.containsKey(ln + 1));
      final shouldCenter = isIntroPage ||
          lineCount <= 2 ||
          (nextEmptyOrBanner && lineCount <= 6);

      final List<Widget> tokenWidgets = [];
      final List<_AyahBandSlot?> slotBands = [];
      for (int i = 0; i < lineCount; i++) {
        final String ayahKey = useQcf ? qTokens![i].ayahKey : fallbackTokens![i].ayahKey;
        final int wordIndex = useQcf ? qTokens![i].wordIndex : fallbackTokens![i].wordIndex;
        final bool isEndMarker = useQcf ? qTokens![i].isEndMarker : fallbackTokens![i].isEndMarker;
        final ayah = ayahByKey[ayahKey];
        final isPlaying = ayah != null && audioState.currentAyah?.number == ayah.number;
        final isHighlighted = widget.highlightedAyahKey == ayahKey;
        final isRevealed = ayah != null && widget.revealedAyahs.contains(ayah.number);

        void handleSingleTap() {
          if (widget.maskingMode != MaskingMode.normal && !isRevealed && ayah != null) {
            widget.onRevealAyah(ayah.number);
            return;
          }
          widget.onShowMenus?.call();
        }

        void handleLongPress() {
          if (ayah == null) return;
          if (widget.maskingMode != MaskingMode.normal && !isRevealed) {
            widget.onRevealAyah(ayah.number);
            return;
          }
          widget.onAyahTap(ayah, pageData.ayahs);
        }

        final highlightBg = isPlaying
            ? widget.palette.playingHighlight
            : (isHighlighted ? widget.palette.selectionHighlight : null);
        final _AyahBandSlot? currentBand =
            highlightBg != null ? (ayahKey: ayahKey, color: highlightBg) : null;

        Widget child;
        if (useQcf) {
          final qToken = qTokens![i];
          if (widget.maskingMode == MaskingMode.fullyMasked && !isRevealed && !isEndMarker) {
            child = Text(
              '••••',
              style: TextStyle(
                fontFamily: 'UthmanicHafs',
                fontFamilyFallback: quranFontFallback,
                fontSize: baseFontSize,
                fontWeight: FontWeight.bold,
                color: AppColors.gold.withValues(alpha: 0.45),
                height: 1.64,
              ),
            );
          } else if (widget.maskingMode == MaskingMode.firstWord &&
              !isRevealed &&
              !isEndMarker &&
              wordIndex > 0) {
            child = Text(
              '••••',
              style: TextStyle(
                fontFamily: 'UthmanicHafs',
                fontFamilyFallback: quranFontFallback,
                fontSize: baseFontSize,
                fontWeight: FontWeight.bold,
                color: AppColors.gold.withValues(alpha: 0.45),
                height: 1.64,
              ),
            );
          } else {
            child = Text(
              qToken.codeV2,
              textDirection: TextDirection.rtl,
              textHeightBehavior: const TextHeightBehavior(
                applyHeightToFirstAscent: false,
                applyHeightToLastDescent: false,
              ),
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontFamily: qcfPageFamily,
                fontSize: baseFontSize,
                color: defaultColor,
                height: qcfLineHeight,
              ),
            );
          }
        } else {
          final token = fallbackTokens![i];
          if (token.isEndMarker) {
            child = MadinahAyahMedallion(
              numberText: token.text,
              baseFontSize: baseFontSize,
              ornamentColor: widget.palette.ornamentColor,
              textColor: defaultColor,
              isHighlighted: isPlaying || isHighlighted,
            );
          } else if (widget.maskingMode == MaskingMode.fullyMasked && !isRevealed) {
            child = Text(
              '••••',
              style: TextStyle(
                fontFamily: 'UthmanicHafs',
                fontFamilyFallback: quranFontFallback,
                fontSize: baseFontSize,
                fontWeight: FontWeight.bold,
                color: AppColors.gold.withValues(alpha: 0.45),
                height: 1.64,
              ),
            );
          } else if (widget.maskingMode == MaskingMode.firstWord &&
              !isRevealed &&
              token.wordIndex > 0) {
            child = Text(
              '••••',
              style: TextStyle(
                fontFamily: 'UthmanicHafs',
                fontFamilyFallback: quranFontFallback,
                fontSize: baseFontSize,
                fontWeight: FontWeight.bold,
                color: AppColors.gold.withValues(alpha: 0.45),
                height: 1.64,
              ),
            );
          } else {
            final baseStyle = TextStyle(
              fontFamily: 'UthmanicHafs',
              fontFamilyFallback: quranFontFallback,
              fontSize: baseFontSize,
              fontWeight: FontWeight.bold,
              color: defaultColor,
              height: 1.64,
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
              textHeightBehavior: const TextHeightBehavior(
                applyHeightToFirstAscent: false,
                applyHeightToLastDescent: false,
              ),
              maxLines: 1,
              softWrap: false,
            );
          }
        }

        if (!foundTarget && target == ayahKey) {
          foundTarget = true;
          final content = child;
          child = Builder(builder: (tokenContext) {
            _followWideTarget(tokenContext, ayahKey);
            return content;
          });
        }
        tokenWidgets.add(
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: handleSingleTap,
            onLongPress: handleLongPress,
            child: useQcf
                ? child
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1),
                    child: child,
                  ),
          ),
        );
        slotBands.add(currentBand);

        if (shouldCenter && i < lineCount - 1) {
          final nextAyahKey = useQcf ? qTokens![i + 1].ayahKey : fallbackTokens![i + 1].ayahKey;
          final nextSameBand = currentBand != null && nextAyahKey == currentBand.ayahKey;
          tokenWidgets.add(SizedBox(width: baseFontSize * 0.28));
          slotBands.add(nextSameBand ? currentBand : null);
        }
      }

      if (shouldCenter) {
        return Align(
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: _LineAyahHighlightBand(
              slotBands: slotBands,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                textDirection: TextDirection.rtl,
                children: tokenWidgets,
              ),
            ),
          ),
        );
      }

      return SizedBox(
        width: double.infinity,
        child: FittedBox(
          fit: BoxFit.fitWidth,
          alignment: Alignment.center,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: maxWidth),
            child: _LineAyahHighlightBand(
              slotBands: slotBands,
              child: Row(
                mainAxisSize: MainAxisSize.max,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                textDirection: TextDirection.rtl,
                children: tokenWidgets,
              ),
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

  Widget _buildCompactSurahBanner(
    String surahName,
    int surahNumber,
    bool isDark,
    double availableHeight,
  ) {
    return WahySurahHeaderOrnament(
      surahName: surahName,
      surahNumber: surahNumber,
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
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            textDirection: TextDirection.rtl,
            children: [
              // Right (RTL start): Classic Madinah Juz & Hizb info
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
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: p.subtleText,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Left (RTL end): Classic Madinah Surah name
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
                      textAlign: TextAlign.end,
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
              toArabicIndicDigits(page.pageNumber),
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 13.5,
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
        widgets.add(_buildSurahBanner(firstAyah.surahName, firstAyah.surahNumber, isDark));

        // Basmalah rendered once cleanly above Ayah 1 (for Surahs other than Fatihah & Tawbah)
        if (firstAyah.surahNumber != 9 && firstAyah.surahNumber != 1) {
          widgets.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Center(
                child: Text(
                  'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
                  textDirection: TextDirection.rtl,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: 'UthmanicHafs',
                    fontFamilyFallback: const ['AmiriQuran', 'Amiri'],
                    fontSize: (fontSize * 0.96).clamp(18.0, 28.0),
                    fontWeight: FontWeight.bold,
                    color: widget.palette.textColor,
                    height: 1.55,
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

        final GestureRecognizer recognizer = (widget.maskingMode != MaskingMode.normal && !isRevealed)
            ? (TapGestureRecognizer()..onTap = () => widget.onRevealAyah(ayah.number))
            : (LongPressGestureRecognizer()
              ..onLongPress = () => widget.onAyahTap(ayah, ayahs));
        _recognizers.add(recognizer);

        final Paint? highlightPaint = (isPlaying || isHighlighted)
            ? (Paint()
              ..color = AppColors.gold.withValues(alpha: isPlaying ? 0.28 : 0.16))
            : null;

        final baseTextStyle = TextStyle(
          fontFamily: 'UthmanicHafs',
          fontFamilyFallback: const ['AmiriQuran', 'Amiri'],
          fontSize: fontSize,
          fontWeight: FontWeight.bold,
          height: 1.68,
          background: highlightPaint,
          color: widget.palette.textColor,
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
              text: TajweedParser.sanitizeUthmaniGlyphs(ayah.text),
              style: baseTextStyle,
              recognizer: recognizer,
            ),
          );
        }

        // Golden Ayah end medallion (tap-accessible)
        groupSpans.add(const TextSpan(text: ' '));
        groupSpans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: GestureDetector(
              onTap: widget.onShowMenus,
              onLongPress: () => widget.onAyahTap(ayah, ayahs),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: MadinahAyahMedallion(
                  numberText: '${ayah.numberInSurah}',
                  baseFontSize: fontSize,
                  ornamentColor: widget.palette.ornamentColor,
                  textColor: widget.palette.textColor,
                  isHighlighted: isPlaying || isHighlighted,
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

  Widget _buildSurahBanner(String surahName, int surahNumber, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SizedBox(
        height: 44,
        child: WahySurahHeaderOrnament(
          surahName: surahName,
          surahNumber: surahNumber,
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

typedef _AyahBandSlot = ({String ayahKey, Color color});

/// Paints continuous seamless background highlight strips behind contiguous
/// highlighted/playing words of the same Ayah on a single line `Row`, with
/// rounded corners only at the outer start and end of each segment.
class _LineAyahHighlightBand extends SingleChildRenderObjectWidget {
  final List<_AyahBandSlot?> slotBands;

  const _LineAyahHighlightBand({
    required this.slotBands,
    required super.child,
  });

  @override
  _RenderLineAyahHighlightBand createRenderObject(BuildContext context) {
    return _RenderLineAyahHighlightBand(slotBands: slotBands);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderLineAyahHighlightBand renderObject,
  ) {
    renderObject.slotBands = slotBands;
  }
}

class _RenderLineAyahHighlightBand extends RenderProxyBox {
  List<_AyahBandSlot?> _slotBands;

  _RenderLineAyahHighlightBand({required List<_AyahBandSlot?> slotBands})
      : _slotBands = slotBands;

  set slotBands(List<_AyahBandSlot?> value) {
    if (_listEquals(_slotBands, value)) return;
    _slotBands = value;
    markNeedsPaint();
  }

  static bool _listEquals(List<_AyahBandSlot?> a, List<_AyahBandSlot?> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final RenderBox? row = child;
    if (row is RenderFlex && _slotBands.any((b) => b != null)) {
      final List<Rect> childRects = [];
      RenderBox? flexChild = row.firstChild;
      while (flexChild != null) {
        final pd = flexChild.parentData;
        final childOffset = pd is FlexParentData ? pd.offset : Offset.zero;
        childRects.add(
          Rect.fromLTWH(
            offset.dx + childOffset.dx,
            offset.dy + childOffset.dy,
            flexChild.size.width,
            flexChild.size.height,
          ),
        );
        flexChild = row.childAfter(flexChild);
      }

      final int len = math.min(_slotBands.length, childRects.length);
      final Paint paint = Paint()..style = PaintingStyle.fill;
      int i = 0;
      while (i < len) {
        final band = _slotBands[i];
        if (band == null) {
          i++;
          continue;
        }
        int j = i;
        while (j + 1 < len && _slotBands[j + 1] == band) {
          j++;
        }
        final Rect rFirst = childRects[i];
        final Rect rLast = childRects[j];
        final double left = math.max(
          offset.dx - 2.0,
          math.min(rFirst.left, rLast.left) - 2.5,
        );
        final double right = math.min(
          offset.dx + size.width + 2.0,
          math.max(rFirst.right, rLast.right) + 2.5,
        );
        final double top = offset.dy + 1.0;
        final double bottom = offset.dy + size.height - 1.0;
        if (right > left && bottom > top) {
          paint.color = band.color;
          context.canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(left, top, right, bottom),
              const Radius.circular(6.0),
            ),
            paint,
          );
        }
        i = j + 1;
      }
    }
    super.paint(context, offset);
  }
}
