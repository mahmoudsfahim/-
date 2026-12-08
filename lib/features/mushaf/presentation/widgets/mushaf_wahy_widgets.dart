import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/services/audio_player_service.dart';
import '../../../../core/services/user_progress_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/quran_repository.dart';
import '../../domain/models/ayah.dart';

/// Tracks the active Mushaf page (1..604) so unified overlays in MainScaffold can recite it.
final mushafCurrentPageProvider = StateProvider<int>((ref) => 1);

/// Tracks the currently selected Ayah in MushafScreen for the unified quick action bar.
class MushafSelectedAyahState {
  final Ayah ayah;
  final List<Ayah> pageAyahs;

  const MushafSelectedAyahState({
    required this.ayah,
    required this.pageAyahs,
  });
}

final mushafSelectedAyahProvider =
    StateProvider<MushafSelectedAyahState?>((ref) => null);

/// Four eye-friendly reading paper themes inspired by Wahy Mushaf.
enum MushafPaperTheme {
  warmPaper,
  pureWhite,
  darkSlate,
  amoledBlack,
}

class MushafPaperPalette {
  final MushafPaperTheme theme;
  final String label;
  final Color background;
  final Color surfaceBg;
  final Color surfaceBorder;
  final Color textColor;
  final Color subtleText;
  final Color ornamentColor;
  final Color accentColor;
  final Color selectionHighlight;
  final Color playingHighlight;
  final Color headerPillBg;
  final bool isDark;

  const MushafPaperPalette({
    required this.theme,
    required this.label,
    required this.background,
    required this.surfaceBg,
    required this.surfaceBorder,
    required this.textColor,
    required this.subtleText,
    required this.ornamentColor,
    required this.accentColor,
    required this.selectionHighlight,
    required this.playingHighlight,
    required this.headerPillBg,
    required this.isDark,
  });

  static MushafPaperPalette of(MushafPaperTheme theme) {
    switch (theme) {
      case MushafPaperTheme.warmPaper:
        return MushafPaperPalette(
          theme: theme,
          label: 'ورقي دافئ',
          background: const Color(0xFFFAF4E6),
          surfaceBg: const Color(0xFFFFFDF8),
          surfaceBorder: const Color(0xFFB58E43).withValues(alpha: 0.42),
          textColor: const Color(0xFF1E1912),
          subtleText: const Color(0xFF6B5F4E),
          ornamentColor: const Color(0xFFB58E43),
          accentColor: const Color(0xFF114232),
          selectionHighlight: const Color(0xFFC5A059).withValues(alpha: 0.18),
          playingHighlight: const Color(0xFF114232).withValues(alpha: 0.16),
          headerPillBg: const Color(0xFFC5A059).withValues(alpha: 0.11),
          isDark: false,
        );
      case MushafPaperTheme.pureWhite:
        return MushafPaperPalette(
          theme: theme,
          label: 'أبيض ناصع',
          background: const Color(0xFFFFFFFF),
          // Distinct soft pearl-emerald tint so bars/cards never look white-on-white
          surfaceBg: const Color(0xFFF3F6F4),
          surfaceBorder: const Color(0xFF0F3D2E).withValues(alpha: 0.22),
          textColor: const Color(0xFF141414),
          subtleText: const Color(0xFF5A6266),
          ornamentColor: const Color(0xFF9E7B2F),
          accentColor: const Color(0xFF0F3D2E),
          selectionHighlight: const Color(0xFF114232).withValues(alpha: 0.14),
          playingHighlight: const Color(0xFFC5A059).withValues(alpha: 0.18),
          headerPillBg: const Color(0xFF114232).withValues(alpha: 0.07),
          isDark: false,
        );
      case MushafPaperTheme.darkSlate:
        return MushafPaperPalette(
          theme: theme,
          label: 'ليلي مريح',
          background: const Color(0xFF1A2226),
          surfaceBg: const Color(0xFF222D32),
          surfaceBorder: const Color(0xFFCFA958).withValues(alpha: 0.38),
          textColor: const Color(0xFFE6ECEF),
          subtleText: const Color(0xFF99A9B2),
          ornamentColor: const Color(0xFFCFA958),
          accentColor: const Color(0xFFE2BE6E),
          selectionHighlight: const Color(0xFFD9B664).withValues(alpha: 0.18),
          playingHighlight: const Color(0xFF4CA67C).withValues(alpha: 0.20),
          headerPillBg: const Color(0xFFCFA958).withValues(alpha: 0.12),
          isDark: true,
        );
      case MushafPaperTheme.amoledBlack:
        return MushafPaperPalette(
          theme: theme,
          label: 'ليلي AMOLED',
          background: const Color(0xFF000000),
          // Elevated charcoal card surface so controls stand out clearly on pure black
          surfaceBg: const Color(0xFF141917),
          surfaceBorder: const Color(0xFFCBA656).withValues(alpha: 0.45),
          textColor: const Color(0xFFE6ECE9),
          subtleText: const Color(0xFF949F9B),
          ornamentColor: const Color(0xFFCBA656),
          accentColor: const Color(0xFFE2BE6E),
          selectionHighlight: const Color(0xFFD8B563).withValues(alpha: 0.18),
          playingHighlight: const Color(0xFF4CA67C).withValues(alpha: 0.22),
          headerPillBg: const Color(0xFFCBA656).withValues(alpha: 0.14),
          isDark: true,
        );
    }
  }
}

class MushafPaperThemeNotifier extends StateNotifier<MushafPaperTheme> {
  static const _prefsKey = 'mushaf_paper_theme_v1';

  MushafPaperThemeNotifier() : super(MushafPaperTheme.warmPaper) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final idx = prefs.getInt(_prefsKey);
      if (idx != null && idx >= 0 && idx < MushafPaperTheme.values.length) {
        state = MushafPaperTheme.values[idx];
      }
    } catch (_) {}
  }

  Future<void> setTheme(MushafPaperTheme theme) async {
    state = theme;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefsKey, theme.index);
    } catch (_) {}
  }
}

final mushafPaperThemeProvider =
    StateNotifierProvider<MushafPaperThemeNotifier, MushafPaperTheme>(
  (ref) => MushafPaperThemeNotifier(),
);

/// Opens the 4-theme selector sheet on the ROOT navigator so it always renders
/// cleanly above JoodNavigationBar and MushafAudioBar without any Z-index overlap.
Future<void> showMushafPaperThemeSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return Consumer(
        builder: (context, ref, _) {
          final currentTheme = ref.watch(mushafPaperThemeProvider);
          final palette = MushafPaperPalette.of(currentTheme);

          return SafeArea(
            top: false,
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
              decoration: BoxDecoration(
                color: palette.surfaceBg,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: palette.surfaceBorder, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: palette.isDark ? 0.5 : 0.22),
                    blurRadius: 22,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: palette.subtleText.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.auto_stories_rounded, color: palette.ornamentColor, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'مظهر ورق المصحف',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: palette.textColor,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.close_rounded, size: 20, color: palette.subtleText),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: MushafPaperTheme.values.map((t) {
                      final p = MushafPaperPalette.of(t);
                      final selected = t == currentTheme;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref.read(mushafPaperThemeProvider.notifier).setTheme(t);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                              decoration: BoxDecoration(
                                color: p.background,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: selected
                                      ? AppColors.gold
                                      : p.ornamentColor.withValues(alpha: 0.4),
                                  width: selected ? 2.3 : 1.0,
                                ),
                                boxShadow: selected
                                    ? [
                                        BoxShadow(
                                          color: AppColors.gold.withValues(alpha: 0.30),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'أبجد',
                                    style: TextStyle(
                                      fontFamily: 'UthmanicHafs',
                                      fontSize: 17,
                                      color: p.textColor,
                                      height: 1.2,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    p.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 10.5,
                                      fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                                      color: p.textColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Classic Islamic vector cartouche for Surah titles (Wahy-style).
class WahySurahHeaderOrnament extends StatelessWidget {
  final String surahName;
  final MushafPaperPalette palette;
  final double availableHeight;

  const WahySurahHeaderOrnament({
    super.key,
    required this.surahName,
    required this.palette,
    required this.availableHeight,
  });

  @override
  Widget build(BuildContext context) {
    final verticalMargin = availableHeight < 28 ? 0.5 : 1.5;

    return Container(
      margin: EdgeInsets.symmetric(vertical: verticalMargin, horizontal: 2),
      child: CustomPaint(
        painter: _IslamicSurahCartouchePainter(
          strokeColor: palette.ornamentColor,
          fillColor: palette.ornamentColor.withValues(alpha: palette.isDark ? 0.13 : 0.09),
          accentColor: palette.accentColor.withValues(alpha: palette.isDark ? 0.45 : 0.25),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 28,
            vertical: (availableHeight * 0.08).clamp(1.5, 4.5),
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
                  fontSize: (availableHeight * 0.56).clamp(13.0, 21.0),
                  fontWeight: FontWeight.bold,
                  color: palette.accentColor,
                  height: 1.3,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IslamicSurahCartouchePainter extends CustomPainter {
  final Color strokeColor;
  final Color fillColor;
  final Color accentColor;

  const _IslamicSurahCartouchePainter({
    required this.strokeColor,
    required this.fillColor,
    required this.accentColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final h = size.height;
    final w = size.width;
    final midY = h / 2;
    final tip = (h * 0.42).clamp(8.0, 18.0);
    const inset = 2.0;

    Path buildCartouche(double pad) {
      final t = (tip - pad * 0.4).clamp(5.0, tip);
      final left = pad;
      final right = w - pad;
      final top = pad;
      final bottom = h - pad;
      return Path()
        ..moveTo(left + t, top)
        ..lineTo(right - t, top)
        ..quadraticBezierTo(right - t * 0.35, top + (midY - top) * 0.35, right, midY)
        ..quadraticBezierTo(right - t * 0.35, bottom - (bottom - midY) * 0.35, right - t, bottom)
        ..lineTo(left + t, bottom)
        ..quadraticBezierTo(left + t * 0.35, bottom - (bottom - midY) * 0.35, left, midY)
        ..quadraticBezierTo(left + t * 0.35, top + (midY - top) * 0.35, left + t, top)
        ..close();
    }

    final outerPath = buildCartouche(inset);
    final innerPath = buildCartouche(inset + 2.6);

    canvas.drawPath(
      outerPath,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );

    canvas.drawPath(
      outerPath,
      Paint()
        ..color = strokeColor.withValues(alpha: 0.78)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.05,
    );
    canvas.drawPath(
      innerPath,
      Paint()
        ..color = strokeColor.withValues(alpha: 0.38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7,
    );

    final diamondR = (h * 0.13).clamp(2.5, 4.5);
    final diamondPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.fill;

    for (final cx in [inset + tip * 0.72, w - inset - tip * 0.72]) {
      final diamond = Path()
        ..moveTo(cx, midY - diamondR)
        ..lineTo(cx + diamondR, midY)
        ..lineTo(cx, midY + diamondR)
        ..lineTo(cx - diamondR, midY)
        ..close();
      canvas.drawPath(diamond, diamondPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _IslamicSurahCartouchePainter oldDelegate) {
    return oldDelegate.strokeColor != strokeColor ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.accentColor != accentColor;
  }
}

/// Floating "تلاوة الصفحة كاملة" pill inside MainScaffold's unified bottom Column
/// when no audio is currently active and Mushaf overlay bars are visible.
class MushafRecitePagePill extends ConsumerWidget {
  final MushafPaperPalette palette;

  const MushafRecitePagePill({
    super.key,
    required this.palette,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentPage = ref.watch(mushafCurrentPageProvider);
    final pillBg = palette.isDark ? palette.surfaceBg : AppColors.deepEmerald;

    return Center(
      heightFactor: 1.0,
      child: Material(
        color: pillBg,
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: palette.isDark ? 0.5 : 0.22),
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () async {
            HapticFeedback.lightImpact();
            try {
              final pageData =
                  await ref.read(quranRepositoryProvider).getPageData(currentPage);
              if (pageData.ayahs.isEmpty) return;
              ref.read(quranAudioProvider.notifier).playAyah(
                    pageData.ayahs.first,
                    playlist: pageData.ayahs,
                  );
            } catch (_) {}
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.70),
                width: 1.1,
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.play_circle_filled_rounded,
                  size: 20,
                  color: AppColors.goldLight,
                ),
                SizedBox(width: 8),
                Text(
                  'تلاوة الصفحة كاملة',
                  style: TextStyle(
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
    );
  }
}

/// Case B — Compact Mini Floating Media Pill shown in Fullscreen/Immersive Mushaf mode
/// ONLY when audio is active: Play/Pause + Surah/Ayah + Expand + Close (X).
class MushafMiniFloatingPill extends ConsumerWidget {
  final MushafPaperPalette palette;
  final VoidCallback onExpand;

  const MushafMiniFloatingPill({
    super.key,
    required this.palette,
    required this.onExpand,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final audioState = ref.watch(quranAudioProvider);
    final ayah = audioState.currentAyah;
    if (ayah == null) return const SizedBox.shrink();
    final audioNotifier = ref.read(quranAudioProvider.notifier);

    return Material(
      color: palette.surfaceBg.withValues(alpha: 0.97),
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: palette.isDark ? 0.55 : 0.20),
      borderRadius: BorderRadius.circular(26),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: palette.surfaceBorder, width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            audioState.isLoading
                ? SizedBox(
                    width: 26,
                    height: 26,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: palette.accentColor,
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
                        size: 26,
                        color: palette.accentColor,
                      ),
                    ),
                  ),
            const SizedBox(width: 8),
            Flexible(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: onExpand,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    'سورة ${ayah.surahName} • آية ${ayah.numberInSurah}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: palette.textColor,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onExpand,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.keyboard_arrow_up_rounded,
                  size: 20,
                  color: palette.ornamentColor,
                ),
              ),
            ),
            const SizedBox(width: 2),
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => audioNotifier.stop(),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.close_rounded,
                  size: 17,
                  color: palette.subtleText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact, Wahy-style bottom action bar for a selected Ayah:
/// Play from Ayah, Inline Tafseer Muyassar, Bookmark, Copy, Share, and Full Details.
class WahyAyahQuickBar extends ConsumerStatefulWidget {
  final Ayah ayah;
  final List<Ayah> pageAyahs;
  final MushafPaperPalette palette;
  final VoidCallback onClose;
  final VoidCallback onOpenFullDetails;

  const WahyAyahQuickBar({
    super.key,
    required this.ayah,
    required this.pageAyahs,
    required this.palette,
    required this.onClose,
    required this.onOpenFullDetails,
  });

  @override
  ConsumerState<WahyAyahQuickBar> createState() => _WahyAyahQuickBarState();
}

class _WahyAyahQuickBarState extends ConsumerState<WahyAyahQuickBar> {
  bool _showTafseer = false;
  bool _loadingTafseer = false;
  String? _tafseerText;

  @override
  void didUpdateWidget(covariant WahyAyahQuickBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ayah.number != widget.ayah.number) {
      _showTafseer = false;
      _loadingTafseer = false;
      _tafseerText = null;
    }
  }

  Future<void> _toggleTafseer() async {
    if (_showTafseer) {
      setState(() => _showTafseer = false);
      return;
    }
    setState(() => _showTafseer = true);
    if (_tafseerText != null || _loadingTafseer) return;

    setState(() => _loadingTafseer = true);
    try {
      final text = await ref
          .read(quranRepositoryProvider)
          .getAyahTafseer(widget.ayah.surahNumber, widget.ayah.numberInSurah);
      if (mounted) {
        setState(() {
          _tafseerText =
              text.trim().isEmpty ? 'لا يتوفر تفسير لهذه الآية حالياً.' : text;
          _loadingTafseer = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _tafseerText = 'تعذر تحميل التفسير الميسر.';
          _loadingTafseer = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final isBookmarked = ref.watch(userProgressProvider).bookmarks.any(
          (b) =>
              b.surahNumber == widget.ayah.surahNumber &&
              b.ayahNumber == widget.ayah.numberInSurah,
        );
    final iconColor = p.accentColor;

    return Center(
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: p.surfaceBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.surfaceBorder, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: p.isDark ? 0.50 : 0.16),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: p.ornamentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'سورة ${widget.ayah.surahName} • آية ${widget.ayah.numberInSurah}',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: p.accentColor,
                      ),
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: widget.onOpenFullDetails,
                    icon: Icon(Icons.auto_awesome_outlined, size: 15, color: p.ornamentColor),
                    label: Text(
                      'التجويد والمزيد',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: p.ornamentColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: widget.onClose,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(Icons.close_rounded, size: 18, color: p.subtleText),
                    ),
                  ),
                ],
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: _showTafseer
                    ? Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.all(10),
                        constraints: const BoxConstraints(maxHeight: 150),
                        decoration: BoxDecoration(
                          color: p.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: p.ornamentColor.withValues(alpha: 0.28),
                          ),
                        ),
                        child: _loadingTafseer
                            ? const SizedBox(
                                height: 24,
                                child: Center(
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.gold,
                                    ),
                                  ),
                                ),
                              )
                            : SingleChildScrollView(
                                child: Text(
                                  _tafseerText ?? '',
                                  textDirection: TextDirection.rtl,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12.5,
                                    height: 1.65,
                                    color: p.textColor,
                                  ),
                                ),
                              ),
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _QuickActionItem(
                    icon: Icons.play_arrow_rounded,
                    label: 'تلاوة',
                    color: iconColor,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      ref.read(quranAudioProvider.notifier).playAyah(
                            widget.ayah,
                            playlist: widget.pageAyahs,
                          );
                      widget.onClose();
                    },
                  ),
                  _QuickActionItem(
                    icon: _showTafseer ? Icons.menu_book_rounded : Icons.menu_book_outlined,
                    label: 'التفسير',
                    color: _showTafseer ? AppColors.gold : iconColor,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _toggleTafseer();
                    },
                  ),
                  _QuickActionItem(
                    icon: isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                    label: isBookmarked ? 'محفوظة' : 'علامة',
                    color: isBookmarked ? AppColors.gold : iconColor,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      ref.read(userProgressProvider.notifier).toggleBookmark(
                            surahNumber: widget.ayah.surahNumber,
                            surahName: widget.ayah.surahName,
                            ayahNumber: widget.ayah.numberInSurah,
                            pageNumber: widget.ayah.page,
                            ayahText: widget.ayah.text,
                          );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          duration: const Duration(seconds: 2),
                          content: Text(
                            isBookmarked
                                ? 'تمت إزالة العلامة المرجعية'
                                : 'تم حفظ الآية في العلامات المرجعية',
                            style: const TextStyle(fontFamily: 'Cairo'),
                          ),
                        ),
                      );
                    },
                  ),
                  _QuickActionItem(
                    icon: Icons.copy_rounded,
                    label: 'نسخ',
                    color: iconColor,
                    onTap: () async {
                      HapticFeedback.lightImpact();
                      final formatted =
                          '﴿ ${widget.ayah.text} ﴾\n[سورة ${widget.ayah.surahName}: ${widget.ayah.numberInSurah}]';
                      await Clipboard.setData(ClipboardData(text: formatted));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            duration: Duration(seconds: 2),
                            content: Text(
                              'تم نسخ الآية بنجاح',
                              style: TextStyle(fontFamily: 'Cairo'),
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  _QuickActionItem(
                    icon: Icons.share_rounded,
                    label: 'مشاركة',
                    color: iconColor,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      final formatted =
                          '﴿ ${widget.ayah.text} ﴾\n\n— سورة ${widget.ayah.surahName} • آية ${widget.ayah.numberInSurah}\nتطبيق جوّد للقرآن الكريم';
                      SharePlus.instance.share(ShareParams(text: formatted));
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Forces bottom sheets pushed onto the root Navigator from Mushaf to match the
/// active MushafPaperPalette (Warm Paper, Pure White, Dark Slate, or AMOLED)
/// even when the OS/App global Brightness differs from the Mushaf paper theme!
class MushafSheetThemeScope extends StatelessWidget {
  final MushafPaperPalette palette;
  final Widget child;

  const MushafSheetThemeScope({
    super.key,
    required this.palette,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final base = palette.isDark ? ThemeData.dark() : ThemeData.light();
    final scheme = (palette.isDark
            ? const ColorScheme.dark()
            : const ColorScheme.light())
        .copyWith(
      primary: palette.accentColor,
      secondary: AppColors.gold,
      surface: palette.surfaceBg,
      onSurface: palette.textColor,
    );

    return Theme(
      data: base.copyWith(
        colorScheme: scheme,
        scaffoldBackgroundColor: palette.surfaceBg,
        canvasColor: palette.surfaceBg,
        dividerColor: palette.ornamentColor.withValues(alpha: 0.22),
        iconTheme: IconThemeData(color: palette.textColor),
        listTileTheme: ListTileThemeData(
          textColor: palette.textColor,
          iconColor: palette.ornamentColor,
        ),
        textTheme: base.textTheme.apply(
          fontFamily: 'Cairo',
          bodyColor: palette.textColor,
          displayColor: palette.textColor,
        ),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: palette.textColor, fontFamily: 'Cairo'),
        child: child,
      ),
    );
  }
}